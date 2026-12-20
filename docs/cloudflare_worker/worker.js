/**
 * ============================================================================
 * obi94 — Stateless облачный диспетчер комнат, WebRTC-сигналинга и карты мира
 * (Cloudflare Worker + D1 + WebSocket без Durable Objects и без платного TURN)
 * ============================================================================
 * Архитектурные правила Cloudflare Workers:
 *  - Никакого кросс-запросного ws.send(), никаких setTimeout() и общих Promise.
 *  - Комнаты (rooms) и WebRTC-сигналы (signal_queue) хранятся в Cloudflare D1.
 *  - Каждый WebSocket отвечает только через собственный server.send().
 *  - Без привязки карты: по умолчанию бесплатный STUN P2P, опционально свой
 *    open-source coturn (COTURN_URLS + COTURN_SECRET) или CUSTOM_TURN_*.
 */

const ROOMS_TTL_MS = 60_000;              // Комната без heartbeat 60 сек считается закрытой
const SOCKET_DROP_GRACE_MS = 15_000;      // Grace-период при внезапном обрыве сокета (для реконнекта на мобильном интернете)
const SIGNAL_TTL_MS = 60_000;             // Время жизни невостребованных WebRTC-сигналов
const SHARD_TTL_MS = 90_000;              // Шард карты мира без обновлений 90 сек
const SHARD_RENEW_INTERVAL_MS = 30_000;   // Интервал продления шарда (запас к SHARD_TTL_MS = 90 сек)
const HTTP_PRESENCE_TTL_MS = 120_000;     // Резервный TTL для HTTP-присутствия
const TOMBSTONE_TTL_MS = 35_000;          // Время жизни отметки об удалении точки с карты
const PRESENCE_JITTER_DEG = 0.7;          // Разброс ~±0.35° для приватности на карте мира

const ROOMS_CACHE_TTL_MS = 2_500;         // Короткий кэш открытых комнат на уровне изолята
const SHARDS_READ_POINTS_TTL_MS = 6_000;  // Кэш чтения shard_state для карты мира
const PRESENCE_FLUSH_MIN_MS = 3_000;      // Минимальный интервал сброса точек карты в D1
const PRUNE_INTERVAL_MS = 60_000;         // Периодическая очистка устаревших записей в D1
const D1_COOLDOWN_MS = 30_000;            // Пауза при временной ошибке D1
const MAX_SIGNAL_PAYLOAD_CHARS = 32_768;  // Ограничение размера одного сигнала WebRTC

const STUN_SERVERS = [
  {
    urls: [
      "stun:stun.l.google.com:19302",
      "stun:stun1.l.google.com:19302",
      "stun:stun.cloudflare.com:3478"
    ]
  }
];

const CORS_HEADERS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type"
};

function jsonResponse(data, status = 200) {
  return new Response(JSON.stringify(data), {
    status,
    headers: { "Content-Type": "application/json", ...CORS_HEADERS }
  });
}

const COUNTRY_CENTROIDS = {
  UA: [49.0, 31.4], DE: [51.2, 10.4], PL: [52.1, 19.4], RU: [55.8, 37.6],
  BY: [53.7, 27.9], KZ: [48.0, 66.9], US: [39.8, -98.6], CA: [56.1, -106.3],
  GB: [54.0, -2.5], FR: [46.6, 2.2], IT: [42.8, 12.8], ES: [40.4, -3.7],
  NL: [52.1, 5.3], BE: [50.8, 4.4], AT: [47.5, 14.5], CH: [46.8, 8.2],
  CZ: [49.8, 15.5], SK: [48.7, 19.7], RO: [45.9, 24.9], BG: [42.7, 25.5],
  HU: [47.2, 19.5], GR: [39.1, 21.8], PT: [39.4, -8.2], IE: [53.4, -8.2],
  SE: [60.1, 18.6], NO: [60.5, 8.5], FI: [61.9, 25.7], DK: [56.3, 9.5],
  LT: [55.2, 23.9], LV: [56.9, 24.6], EE: [58.6, 25.0], MD: [47.4, 28.4],
  GE: [42.3, 43.4], AM: [40.1, 45.0], AZ: [40.1, 47.6], UZ: [41.4, 64.6],
  TR: [39.0, 35.2], RS: [44.0, 21.0], HR: [45.1, 15.2], SI: [46.1, 14.9],
  BA: [43.9, 17.7], ME: [42.7, 19.4], MK: [41.6, 21.7], AL: [41.2, 20.2],
  CY: [35.1, 33.4], IS: [64.9, -19.0], LU: [49.8, 6.1], IL: [31.0, 34.9],
  AE: [23.4, 53.8], SA: [23.9, 45.1], IN: [20.6, 79.0], CN: [35.9, 104.2],
  JP: [36.2, 138.3], KR: [35.9, 127.8], AU: [-25.3, 133.8], NZ: [-40.9, 174.9],
  BR: [-14.2, -51.9], AR: [-38.4, -63.6], MX: [23.6, -102.6], CL: [-35.7, -71.5],
  CO: [4.6, -74.3], PE: [-9.2, -75.0], ZA: [-30.6, 22.9], EG: [26.8, 30.8],
  SG: [1.35, 103.8], TH: [15.9, 100.9], VN: [14.1, 108.3], ID: [-0.8, 113.9],
  PH: [12.9, 121.8], MY: [4.2, 101.9], TW: [23.7, 121.0], HK: [22.3, 114.2]
};

function parseGeoCoord(rawLat, rawLon) {
  if (rawLat === undefined || rawLat === null || rawLon === undefined || rawLon === null) {
    return null;
  }
  const lat = Number(rawLat);
  const lon = Number(rawLon);
  if (!Number.isFinite(lat) || !Number.isFinite(lon)) return null;
  if (lat < -90 || lat > 90 || lon < -180 || lon > 180) return null;
  if (lat === 0 && lon === 0) return null;
  return { lat, lon };
}

function parseGeoFromCf(cf) {
  const exact = parseGeoCoord(cf?.latitude, cf?.longitude);
  if (exact) return exact;
  const code = String(cf?.country || "").trim().toUpperCase();
  const pair = COUNTRY_CENTROIDS[code];
  if (Array.isArray(pair) && pair.length >= 2) {
    return { lat: pair[0], lon: pair[1] };
  }
  return null;
}

function clampLat(lat) {
  return Math.max(-85, Math.min(85, lat));
}

function wrapLon(lon) {
  let v = lon;
  while (v > 180) v -= 360;
  while (v < -180) v += 360;
  return v;
}

function fnv1a32(str) {
  let h = 2166136261;
  for (let i = 0; i < str.length; i++) {
    h ^= str.charCodeAt(i);
    h = Math.imul(h, 16777619);
  }
  return h >>> 0;
}

function computeShortId(clientId) {
  return fnv1a32(String(clientId)).toString(36);
}

function computeDeterministicGeo(clientId, geoCoord) {
  const hLat = fnv1a32(`${clientId}:lat`) / 4294967296;
  const hLon = fnv1a32(`${clientId}:lon`) / 4294967296;
  const jLat = (hLat - 0.5) * PRESENCE_JITTER_DEG;
  const jLon = (hLon - 0.5) * PRESENCE_JITTER_DEG;
  return {
    lat: Number(clampLat(geoCoord.lat + jLat).toFixed(2)),
    lon: Number(wrapLon(geoCoord.lon + jLon).toFixed(2))
  };
}

function splitUrlList(raw) {
  if (!raw) return [];
  return String(raw)
    .split(",")
    .map((s) => s.trim())
    .filter(Boolean);
}

async function generateCoturnHmacCredential(secret, username) {
  const enc = new TextEncoder();
  const key = await crypto.subtle.importKey(
    "raw",
    enc.encode(secret),
    { name: "HMAC", hash: "SHA-1" },
    false,
    ["sign"]
  );
  const sig = await crypto.subtle.sign("HMAC", key, enc.encode(username));
  const bytes = new Uint8Array(sig);
  let bin = "";
  for (let i = 0; i < bytes.length; i++) {
    bin += String.fromCharCode(bytes[i]);
  }
  return btoa(bin);
}

function getTurnMode(env) {
  if (env && splitUrlList(env.COTURN_URLS).length > 0 && env.COTURN_SECRET) {
    return "coturn_hmac";
  }
  if (env && splitUrlList(env.CUSTOM_TURN_URLS).length > 0) {
    return "custom_turn";
  }
  return "stun_only";
}

async function buildIceConfig(env) {
  /** @type {Array<Record<string, any>>} */
  const iceServers = STUN_SERVERS.map((s) => ({ urls: [...s.urls] }));
  let hasTurn = false;

  if (env && env.COTURN_SECRET) {
    const coturnUrls = splitUrlList(env.COTURN_URLS);
    if (coturnUrls.length > 0) {
      const expiry = Math.floor(Date.now() / 1000) + 3600;
      const username = `${expiry}:obi94`;
      try {
        const credential = await generateCoturnHmacCredential(String(env.COTURN_SECRET), username);
        iceServers.push({ urls: coturnUrls, username, credential });
        hasTurn = true;
      } catch (_e) {}
    }
  }

  if (env) {
    const customUrls = splitUrlList(env.CUSTOM_TURN_URLS);
    if (customUrls.length > 0) {
      /** @type {Record<string, any>} */
      const entry = { urls: customUrls };
      if (env.CUSTOM_TURN_USERNAME) entry.username = String(env.CUSTOM_TURN_USERNAME);
      if (env.CUSTOM_TURN_CREDENTIAL) entry.credential = String(env.CUSTOM_TURN_CREDENTIAL);
      iceServers.push(entry);
      hasTurn = true;
    }
  }

  return { iceServers, hasTurn };
}

function createDispatcherState() {
  // shardId создаётся лениво при первом запросе (в top-level Workers Date.now() == 0)
  let shardId = "";
  let nextId = 1;

  let schemaReady = false;
  let d1CooldownUntil = 0;
  let lastD1Error = "";
  let lastD1ErrorAt = 0;
  let lastPruneAt = 0;

  let roomsCache = { ts: 0, list: [], hash: "" };

  function computeRoomsHash(list) {
    if (!Array.isArray(list) || list.length === 0) {
      return "empty_0";
    }
    const parts = [];
    for (const r of list) {
      if (!r || typeof r !== "object") continue;
      const rawMkey = String(r.mode_key || "");
      const isSer = Boolean(r.is_serious) || rawMkey.endsWith(":serious");
      parts.push([
        String(r.code || ""),
        String(r.room_name || ""),
        String(r.host_name || ""),
        rawMkey,
        String(r.mode_title || ""),
        isSer ? "1" : "0",
        String(r.map_name || ""),
        Number(r.players || 0),
        Number(r.max_players || 0),
        Number(r.host_score || 0),
        String(r.transport || "enet"),
        r.is_public ? "1" : "0",
        r.is_started ? "1" : "0"
      ].join("|"));
    }
    parts.sort();
    const canonical = parts.join(";");
    const h1 = fnv1a32(canonical).toString(36);
    const h2 = fnv1a32(`v2:${canonical}`).toString(36);
    return `${h1}_${h2}_${parts.length}`;
  }

  // Резерв в памяти изолята на случай запуска без привязки D1 (env.DB)
  const memRooms = new Map();          // code -> { room, updatedAt }
  const memSignals = new Map();        // targetId -> Array<{ id, from_id, payload_json, created_at }>
  let memSignalSeq = 1;

  // Данные присутствия на карте мира (только plain-объекты, никаких WebSocket-ссылок!)
  const localPresence = new Map();     // key (cid или "http:" + shortId) -> { shortId, lat, lon, updatedAt }
  const localTombstones = new Map();   // shortId -> deletedAt
  let shardDirty = false;
  let lastShardFlushAt = 0;
  let cachedRemoteShards = [];         // [{ shardId, updatedAt, pointsObj }]
  let lastShardsReadAt = 0;

  function getShardId() {
    if (!shardId) {
      shardId = `sh_${Date.now().toString(36)}_${Math.random().toString(36).slice(2, 8)}`;
    }
    return shardId;
  }

  function hasActiveD1(env) {
    return Boolean(env && env.DB && Date.now() >= d1CooldownUntil);
  }

  async function ensureSchema(db) {
    if (schemaReady) return;
    await db.batch([
      db.prepare(
        "CREATE TABLE IF NOT EXISTS rooms_v2 (code TEXT PRIMARY KEY, owner_cid TEXT NOT NULL, socket_cid TEXT NOT NULL, host_client_id TEXT NOT NULL, room_json TEXT NOT NULL, is_public INTEGER NOT NULL, is_started INTEGER NOT NULL, mode_key TEXT NOT NULL, updated_at INTEGER NOT NULL)"
      ),
      db.prepare(
        "CREATE INDEX IF NOT EXISTS idx_rooms_v2_owner ON rooms_v2 (owner_cid)"
      ),
      db.prepare(
        "CREATE INDEX IF NOT EXISTS idx_rooms_v2_socket ON rooms_v2 (socket_cid)"
      ),
      db.prepare(
        "CREATE INDEX IF NOT EXISTS idx_rooms_v2_host ON rooms_v2 (host_client_id)"
      ),
      db.prepare(
        "CREATE INDEX IF NOT EXISTS idx_rooms_v2_public ON rooms_v2 (is_public, is_started, updated_at)"
      ),
      db.prepare(
        "CREATE TABLE IF NOT EXISTS signal_queue_v2 (id INTEGER PRIMARY KEY AUTOINCREMENT, target_id TEXT NOT NULL, from_id TEXT NOT NULL, payload_json TEXT NOT NULL, created_at INTEGER NOT NULL)"
      ),
      db.prepare(
        "CREATE INDEX IF NOT EXISTS idx_signal_v2_target ON signal_queue_v2 (target_id, id)"
      ),
      db.prepare(
        "CREATE TABLE IF NOT EXISTS shard_state (shard_id TEXT PRIMARY KEY, points_json TEXT NOT NULL, rooms_json TEXT NOT NULL, updated_at INTEGER NOT NULL)"
      )
    ]);
    schemaReady = true;
  }

  async function runD1(env, fn) {
    if (!hasActiveD1(env)) return null;
    try {
      await ensureSchema(env.DB);
      return await fn(env.DB);
    } catch (err) {
      lastD1Error = String(err && err.message ? err.message : err).slice(0, 180);
      lastD1ErrorAt = Date.now();
      d1CooldownUntil = Date.now() + D1_COOLDOWN_MS;
      return null;
    }
  }

  function appendPruneStatements(db, stmts, now) {
    if (now - lastPruneAt < PRUNE_INTERVAL_MS) return;
    lastPruneAt = now;
    stmts.push(db.prepare("DELETE FROM rooms_v2 WHERE updated_at < ?1").bind(now - ROOMS_TTL_MS));
    stmts.push(db.prepare("DELETE FROM signal_queue_v2 WHERE created_at < ?1").bind(now - SIGNAL_TTL_MS));
    stmts.push(db.prepare("DELETE FROM shard_state WHERE updated_at < ?1").bind(now - SHARD_TTL_MS));
  }

  function sanitizeClientId(raw) {
    return String(raw || "").trim().slice(0, 64);
  }

  function bindConnClientId(conn, raw) {
    const clean = sanitizeClientId(raw);
    if (clean && !conn.clientId) {
      conn.clientId = clean;
    }
  }

  function getConnSigId(conn) {
    return conn.clientId || conn.cid;
  }

  function normalizeRoomSerious(room, explicitSerious) {
    const rawModeKey = String(room.mode_key || "football_4v4");
    const isSerious = explicitSerious !== undefined
      ? Boolean(explicitSerious)
      : (Boolean(room.is_serious ?? false) || rawModeKey.endsWith(":serious"));
    const baseModeKey = rawModeKey.replace(/:serious$/, "");
    room.is_serious = isSerious;
    room.mode_key = isSerious ? `${baseModeKey}:serious` : baseModeKey;
    return room;
  }

  function buildRoomEntry(ownerSigId, hostClientId, clientIp, code, rIn) {
    const extIp = String(rIn.external_ip || clientIp || "");
    const rawHostScore = rIn.host_score !== undefined ? Number(rIn.host_score) : 50;
    const rawModeKey = String(rIn.mode_key || "football_4v4");
    const isSerious = Boolean(rIn.is_serious ?? false) || rawModeKey.endsWith(":serious");
    const baseModeKey = rawModeKey.replace(/:serious$/, "");
    const normalizedModeKey = isSerious ? `${baseModeKey}:serious` : baseModeKey;
    return {
      code,
      owner_cid: ownerSigId,
      host_client_id: hostClientId,
      room_name: String(rIn.room_name || `Комната ${code}`),
      host_name: String(rIn.host_name || "Игрок"),
      host_ip: String(rIn.host_ip || extIp || "127.0.0.1"),
      host_port: Number(rIn.host_port || 7777),
      external_ip: extIp,
      external_port: Number(rIn.external_port || rIn.host_port || 7777),
      mode_key: normalizedModeKey,
      mode_title: String(rIn.mode_title || "4 на 4"),
      play_mode: Number(rIn.play_mode || 0),
      game_mode: Number(rIn.game_mode ?? 2),
      is_serious: isSerious,
      map_name: String(rIn.map_name || "Стандартная арена"),
      players: Number(rIn.players || 1),
      max_players: Number(rIn.max_players || 8),
      is_public: Boolean(rIn.is_public ?? true),
      is_started: Boolean(rIn.is_started ?? false),
      ping_ms: Number(rIn.ping_ms || 15),
      host_score: Number.isFinite(rawHostScore) ? rawHostScore : 50,
      transport: String(rIn.transport || "enet") === "webrtc" ? "webrtc" : "enet"
    };
  }

  function pruneMemoryRooms(now) {
    for (const [code, entry] of memRooms.entries()) {
      if (now - entry.updatedAt > ROOMS_TTL_MS) {
        memRooms.delete(code);
      }
    }
    for (const [targetId, list] of memSignals.entries()) {
      const fresh = list.filter((it) => now - it.created_at <= SIGNAL_TTL_MS);
      if (fresh.length === 0) memSignals.delete(targetId);
      else memSignals.set(targetId, fresh);
    }
  }

  function pickFreeCode(existingSet) {
    for (let i = 0; i < 60; i++) {
      const code = `OBI-${100 + Math.floor(Math.random() * 900)}`;
      if (!existingSet.has(code)) return code;
    }
    return `OBI-${100 + Math.floor(Math.random() * 900)}`;
  }

  async function dbCreateRoom(env, conn, rIn, now) {
    const hostClientId = sanitizeClientId(rIn.host_client_id || conn.hostClientId || conn.clientId);
    if (hostClientId) {
      conn.hostClientId = hostClientId;
      bindConnClientId(conn, hostClientId);
    }
    const ownerSigId = getConnSigId(conn);
    const wantedCode = String(rIn.code || "").trim().toUpperCase();

    if (!hasActiveD1(env)) {
      pruneMemoryRooms(now);
      let finalCode = wantedCode;
      const existing = finalCode ? memRooms.get(finalCode) : null;
      const canReuse =
        Boolean(finalCode) &&
        (!existing ||
          existing.room.owner_cid === ownerSigId ||
          existing.socketCid === conn.cid ||
          (hostClientId && existing.room.host_client_id === hostClientId));
      if (!canReuse) {
        finalCode = pickFreeCode(new Set(memRooms.keys()));
      }
      for (const [c, entry] of memRooms.entries()) {
        if (
          c !== finalCode &&
          (entry.room.owner_cid === ownerSigId ||
            entry.socketCid === conn.cid ||
            (hostClientId && entry.room.host_client_id === hostClientId))
        ) {
          memRooms.delete(c);
        }
      }
      const roomEntry = buildRoomEntry(ownerSigId, hostClientId, conn.ip, finalCode, rIn);
      memRooms.set(finalCode, { room: roomEntry, socketCid: conn.cid, updatedAt: now });
      roomsCache = { ts: 0, list: [], hash: "" };
      conn.roomCode = finalCode;
      return roomEntry;
    }

    let finalCode = "";
    const created = await runD1(env, async (db) => {
      if (wantedCode) {
        const row = await db
          .prepare("SELECT owner_cid, socket_cid, host_client_id, updated_at FROM rooms_v2 WHERE code = ?1")
          .bind(wantedCode)
          .first();
        if (
          !row ||
          Number(row.updated_at || 0) < now - ROOMS_TTL_MS ||
          String(row.owner_cid || "") === ownerSigId ||
          String(row.socket_cid || "") === conn.cid ||
          (hostClientId && String(row.host_client_id || "") === hostClientId)
        ) {
          finalCode = wantedCode;
        }
      }

      if (!finalCode) {
        const activeRows = await db
          .prepare("SELECT code FROM rooms_v2 WHERE updated_at >= ?1")
          .bind(now - ROOMS_TTL_MS)
          .all();
        const usedCodes = new Set();
        if (activeRows && Array.isArray(activeRows.results)) {
          for (const r of activeRows.results) {
            if (r && r.code) usedCodes.add(String(r.code));
          }
        }
        finalCode = pickFreeCode(usedCodes);
      }

      const roomEntry = buildRoomEntry(ownerSigId, hostClientId, conn.ip, finalCode, rIn);
      const stmts = [];
      stmts.push(
        db
          .prepare("DELETE FROM rooms_v2 WHERE (owner_cid = ?1 OR socket_cid = ?2 OR (host_client_id != '' AND host_client_id = ?3)) AND code != ?4")
          .bind(ownerSigId, conn.cid, hostClientId, finalCode)
      );
      stmts.push(
        db
          .prepare(
            "INSERT OR REPLACE INTO rooms_v2 (code, owner_cid, socket_cid, host_client_id, room_json, is_public, is_started, mode_key, updated_at) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9)"
          )
          .bind(
            finalCode,
            ownerSigId,
            conn.cid,
            hostClientId,
            JSON.stringify(roomEntry),
            roomEntry.is_public ? 1 : 0,
            roomEntry.is_started ? 1 : 0,
            roomEntry.mode_key,
            now
          )
      );
      appendPruneStatements(db, stmts, now);
      await db.batch(stmts);
      return roomEntry;
    });

    if (created) {
      roomsCache = { ts: 0, list: [], hash: "" };
      conn.roomCode = created.code;
      return created;
    }

    // Аварийный резерв в ОЗУ, если D1 не сработала
    const fallbackCode = wantedCode || pickFreeCode(new Set(memRooms.keys()));
    const fallbackRoom = buildRoomEntry(ownerSigId, hostClientId, conn.ip, fallbackCode, rIn);
    memRooms.set(fallbackCode, { room: fallbackRoom, socketCid: conn.cid, updatedAt: now });
    roomsCache = { ts: 0, list: [], hash: "" };
    conn.roomCode = fallbackCode;
    return fallbackRoom;
  }

  async function dbUpdateRoom(env, conn, rUp, now) {
    const code = String(rUp.code || "").trim().toUpperCase();
    if (!code) return;
    const hostClientId = sanitizeClientId(rUp.host_client_id || conn.hostClientId || conn.clientId);
    if (hostClientId) {
      if (!conn.hostClientId) conn.hostClientId = hostClientId;
      bindConnClientId(conn, hostClientId);
    }
    const ownerSigId = getConnSigId(conn);

    if (!hasActiveD1(env)) {
      pruneMemoryRooms(now);
      const cur = memRooms.get(code);
      if (
        cur &&
        cur.room.owner_cid !== ownerSigId &&
        cur.socketCid !== conn.cid &&
        (!hostClientId || cur.room.host_client_id !== hostClientId)
      ) {
        return;
      }
      const base = cur ? { ...cur.room } : buildRoomEntry(ownerSigId, hostClientId, conn.ip, code, rUp);
      const prevExtIp = base.external_ip;
      const prevExtPort = base.external_port;
      Object.assign(base, rUp);
      base.code = code;
      base.owner_cid = ownerSigId;
      if (hostClientId) base.host_client_id = hostClientId;
      if (!rUp.external_ip && prevExtIp) base.external_ip = prevExtIp;
      if ((!rUp.external_port || Number(rUp.external_port) <= 0) && prevExtPort) base.external_port = prevExtPort;
      normalizeRoomSerious(base, rUp.is_serious !== undefined ? Boolean(rUp.is_serious) : undefined);
      base.transport = String(base.transport || "enet") === "webrtc" ? "webrtc" : "enet";
      memRooms.set(code, { room: base, socketCid: conn.cid, updatedAt: now });
      roomsCache = { ts: 0, list: [], hash: "" };
      conn.roomCode = code;
      return;
    }

    const updated = await runD1(env, async (db) => {
      const row = await db
        .prepare("SELECT owner_cid, socket_cid, host_client_id, room_json FROM rooms_v2 WHERE code = ?1")
        .bind(code)
        .first();
      let merged = null;
      if (!row) {
        merged = buildRoomEntry(ownerSigId, hostClientId, conn.ip, code, rUp);
      } else {
        const sameOwner = String(row.owner_cid || "") === ownerSigId;
        const sameSocket = String(row.socket_cid || "") === conn.cid;
        const sameHostClient = Boolean(hostClientId) && String(row.host_client_id || "") === hostClientId;
        if (!sameOwner && !sameSocket && !sameHostClient) {
          return false;
        }
        let existing = {};
        try {
          existing = JSON.parse(String(row.room_json || "{}"));
        } catch (_e) {}
        const prevExtIp = existing.external_ip;
        const prevExtPort = existing.external_port;
        merged = { ...existing, ...rUp };
        merged.code = code;
        merged.owner_cid = ownerSigId;
        merged.host_client_id = hostClientId || String(existing.host_client_id || row.host_client_id || "");
        if (!rUp.external_ip && prevExtIp) merged.external_ip = prevExtIp;
        if ((!rUp.external_port || Number(rUp.external_port) <= 0) && prevExtPort) merged.external_port = prevExtPort;
        normalizeRoomSerious(merged, rUp.is_serious !== undefined ? Boolean(rUp.is_serious) : undefined);
        merged.transport = String(merged.transport || "enet") === "webrtc" ? "webrtc" : "enet";
      }

      await db
        .prepare(
          "INSERT OR REPLACE INTO rooms_v2 (code, owner_cid, socket_cid, host_client_id, room_json, is_public, is_started, mode_key, updated_at) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9)"
        )
        .bind(
          code,
          ownerSigId,
          conn.cid,
          String(merged.host_client_id || ""),
          JSON.stringify(merged),
          merged.is_public ? 1 : 0,
          merged.is_started ? 1 : 0,
          String(merged.mode_key || "football_4v4"),
          now
        )
        .run();
      return true;
    });

    if (updated) {
      roomsCache = { ts: 0, list: [], hash: "" };
      conn.roomCode = code;
    }
  }

  async function dbCloseRooms(env, conn, explicitHostClientId, now, isExplicitClose = true) {
    const ownerSigId = getConnSigId(conn);
    const hostClientId = sanitizeClientId(explicitHostClientId || conn.hostClientId);
    const graceUpdatedAt = now - (ROOMS_TTL_MS - SOCKET_DROP_GRACE_MS);

    for (const [c, entry] of memRooms.entries()) {
      if (isExplicitClose) {
        const bySocket = entry.socketCid === conn.cid;
        const byOwner = entry.room.owner_cid === ownerSigId;
        const byHostClient = Boolean(hostClientId) && entry.room.host_client_id === hostClientId;
        if (bySocket || byOwner || byHostClient) {
          memRooms.delete(c);
        }
      } else if (entry.socketCid === conn.cid) {
        entry.updatedAt = Math.min(entry.updatedAt, graceUpdatedAt);
      }
    }

    if (hasActiveD1(env)) {
      await runD1(env, async (db) => {
        const stmts = [];
        if (isExplicitClose) {
          stmts.push(
            db
              .prepare("DELETE FROM rooms_v2 WHERE socket_cid = ?1 OR owner_cid = ?2 OR (host_client_id != '' AND host_client_id = ?3)")
              .bind(conn.cid, ownerSigId, hostClientId)
          );
        } else {
          stmts.push(
            db
              .prepare("UPDATE rooms_v2 SET updated_at = MIN(updated_at, ?1) WHERE socket_cid = ?2")
              .bind(graceUpdatedAt, conn.cid)
          );
        }
        appendPruneStatements(db, stmts, now);
        if (stmts.length === 1) await stmts[0].run();
        else await db.batch(stmts);
      });
    }
    roomsCache = { ts: 0, list: [], hash: "" };
  }

  async function dbListPublicRooms(env, now) {
    if (now - roomsCache.ts < ROOMS_CACHE_TTL_MS && roomsCache.hash) {
      return { list: roomsCache.list, hash: roomsCache.hash };
    }
    if (!hasActiveD1(env)) {
      pruneMemoryRooms(now);
      const list = [];
      for (const entry of memRooms.values()) {
        if (entry.room.is_public && !entry.room.is_started) {
          list.push(normalizeRoomSerious({ ...entry.room }));
        }
      }
      const hash = computeRoomsHash(list);
      roomsCache = { ts: now, list, hash };
      return { list, hash };
    }

    const res = await runD1(env, async (db) => {
      return db
        .prepare("SELECT room_json FROM rooms_v2 WHERE is_public = 1 AND is_started = 0 AND updated_at >= ?1 ORDER BY updated_at DESC LIMIT 100")
        .bind(now - ROOMS_TTL_MS)
        .all();
    });

    if (res && Array.isArray(res.results)) {
      const list = [];
      for (const row of res.results) {
        try {
          const parsed = JSON.parse(String(row.room_json || "{}"));
          if (parsed && parsed.code) {
            list.push(normalizeRoomSerious(parsed));
          }
        } catch (_e) {}
      }
      const hash = computeRoomsHash(list);
      roomsCache = { ts: now, list, hash };
      return { list, hash };
    }
    const fallbackHash = roomsCache.hash || computeRoomsHash(roomsCache.list);
    return { list: roomsCache.list, hash: fallbackHash };
  }

  async function dbGetRoomByCode(env, code, now) {
    if (!code) return null;
    if (!hasActiveD1(env)) {
      pruneMemoryRooms(now);
      const entry = memRooms.get(code);
      return entry ? entry.room : null;
    }
    const row = await runD1(env, async (db) => {
      return db
        .prepare("SELECT room_json FROM rooms_v2 WHERE code = ?1 AND updated_at >= ?2")
        .bind(code, now - ROOMS_TTL_MS)
        .first();
    });
    if (!row || !row.room_json) return null;
    try {
      return JSON.parse(String(row.room_json));
    } catch (_e) {
      return null;
    }
  }

  async function dbFindQuickMatchRoom(env, qMode, conn, now) {
    const excludeSigId = getConnSigId(conn);
    const excludeSocketCid = conn.cid;
    const excludeClientId = conn.clientId;
    const wantSerious = qMode.endsWith(":serious");
    const wantBaseMode = qMode.replace(/:serious$/, "");
    const matchesQueue = (r) => {
      const rMode = String(r.mode_key || "");
      const rSerious = Boolean(r.is_serious) || rMode.endsWith(":serious");
      const rBaseMode = rMode.replace(/:serious$/, "");
      return rBaseMode === wantBaseMode && rSerious === wantSerious;
    };
    const isOwnRoom = (r) =>
      r.owner_cid === excludeSigId ||
      r.owner_cid === excludeSocketCid ||
      (excludeClientId && r.host_client_id === excludeClientId);

    if (!hasActiveD1(env)) {
      pruneMemoryRooms(now);
      for (const entry of memRooms.values()) {
        const r = entry.room;
        if (r.is_public && !r.is_started && matchesQueue(r) && Number(r.players || 1) < Number(r.max_players || 8) && !isOwnRoom(r)) {
          return normalizeRoomSerious({ ...r });
        }
      }
      return null;
    }
    const res = await runD1(env, async (db) => {
      return db
        .prepare("SELECT room_json FROM rooms_v2 WHERE is_public = 1 AND is_started = 0 AND mode_key = ?1 AND updated_at >= ?2 ORDER BY updated_at DESC LIMIT 20")
        .bind(qMode, now - ROOMS_TTL_MS)
        .all();
    });
    if (!res || !Array.isArray(res.results)) return null;
    for (const row of res.results) {
      try {
        const r = JSON.parse(String(row.room_json || "{}"));
        if (r && r.code && matchesQueue(r) && Number(r.players || 1) < Number(r.max_players || 8) && !isOwnRoom(r)) {
          return normalizeRoomSerious(r);
        }
      } catch (_e) {}
    }
    return null;
  }

  async function lookupRoomOwner(env, code, now) {
    const room = await dbGetRoomByCode(env, code, now);
    return room && room.owner_cid ? String(room.owner_cid) : "";
  }

  async function enqueueSignal(env, targetId, fromId, payloadJson, now) {
    const pushMemSignal = () => {
      pruneMemoryRooms(now);
      if (!memSignals.has(targetId)) memSignals.set(targetId, []);
      memSignals.get(targetId).push({
        id: memSignalSeq++,
        from_id: fromId,
        payload_json: payloadJson,
        created_at: now
      });
    };

    if (!hasActiveD1(env)) {
      pushMemSignal();
      return;
    }
    const ok = await runD1(env, async (db) => {
      await db
        .prepare("INSERT INTO signal_queue_v2 (target_id, from_id, payload_json, created_at) VALUES (?1, ?2, ?3, ?4)")
        .bind(targetId, fromId, payloadJson, now)
        .run();
      return true;
    });
    if (!ok) {
      pushMemSignal();
    }
  }

  async function drainSignals(env, targetIds, now) {
    const rawList = Array.isArray(targetIds) ? targetIds : [targetIds];
    const ids = [...new Set(rawList.map((s) => String(s || "").trim()).filter(Boolean))];
    if (ids.length === 0) return [];

    const drainMemSignals = () => {
      pruneMemoryRooms(now);
      const collected = [];
      for (const tid of ids) {
        const list = memSignals.get(tid);
        if (list && list.length > 0) {
          collected.push(...list);
          memSignals.delete(tid);
        }
      }
      if (collected.length <= 25) return collected;
      collected.sort((a, b) => a.id - b.id);
      const out = collected.slice(0, 25);
      memSignals.set(ids[0], collected.slice(25));
      return out;
    };

    if (!hasActiveD1(env)) {
      return drainMemSignals();
    }

    const rows = await runD1(env, async (db) => {
      let res = null;
      if (ids.length === 1) {
        res = await db
          .prepare("SELECT id, from_id, payload_json FROM signal_queue_v2 WHERE target_id = ?1 AND created_at >= ?2 ORDER BY id ASC LIMIT 25")
          .bind(ids[0], now - SIGNAL_TTL_MS)
          .all();
      } else {
        res = await db
          .prepare("SELECT id, from_id, payload_json FROM signal_queue_v2 WHERE target_id IN (?1, ?2) AND created_at >= ?3 ORDER BY id ASC LIMIT 25")
          .bind(ids[0], ids[1], now - SIGNAL_TTL_MS)
          .all();
      }
      const items = res && Array.isArray(res.results) ? res.results : [];
      if (items.length > 0) {
        const maxId = Number(items[items.length - 1].id || 0);
        if (ids.length === 1) {
          await db
            .prepare("DELETE FROM signal_queue_v2 WHERE target_id = ?1 AND id <= ?2")
            .bind(ids[0], maxId)
            .run();
        } else {
          await db
            .prepare("DELETE FROM signal_queue_v2 WHERE target_id IN (?1, ?2) AND id <= ?3")
            .bind(ids[0], ids[1], maxId)
            .run();
        }
      }
      return items;
    });

    if (!Array.isArray(rows)) {
      return drainMemSignals();
    }
    const memRows = drainMemSignals();
    return memRows.length > 0 ? memRows.concat(rows) : rows;
  }

  // --- Карта мира (WorldMapPresence) ---
  function pruneLocalPresence(now) {
    for (const [k, entry] of localPresence.entries()) {
      const ttl = k.startsWith("http:") ? HTTP_PRESENCE_TTL_MS : SHARD_TTL_MS;
      if (now - entry.updatedAt > ttl) {
        localPresence.delete(k);
      }
    }
    for (const [sid, ts] of localTombstones.entries()) {
      if (now - ts > TOMBSTONE_TTL_MS) {
        localTombstones.delete(sid);
      }
    }
  }

  function hasActiveShortIdLocally(shortId, excludeKey = "") {
    for (const [k, entry] of localPresence.entries()) {
      if (k !== excludeKey && entry.shortId === shortId) return true;
    }
    return false;
  }

  function serializePresenceShard(now) {
    pruneLocalPresence(now);
    const pObj = {};
    for (const entry of localPresence.values()) {
      pObj[entry.shortId] = [entry.lat, entry.lon];
    }
    const dPts = [];
    for (const [sid, ts] of localTombstones.entries()) {
      if (now - ts <= TOMBSTONE_TTL_MS && !pObj[sid]) {
        dPts.push(sid);
      }
    }
    return {
      hasContent: Object.keys(pObj).length > 0 || dPts.length > 0,
      hasLiveEntities: Object.keys(pObj).length > 0,
      pointsJson: JSON.stringify({ p: pObj, d: dPts })
    };
  }

  async function flushPresenceShardToD1(env, forceUrgent = false, forceDeleteIfEmpty = false) {
    if (!hasActiveD1(env)) {
      if (env && env.DB) shardDirty = true;
      return false;
    }
    const now = Date.now();
    if (!forceUrgent && !forceDeleteIfEmpty && now - lastShardFlushAt < PRESENCE_FLUSH_MIN_MS) {
      shardDirty = true;
      return false;
    }
    const snap = serializePresenceShard(now);
    if (!snap.hasContent && !forceDeleteIfEmpty) {
      shardDirty = false;
      return true;
    }
    const mySid = getShardId();

    const ok = await runD1(env, async (db) => {
      const stmts = [];
      if (!snap.hasLiveEntities && forceDeleteIfEmpty) {
        stmts.push(db.prepare("DELETE FROM shard_state WHERE shard_id = ?1").bind(mySid));
      } else if (snap.hasContent) {
        stmts.push(
          db
            .prepare(
              "INSERT OR REPLACE INTO shard_state (shard_id, points_json, rooms_json, updated_at) VALUES (?1, ?2, ?3, ?4)"
            )
            .bind(mySid, snap.pointsJson, "{}", now)
        );
      }
      appendPruneStatements(db, stmts, now);
      if (stmts.length === 1) await stmts[0].run();
      else if (stmts.length > 1) await db.batch(stmts);
      return true;
    });

    if (ok === true) {
      shardDirty = false;
      lastShardFlushAt = now;
      return true;
    }
    shardDirty = true;
    return false;
  }

  async function refreshRemotePresenceShards(env, maxAgeMs) {
    if (!hasActiveD1(env)) return;
    const now = Date.now();
    if (now - lastShardsReadAt < maxAgeMs) return;

    const res = await runD1(env, async (db) => {
      return db
        .prepare("SELECT shard_id, points_json, updated_at FROM shard_state WHERE updated_at >= ?1 ORDER BY updated_at ASC")
        .bind(now - SHARD_TTL_MS)
        .all();
    });

    if (res && Array.isArray(res.results)) {
      const mySid = getShardId();
      const next = [];
      for (const row of res.results) {
        const rShardId = String(row.shard_id || "");
        if (!rShardId || rShardId === mySid) continue;
        let ptsObj = {};
        try {
          ptsObj = JSON.parse(String(row.points_json || "{}"));
        } catch (_e) {}
        next.push({
          shardId: rShardId,
          updatedAt: Number(row.updated_at || 0),
          pointsObj: ptsObj || {}
        });
      }
      cachedRemoteShards = next;
      lastShardsReadAt = Date.now();
    }
  }

  function buildMergedPointsList(now = Date.now()) {
    pruneLocalPresence(now);
    const merged = new Map();

    for (const sh of cachedRemoteShards) {
      const pObj = sh.pointsObj;
      if (Array.isArray(pObj.d)) {
        for (const sid of pObj.d) merged.delete(sid);
      }
      if (pObj.p && typeof pObj.p === "object") {
        for (const [sid, pair] of Object.entries(pObj.p)) {
          if (Array.isArray(pair) && pair.length >= 2) {
            merged.set(sid, [Number(pair[0]), Number(pair[1])]);
          }
        }
      }
    }

    for (const [sid, ts] of localTombstones.entries()) {
      if (now - ts <= TOMBSTONE_TTL_MS) merged.delete(sid);
    }
    for (const entry of localPresence.values()) {
      merged.set(entry.shortId, [entry.lat, entry.lon]);
    }

    return Array.from(merged.values());
  }

  async function onSocketClosed(conn, env) {
    const now = Date.now();
    if (conn.isPresence) {
      localPresence.delete(conn.cid);
      if (conn.shortId && !conn.hidden && !hasActiveShortIdLocally(conn.shortId, conn.cid)) {
        localTombstones.set(conn.shortId, now);
      }
      const snap = serializePresenceShard(now);
      await flushPresenceShardToD1(env, true, !snap.hasLiveEntities);
      return;
    }

    // При обрыве старого сокета сокращаем TTL только его комнат до grace-периода (не рвём комнату при кратковременном реконнекте)
    await dbCloseRooms(env, conn, "", now, false);
  }

  async function processMessage(conn, reply, msg, env) {
    const now = Date.now();
    const type = String(msg.type || "");

    // --- Карта мира (WorldMapPresence) ---
    if (type.startsWith("presence_")) {
      conn.isPresence = true;
      switch (type) {
        case "presence_hello": {
          const clientId = String(msg.client_id || "").trim().slice(0, 64) || conn.cid;
          const shortId = computeShortId(clientId);
          if (conn.shortId && conn.shortId !== shortId) {
            localPresence.delete(conn.cid);
            if (!hasActiveShortIdLocally(conn.shortId, conn.cid)) {
              localTombstones.set(conn.shortId, now);
            }
          }
          for (const [k, entry] of localPresence.entries()) {
            if (
              k !== conn.cid &&
              entry.shortId === shortId &&
              (k.startsWith("http:") || now - entry.updatedAt > SHARD_RENEW_INTERVAL_MS)
            ) {
              localPresence.delete(k);
            }
          }
          conn.shortId = shortId;
          conn.hidden = Boolean(msg.hidden);
          conn.inMenu = Boolean(msg.in_menu ?? true);
          conn.coords = conn.geo ? computeDeterministicGeo(clientId, conn.geo) : null;

          if (!conn.hidden && conn.coords) {
            localPresence.set(conn.cid, {
              shortId,
              lat: conn.coords.lat,
              lon: conn.coords.lon,
              updatedAt: now
            });
            localTombstones.delete(shortId);
            await flushPresenceShardToD1(env, true, false);
          } else {
            localPresence.delete(conn.cid);
          }

          await refreshRemotePresenceShards(env, 1_500);
          if (conn.inMenu) {
            const list = buildMergedPointsList(now);
            reply({ type: "presence_state", count: list.length, points: list });
          }
          break;
        }

        case "presence_privacy": {
          const hidden = Boolean(msg.hidden);
          const prevHidden = conn.hidden;
          conn.hidden = hidden;
          if (prevHidden !== hidden && conn.shortId) {
            if (hidden) {
              localPresence.delete(conn.cid);
              if (!hasActiveShortIdLocally(conn.shortId, conn.cid)) {
                localTombstones.set(conn.shortId, now);
              }
            } else if (conn.coords) {
              localPresence.set(conn.cid, {
                shortId: conn.shortId,
                lat: conn.coords.lat,
                lon: conn.coords.lon,
                updatedAt: now
              });
              localTombstones.delete(conn.shortId);
            }
            await flushPresenceShardToD1(env, true, false);
          }
          await refreshRemotePresenceShards(env, SHARDS_READ_POINTS_TTL_MS);
          const list = buildMergedPointsList(now);
          reply({ type: "presence_state", count: list.length, points: list });
          break;
        }

        case "presence_view": {
          const nowInMenu = Boolean(msg.in_menu);
          conn.inMenu = nowInMenu;
          if (nowInMenu) {
            if (shardDirty) await flushPresenceShardToD1(env, false, false);
            await refreshRemotePresenceShards(env, SHARDS_READ_POINTS_TTL_MS);
            const list = buildMergedPointsList(now);
            reply({ type: "presence_state", count: list.length, points: list });
          }
          break;
        }

        case "presence_ping": {
          conn.inMenu = Boolean(msg.in_menu);
          if (!conn.hidden && conn.coords && conn.shortId) {
            localPresence.set(conn.cid, {
              shortId: conn.shortId,
              lat: conn.coords.lat,
              lon: conn.coords.lon,
              updatedAt: now
            });
          }
          if (shardDirty || now - lastShardFlushAt >= SHARD_RENEW_INTERVAL_MS) {
            await flushPresenceShardToD1(env, false, false);
          }
          await refreshRemotePresenceShards(env, SHARDS_READ_POINTS_TTL_MS);
          if (conn.inMenu) {
            const list = buildMergedPointsList(now);
            reply({ type: "presence_state", count: list.length, points: list });
          }
          break;
        }

        case "presence_leave": {
          localPresence.delete(conn.cid);
          if (conn.shortId && !conn.hidden) {
            conn.hidden = true;
            if (!hasActiveShortIdLocally(conn.shortId, conn.cid)) {
              localTombstones.set(conn.shortId, now);
            }
            await flushPresenceShardToD1(env, true, false);
          }
          break;
        }
      }
      return;
    }

    // --- Протокол комнат и WebRTC-сигналинга (OnlineDispatcherClient) ---
    switch (type) {
      case "ping": {
        reply({ type: "pong", ts: Number(msg.ts || 0) });
        break;
      }

      case "hello": {
        bindConnClientId(conn, msg.client_id);
        break;
      }

      case "list_rooms": {
        const clientHash = typeof msg.hash === "string" ? msg.hash.trim() : "";
        const { list, hash } = await dbListPublicRooms(env, now);
        if (clientHash && clientHash === hash) {
          reply({ type: "rooms_unchanged", hash });
        } else {
          reply({ type: "rooms_list", rooms: list, hash });
        }
        break;
      }

      case "create_room": {
        const rIn = (msg.room && typeof msg.room === "object") ? msg.room : {};
        bindConnClientId(conn, rIn.host_client_id || msg.client_id);
        const created = await dbCreateRoom(env, conn, rIn, now);
        reply({ type: "room_created", room: created });
        break;
      }

      case "update_room": {
        const rUp = (msg.room && typeof msg.room === "object") ? msg.room : {};
        bindConnClientId(conn, rUp.host_client_id || msg.client_id);
        await dbUpdateRoom(env, conn, rUp, now);
        break;
      }

      case "close_room": {
        bindConnClientId(conn, msg.host_client_id || msg.client_id);
        const hostClientId = sanitizeClientId(msg.host_client_id || conn.hostClientId || conn.clientId);
        await dbCloseRooms(env, conn, hostClientId, now, true);
        conn.roomCode = "";
        break;
      }

      case "join_room": {
        bindConnClientId(conn, msg.client_id);
        const reqId = String(msg.req_id || "");
        const code = String(msg.code || "").trim().toUpperCase();
        if (!code) {
          reply({ type: "error", code: "", req_id: reqId, reason: "Введите код комнаты." });
          break;
        }
        const target = await dbGetRoomByCode(env, code, now);
        if (!target) {
          reply({
            type: "error",
            code,
            req_id: reqId,
            reason: `Комната с кодом ${code} не найдена или закрыта.`
          });
          break;
        }
        if (target.is_started) {
          reply({
            type: "error",
            code,
            req_id: reqId,
            reason: `Матч в комнате ${code} уже начался.`
          });
          break;
        }
        if (Number(target.players || 0) >= Number(target.max_players || 8)) {
          reply({
            type: "error",
            code,
            req_id: reqId,
            reason: `Комната ${code} заполнена.`
          });
          break;
        }
        reply({ type: "join_target", req_id: reqId, room: target });
        break;
      }

      case "quick_match": {
        bindConnClientId(conn, msg.client_id);
        const rawQMode = String(msg.queue_mode || "duel_1v1");
        const isSerious = msg.is_serious !== undefined ? Boolean(msg.is_serious) : rawQMode.endsWith(":serious");
        const baseQMode = rawQMode.replace(/:serious$/, "");
        const qMode = isSerious ? `${baseQMode}:serious` : baseQMode;
        const needed = Math.max(2, Number(msg.needed || 2));
        const matched = await dbFindQuickMatchRoom(env, qMode, conn, now);
        if (matched) {
          reply({ type: "join_target", room: matched, from_quick_match: true });
        } else {
          reply({
            type: "quick_match_waiting",
            queue_mode: qMode,
            is_serious: isSerious,
            found: 1,
            needed,
            text: `В очереди: 1/${needed} — ждём соперника...`
          });
        }
        break;
      }

      case "cancel_quick_match": {
        break;
      }

      case "turn_credentials_request": {
        // Без карты и платного Cloudflare TURN: STUN по умолчанию + опционально свой coturn/custom TURN
        const cfg = await buildIceConfig(env);
        reply({
          type: "turn_credentials",
          ok: true,
          has_turn: cfg.hasTurn,
          ice_servers: cfg.iceServers,
          ttl_sec: 3600
        });
        break;
      }

      case "signal": {
        bindConnClientId(conn, msg.client_id);
        const fromId = getConnSigId(conn);
        let targetId = String(msg.target_id || "").trim();
        const roomCode = String(msg.room_code || "").trim().toUpperCase();
        const sigPayload = (msg.payload && typeof msg.payload === "object") ? msg.payload : {};
        const kind = String(sigPayload.kind || "");
        // Никогда не перезаписываем явный стабильный target_id (кроме устаревшего cf_* у offer/punch или пустого target_id)
        if ((!targetId || (targetId.startsWith("cf_") && (kind === "rtc_offer" || kind === "udp_punch"))) && roomCode) {
          const resolvedOwner = await lookupRoomOwner(env, roomCode, now);
          if (resolvedOwner) targetId = resolvedOwner;
        }
        const payloadJson = JSON.stringify(sigPayload);
        if (payloadJson.length > MAX_SIGNAL_PAYLOAD_CHARS) {
          break;
        }
        if (targetId && targetId !== fromId && targetId !== conn.cid) {
          await enqueueSignal(env, targetId, fromId, payloadJson, now);
        }
        break;
      }

      case "signal_poll": {
        bindConnClientId(conn, msg.client_id);
        const rows = await drainSignals(env, [conn.clientId, conn.cid], now);
        for (const row of rows) {
          let parsed = {};
          try {
            parsed = JSON.parse(String(row.payload_json || "{}"));
          } catch (_e) {}
          reply({
            type: "signal",
            from_id: String(row.from_id || ""),
            payload: parsed
          });
        }
        break;
      }
    }
  }

  function handleWebSocket(request, geoCoord, env, ctx) {
    const pair = new WebSocketPair();
    const [client, server] = Object.values(pair);
    server.accept();

    const cid = `cf_${Date.now()}_${nextId++}`;
    const conn = {
      cid,
      clientId: "",
      ip: request.headers.get("CF-Connecting-IP") || "",
      geo: geoCoord,
      hostClientId: "",
      roomCode: "",
      isPresence: false,
      shortId: "",
      hidden: false,
      inMenu: false,
      coords: null,
      closed: false,
      queue: Promise.resolve()
    };

    function reply(obj) {
      if (conn.closed) return;
      try {
        server.send(JSON.stringify(obj));
      } catch (_e) {}
    }

    function runCleanup() {
      if (conn.closed) return;
      conn.closed = true;
      conn.queue = conn.queue.then(() => onSocketClosed(conn, env)).catch((err) => {
        console.error("[obi94-worker] onSocketClosed error:", err);
      });
      if (ctx && typeof ctx.waitUntil === "function") {
        ctx.waitUntil(conn.queue);
      }
    }

    server.addEventListener("message", (event) => {
      let msg = null;
      try {
        msg = JSON.parse(event.data);
      } catch (_e) {
        return;
      }
      if (!msg || typeof msg !== "object") return;
      // Отвечаем на ping немедленно в обход очереди D1, чтобы медленные запросы не рвали keepalive
      if (msg.type === "ping") {
        reply({ type: "pong", ts: Number(msg.ts || 0) });
        return;
      }
      const task = conn.queue.then(() => processMessage(conn, reply, msg, env)).catch((err) => {
        console.error("[obi94-worker] processMessage error:", msg.type, err);
      });
      conn.queue = task;
      if (ctx && typeof ctx.waitUntil === "function") {
        ctx.waitUntil(task);
      }
    });

    server.addEventListener("close", runCleanup);
    server.addEventListener("error", runCleanup);

    return new Response(null, { status: 101, webSocket: client });
  }

  async function handleRequest(request, geoCoord, env, ctx) {
    if (request.method === "OPTIONS") {
      return new Response(null, { status: 204, headers: CORS_HEADERS });
    }

    const upgradeHeader = request.headers.get("Upgrade");
    if (upgradeHeader && upgradeHeader.toLowerCase() === "websocket") {
      return handleWebSocket(request, geoCoord, env, ctx);
    }

    const url = new URL(request.url);
    const path = url.pathname;
    const now = Date.now();

    if (path === "/presence/heartbeat" && request.method === "POST") {
      let body = {};
      try {
        body = await request.json();
      } catch (_e) {
        body = {};
      }
      const clientId = String(body.client_id || "").trim().slice(0, 64);
      if (clientId && geoCoord) {
        const shortId = computeShortId(clientId);
        const coords = computeDeterministicGeo(clientId, geoCoord);
        localTombstones.delete(shortId);
        localPresence.set(`http:${shortId}`, {
          shortId,
          lat: coords.lat,
          lon: coords.lon,
          updatedAt: now
        });
        await flushPresenceShardToD1(env, false, false);
      }
      await refreshRemotePresenceShards(env, SHARDS_READ_POINTS_TTL_MS);
      const list = buildMergedPointsList(now);
      return jsonResponse({
        ok: true,
        count: list.length,
        points: list.map(([lat, lon]) => ({ lat, lon }))
      });
    }

    if (path === "/presence/leave" && request.method === "POST") {
      let body = {};
      try {
        body = await request.json();
      } catch (_e) {
        body = {};
      }
      const clientId = String(body.client_id || "").trim().slice(0, 64);
      if (clientId) {
        const shortId = computeShortId(clientId);
        const key = `http:${shortId}`;
        localPresence.delete(key);
        if (!hasActiveShortIdLocally(shortId, key)) {
          localTombstones.set(shortId, now);
        }
        await flushPresenceShardToD1(env, true, false);
      }
      return jsonResponse({ ok: true });
    }

    if (path === "/presence/points" && request.method === "GET") {
      await refreshRemotePresenceShards(env, SHARDS_READ_POINTS_TTL_MS);
      const list = buildMergedPointsList(now);
      return jsonResponse({
        ok: true,
        count: list.length,
        points: list.map(([lat, lon]) => ({ lat, lon }))
      });
    }

    await refreshRemotePresenceShards(env, SHARDS_READ_POINTS_TTL_MS);
    const list = buildMergedPointsList(now);
    return jsonResponse({
      service: "obi94-dispatcher",
      status: "online",
      storage: hasActiveD1(env) ? "d1" : "memory",
      schema_version: 2,
      last_d1_error: (lastD1Error && now - lastD1ErrorAt < 300_000) ? lastD1Error : "",
      shard_id: getShardId(),
      presence_count: list.length,
      turn_mode: getTurnMode(env),
      hint: "Connect via WebSocket (wss://) from obi94 game client"
    });
  }

  return { handleRequest };
}

const sharedState = createDispatcherState();

export { parseGeoCoord, parseGeoFromCf, createDispatcherState };

export default {
  async fetch(request, env, ctx) {
    const geo = parseGeoFromCf(request.cf);
    return sharedState.handleRequest(request, geo, env, ctx);
  }
};
# Инфраструктура сообщества obi94

> Документ-решение. Дата составления: 2026-11-28. Статус: **план, ничего пока не создано**.
> Для ИИ-агента: прочитай этот файл целиком, прежде чем настраивать Discord, GitHub, Mod.io или писать код обмена контентом. Не меняй выбор без вопроса пользователю.
> Факты о сторонних сервисах взяты из веб-поиска, а не из их договоров. **Перед запуском перепроверь пункты из раздела 9 на официальных сайтах.**

## 1. Принципы проекта (почему так)

- Игра бесплатная, open source, лицензия **AGPL-3.0**.
- Цель: игроки соревнуются в *игровом формате*, а не заучивают трассу. Навык полёта переносится в другие FPV-игры и в реальность.
- Из этого следуют требования к инфраструктуре:
  1. **Бесплатно и надолго.** Никаких сервисов, которые ограничат или начнут брать деньги из-за роста.
  2. **Не привязываться к одному сервису.** Контент и идеи должны переживать закрытие любого сервиса.
  3. **Низкий порог входа.** Игроки-пилоты не обязательно программисты.
  4. **Открытость.** Всё публично, с поиском, чтобы идеи не дублировались.

## 2. Итоговая схема

| Задача | Главный выбор | Запасной вариант |
|---|---|---|
| Общение, голос, поиск тиммейтов | **Discord** | Matrix/Element (позже, если Discord подведёт) |
| Карты, шаблоны, паки шаблонов, материалы, паки материалов | **Mod.io** + зеркало на GitHub | Только GitHub-репозиторий контента, затем свой сайт |
| Идеи, баги, отзывы, споры, голосование | **GitHub Discussions** (идеи, вопросы) + **GitHub Issues** (подтверждённые баги, задачи) | Fider (нужен свой сервер), Discourse (платный хостинг или свой сервер) |
| Новости и релизы | **GitHub Releases** + канал `#объявления` в Discord | Сайт на GitHub Pages |
| Исходный код | **GitHub** | Зеркало на Codeberg/GitLab |

Связка: релиз на GitHub → бот или webhook пишет в `#объявления`. Карта на Mod.io → показывается в игре и в канале `#карты-и-контент`.

## 3. Общение: Discord

**Почему:** бесплатно, голосовые каналы, игроки уже там, легко находить тиммейтов.

**Недостатки:** плохо ищется через Google, история тонет в потоке, сервис закрытый. Поэтому **идеи и баги в Discord не хранятся**. Там их только обсуждают и отправляют в GitHub.

**Структура сервера:**

- Информация: `#правила`, `#объявления` (только чтение), `#ссылки` (GitHub, Mod.io, скачать игру).
- Общение: `#общий`, `#флуд`, `#показать-полёт` (видео и клипы).
- Игра: `#поиск-тиммейтов`, `#помощь-новичкам`, `#настройки-дрона`.
- Контент: `#карты-и-контент` (новые карты, шаблоны), `#мапперам`.
- Обратная связь: `#идеи-и-баги` — только инструкция «пиши в GitHub» и ссылки. Либо канал-форум со ссылкой на GitHub.
- Голосовые: «Свободный полёт», «Гонки/дуэли», «Обучение новичков», «Тихая комната».
- Роли: Новичок, Пилот, Маппер, Тестер, Модератор, Разработчик.
- Правила: вежливость, запрет на пиратский контент, «ищи в GitHub перед тем, как писать идею».

**Нюансы:**
- Включить проверку (подтверждённая почта) против ботов.
- Минимум два модератора, чтобы сервер не зависел от одного человека.
- Сохранить приглашение без срока действия и закрепить его в README.
- Резервный план: список участников не экспортируется, поэтому дублируй новости в GitHub Releases.

## 4. Идеи, баги, обсуждения: GitHub

### Выбор: Discussions + Issues

- **Discussions** — идеи, отзывы, вопросы, споры. Есть голосование (👍/upvote в категории Ideas), ответы, поиск, подсказка похожих тем.
- **Issues** — только подтверждённые баги и принятые задачи. Идею, которую принимают, превращают в Issue прямо из Discussion.
- **Бесплатно и навсегда:** это часть GitHub, для публичного репозитория без лимитов на пользователей.

### Категории Discussions

| Категория | Формат | Для чего |
|---|---|---|
| 📢 Объявления | Announcement | Новости (пишут только мейнтейнеры) |
| 💡 Идеи | Ideas (с голосованием) | Предложения механик и функций |
| 🐛 Проблемы | Q&A / Issues | Сначала проверка, потом Issue |
| ❓ Вопросы | Q&A | Помощь по игре |
| 🎬 Показать полёт | Show and tell | Видео, клипы, достижения |
| 🗺 Карты и контент | General | Обсуждение карт, поиск мапперов |
| 💬 Общее | General | Всё остальное |

### Шаблоны Issues (создать в `.github/ISSUE_TEMPLATE/`)

- `bug_report.yml`: версия игры, ОС, видеокарта, шаги воспроизведения, ожидаемый и фактический результат, лог/видео.
- `config.yml`: отключить пустые Issues и направить идеи в Discussions.
- Метки: `bug`, `confirmed`, `needs-info`, `duplicate`, `idea-accepted`, `good first issue`, `map-editor`, `multiplayer`, `physics`.

### Важное правило «ищи перед тем, как писать»

Закрепить в Discussions и в `CONTRIBUTING.md`: прежде чем создавать идею, воспользуйся поиском. Если есть похожая, поддержи её голосом и добавь детали в комментарий.

### Недостаток и решение

Нужен аккаунт GitHub, а не все пилоты его имеют. Решение: принимать идеи ещё и в Discord (`#идеи-и-баги`), а модератор переносит их в Discussions со ссылкой на автора. Регистрация на GitHub бесплатна и занимает минуту, это нужно объяснить в `#ссылки`.

### Альтернативы

| Вариант | Плюсы | Минусы | Вывод |
|---|---|---|---|
| **Fider** | Доска идей с голосованием и статусами, open source | Нужен сервер, Postgres и почта. Не «абсолютно бесплатно навсегда» | Запасной, если GitHub окажется неудобным |
| **Discourse** | Мощный форум и поиск, похожие темы при создании | Платный хостинг или свой сервер | Запасной, если сообщество сильно вырастет |
| **Canny** | Лучшее решение для голосования | Бесплатно только до ~25 пользователей, закрытый | Не подходит |
| **Reddit (сабреддит)** | Бесплатно, привычно | Плохо для багов и статусов задач | Дополнение для обсуждения, не основа |

## 5. Контент сообщества: Mod.io

### Что распространяем

Карты (`.obimap`), шаблоны, паки шаблонов, материалы и паки материалов. Это файлы, а значит, плагин для Godot не нужен: игра скачивает файл и кладёт его в папку `user://...`.

### Почему Mod.io

- Бесплатный тариф для инди.
- Не привязан к Steam или другому магазину (у проекта open source и свой дистрибутив).
- Есть рейтинги, комментарии, теги, подписки, поиск и страницы автора.
- Антивирусная проверка и CDN.
- REST API: можно работать без SDK через `HTTPRequest`.
- Настраивается модерация (очередь одобрения контента, фильтры).

### Как работает без плагина (схема для разработчика)

1. Регистрация игры в панели Mod.io и получение **API-ключа** и **ID игры**. Игра сначала в скрытом (preview) состоянии.
2. Чтение каталога: `GET /v1/games/{game-id}/mods` с `api_key` (публичный каталог читается без входа).
3. Скачивание: `GET /v1/games/{game-id}/mods/{mod-id}/files` → поле `download.binary_url` → скачать через `HTTPRequest` → распаковать в папку контента. **Ссылка скачивания временная** (`date_expires`), её нельзя хранить, нужно запрашивать заново перед скачиванием.
4. Вход игрока (для подписок, оценок, комментариев, загрузки): OAuth2 по почте — `POST /v1/oauth/emailrequest`, затем `POST /v1/oauth/emailexchange` (код из письма) → `access_token`. Токен хранить локально в `user://`, но **не в** `settings.cfg` как открытый текст без нужды.
5. Загрузка своей карты: `POST /v1/games/{game-id}/mods` и загрузка файла. Для первой версии допустимо загружать **вручную через сайт Mod.io**, а скачивание сделать в игре.
6. Лимиты API: ключ игры без жёсткого лимита, токен пользователя порядка 60 запросов в минуту на запись. Кэшировать каталог, не опрашивать каждый кадр.

> Точные имена эндпоинтов и лимиты сверить с официальной документацией Mod.io перед реализацией (их версия могла измениться).

### Нюансы, которые нужно решить

- **Условия Mod.io (Terms of Use).** Автор остаётся владельцем контента и даёт Mod.io и разработчику игры неисключительную лицензию на размещение и раздачу. Игра должна показывать игроку **согласие с условиями Mod.io** перед регистрацией, если вход идёт через игру.
- **Лицензия на контент сообщества.** Лицензия AGPL-3.0 относится к коду. Карты, шаблоны и материалы игроков — отдельный вопрос. Рекомендация: попросить авторов выбирать **CC BY 4.0** или **CC BY-SA 4.0** (разрешает использовать и менять с указанием автора) и записать это в правилах загрузки. Контент с чужими авторскими правами (чужие модели, логотипы, текстуры) запрещён.
- **Защита карт.** В проекте есть `docs/MAP_PROTECTION_FORMAT.md`. Если защищённые карты нельзя копировать, это противоречит идее открытой раздачи. Решить: какие карты можно выкладывать на Mod.io (открытые) и как ведут себя защищённые.
- **Безопасность файлов.** `.obimap`, шаблоны и материалы — это данные, а не код. Игра должна читать их безопасно: проверять размер и формат, **не выполнять скрипты из скачанных файлов** (никакого `load()` пользовательских `.gd`/`.tscn`, если в них может быть код) и проверять путь распаковки на `../`.
- **Размер файлов.** Mod.io разрешает файлы порядка гигабайт, но игре лучше ограничить размер карты и пака (например, значение выберет разработчик) и показывать предупреждение.
- **Модерация.** Включить очередь одобрения, пока сообщество маленькое, либо ограничить новые аккаунты. Нужны правила и способ жалоб (DMCA/нарушение).
- **Версии.** В метаданные мода писать версию формата `.obimap`, чтобы старая игра не пыталась открыть новую карту.
- **Мультиплеер.** Если у игроков в одной комнате разные карты, у них должна быть проверка совпадения (по хэшу/ID мода). Это затрагивает сетевой код (`NetworkManager`), решение отдельным планом.
- **Работа офлайн.** Скачанные карты лежат в папке и работают без интернета.

### Зеркало и выход из Mod.io

Чтобы не зависеть от одного сервиса:
- Раз в релиз складывать избранные карты и паки в репозиторий `obi94-community-content` (или в GitHub Releases) вместе с файлом `CREDITS`/лицензией автора.
- Открытый формат `.obimap` и документация к нему — чтобы любой мог сделать свой сайт.
- Структура метаданных: `id`, `название`, `автор`, `версия игры`, `версия формата`, `лицензия`, `теги`, `хэш`. Так миграция на другой сервис станет простой.

### Альтернативы для контента

| Вариант | Плюсы | Минусы | Вывод |
|---|---|---|---|
| **Mod.io** | Рейтинги, комментарии, API, бесплатно | Внешний сервис, свои условия | **Главный** |
| **Steam Workshop** | Огромная аудитория | Нужна игра в Steam (платный взнос, привязка) | Только если игра выйдет в Steam |
| **GitHub-репозиторий контента** | Бесплатно и навсегда, прозрачная история | Нет рейтингов и удобных страниц | Зеркало и запасной вариант |
| **Свой сайт/сервер** | Полный контроль | Деньги, поддержка, безопасность, модерация | Только позже, если вырастет сообщество |
| **Cloudflare R2/Workers** | В проекте уже есть `docs/cloudflare_worker` | Нужно писать каталог, рейтинги и модерацию самому | Вариант на будущее |
| **itch.io, ModDB, Nexus Mods** | Аудитория, бесплатно | Нет удобного API для игры, ручная загрузка | Для анонсов, не для встроенного обмена |

## 6. Новости и релизы

- **GitHub Releases** — главный источник: версии, список изменений, файлы для скачивания.
- **Discord `#объявления`** — копия для людей. Можно подключить webhook GitHub → Discord.
- **README и `CHANGELOG.md`** — актуальные ссылки и история.
- Версионирование: `MAJOR.MINOR.PATCH`, замечания к релизу на русском и английском (аудитория международная).
- Позже при необходимости: сайт на GitHub Pages (бесплатно) со страницей скачивания и новостями.

## 7. Что надо сделать (порядок)

1. **Зарезервировать имена** везде (Discord-сервер, организация GitHub, игра на Mod.io, домен — по желанию), пока они свободны.
2. **GitHub:** включить Discussions, создать категории, шаблоны Issues, `CONTRIBUTING.md`, `CODE_OF_CONDUCT.md`, закрепить правило «ищи перед написанием».
3. **Discord:** создать сервер по структуре из раздела 3, роли, правила, модераторы, постоянное приглашение, webhook с GitHub.
4. **Mod.io:** зарегистрировать игру (скрытую), прочитать условия, выбрать лицензию контента, написать правила загрузки, настроить теги и очередь модерации.
5. **README:** добавить ссылки на Discord, Discussions и Mod.io.
6. **Код (отдельный план по `plans/`):** браузер контента в игре, скачивание в папку, безопасная загрузка, учёт версий и мультиплеера. Начать только после пункта 4.
7. **Правила контента:** документ с лицензией (CC BY / CC BY-SA), запретом на чужие права и порядком жалоб.

## 8. Риски

| Риск | Что делать |
|---|---|
| Mod.io поменяет условия или закроется | Зеркало контента и открытый формат; игра ходит через один слой-адаптер (`ContentProvider`), который можно заменить |
| Discord заблокирует или потеряет историю | Важное хранить в GitHub; заранее держать запасной канал связи (Matrix/почта) |
| GitHub-аккаунт не у всех игроков | Приём идей в Discord и перенос модератором |
| Спам и злоупотребления | Модерация, проверка почты, роли, очередь одобрения на Mod.io |
| Вредоносные файлы | Читать только данные, не выполнять код, проверять размеры и пути |
| Нарушение авторских прав в картах | Правила, жалобы, быстрое удаление, лицензия CC |
| Единственный администратор | Минимум два человека с правами администратора везде |

## 9. Что проверить перед запуском (не подтверждено)

- [ ] Условия Mod.io (Terms of Use, Acceptable Use, правила для разработчиков игр): актуальные лимиты хранилища и трафика на бесплатном тарифе, есть ли комиссии или обязательные условия.
- [ ] Допускает ли Mod.io игру с открытым исходным кодом, которую раздают вне магазинов, и нужна ли какая-то модерация игры при публикации из скрытого режима.
- [ ] Можно ли хранить API-ключ игры в открытом исходном коде (в open source репозитории он будет виден всем). Выяснить, какой тип ключа допустим для публичных клиентов, и не хранить секретные ключи в коде.
- [ ] Актуальные эндпоинты и лимиты REST API v1.
- [ ] Лицензии для контента сообщества: подтвердить выбор CC BY или CC BY-SA, совместимость с AGPL для встроенных в игру материалов.
- [ ] Возрастные ограничения и правила обработки данных (GDPR) при входе через почту.
- [ ] Текущие ограничения GitHub Discussions (категории, голосование только в Ideas-формате).

## 10. Что не входит в этот документ

- Реализация кода (отдельный план).
- Монетизация. Проект бесплатный, платный контент Mod.io **не включать**.
- Изменение сетевого протокола и формата `.obimap`.
