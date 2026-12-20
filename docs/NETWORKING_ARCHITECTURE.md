# obi94 Networking Architecture (Free Self-Sustaining Online)

> This document describes the hybrid online multiplayer architecture built on Godot WebRTC, a free Cloudflare Worker dispatcher, and LAN/direct-IP ENet fallback — with zero mandatory hosting costs.

---

## 1. Goals and Core Principles

1. **Zero mandatory cost:** no monthly server rental fees required from the project author.
2. **Self-sustaining (zero-maintenance):** the game remains playable even if the original author stops hosting or removes their accounts.
3. **No third-party VPN required:** one-click matchmaking without Radmin VPN, Hamachi, port forwarding, or public static IPs.
4. **Pure open-source (AGPL-3.0):** no proprietary SDKs (no Steamworks or Epic Online Services).

---

## 2. High-Level Topology

Multiplayer uses a hybrid P2P (peer-to-peer) architecture:

```
                        ┌────────────────────────────────────────┐
                        │       Google STUN (Free Service)       │
                        │        stun.l.google.com:19302         │
                        └──────────────────┬─────────────────────┘
                                           │ External IP / NAT discovery
                                           ▼
┌───────────────────────┐        Signaling handshake       ┌───────────────────────┐
│   Cloudflare Worker   │ ◄──────────────────────────────► │   Cloudflare Worker   │
│  (Room dispatcher /   │        (WebSockets, $0/mo)       │   (Server browser /   │
│     Matchmaking)      │                                  │       Signaling)      │
└───────────────────────┘                                  └───────────────────────┘
            ▲                                                          ▲
            │                                                          │
    [Player 1 (Host)] ═══════════════════════════════════════════ [Player 2 (Client)]
                            Direct P2P game traffic
                       (WebRTC: transforms, sticks, ball)
```

1. **Google STUN (`stun.l.google.com:19302`):** free STUN service that helps peers discover their external addresses and traverse home NAT routers.
2. **Cloudflare Worker (Dispatcher):** lightweight script that tracks open rooms and relays the initial WebRTC signaling handshake.
3. **Direct WebRTC Data Channel:** once connected, all real-time gameplay traffic flows directly between peers with minimal latency.

---

## 3. Online Menu Modes

The **Online** section provides 4 ways to play:

### 1. Quick Match (Matchmaking)
* Pick a format (**1v1**, **2v2**, or **4v4 / 5v5**) and press **Play**.
* **Under the hood:**
  1. Queries the room queue on the Cloudflare Worker.
  2. If a matching open room is waiting, joins it immediately.
  3. Otherwise registers a new room and waits for other players.
  4. When the lobby fills, peers measure RTT and select the best-connected host to start the match.

### 2. Room & Server Browser
* Table of open lobbies with filters (mode, map, player count, ping).
* Also lists **community-run dedicated servers** hosted by players and FPV clubs.

### 3. Private Room (Join by Code)
* Creates a private lobby with a short code (e.g. `OBI-581`) or password.
* Friends enter the code to join the lobby directly.

### 4. LAN / Direct IP (ENet)
* Preserves direct ENet connections for local networks, offline play, Radmin VPN, or direct IP connections.

---

## 4. Authority Distribution

In P2P multiplayer without a paid central game server, authority is split as follows:

1. **Player drone physics (client-authoritative):**
   * Each player simulates their own drone locally.
   * This is essential for FPV feel: stick response is instantaneous (0 ms local input delay).
   * Positions and rotations are transmitted to other peers with interpolation.
2. **Ball physics, timer, and score (host-authoritative):**
   * The room host simulates ball physics and confirms goals/round events.
   * Ball state is synchronized to all connected clients.
3. **Host migration (planned enhancement):**
   * If the host disconnects mid-match, ownership transfers to the next best-connected peer.

---

## 5. Staying Within Cloudflare Free Limits

* **Problem:** the Cloudflare Workers free tier allows 100,000 requests/day. Polling every second ("any rooms?") would exhaust that quota quickly.
* **Solution:** **WebSockets (WebSocket Hibernation API)**.
  * Entering the Online screen opens a single persistent WebSocket connection.
  * Cloudflare counts that as **1 request** for the entire session.
  * The socket hibernates when idle; the server pushes updates only when rooms change.

---

## 6. Related Files

- Client dispatcher: `scripts/net/online_dispatcher_client.gd`
- World map presence: `scripts/net/world_map_presence.gd`
- Cloudflare Worker source: [cloudflare_worker/worker.js](cloudflare_worker/worker.js)
- Deployment guide: [cloudflare_worker/README_DEPLOY.md](cloudflare_worker/README_DEPLOY.md)
