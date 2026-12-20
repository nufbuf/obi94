# How Google STUN and Cloudflare Worker Work (Simple Guide)

## 1. Google STUN (`stun.l.google.com:19302`) — Works Automatically
* **What it is:** a free lookup server operated by Google. When you open the **Online** menu, the game asks Google: *"What is my router's public address?"* — and gets the answer in milliseconds.
* **Do you need to sign up?** **No.** No accounts, API keys, or extra setup are required. It is built into the game and works out of the box.

---

## 2. Local Auto-Mode — Works Out of the Box
* Without connecting a Cloudflare Worker, the game automatically activates its **built-in local dispatcher**.
* You can launch **2 game windows on the same PC** right away and test:
  - Quick Match ("PLAY"),
  - Public room browser,
  - Private rooms via `OBI-XXX` codes.

---

## 3. Cloudflare Worker — Internet Multiplayer Between Players (Free)
To let players in different cities or countries see each other's rooms without Radmin VPN, deploy the free signaling worker once (takes about 3 minutes):

1. Go to **[dash.cloudflare.com](https://dash.cloudflare.com/)** and create a free account (no credit card required).
2. In the left sidebar, open **Compute (Workers) → Workers & Pages** and click **Create**.
3. Click **Create Worker**, choose any name (for example, `obi94-lobby`), and click **Deploy**.
4. Click **Edit code** (top-right corner).
5. Delete the sample code on the left, paste the full contents of [`worker.js`](worker.js) from this folder, and click **Deploy** (top-right).
6. Copy your worker's URL and replace `https://` at the beginning with `wss://`:
   * Example: `wss://obi94-lobby.your-name.workers.dev`
7. In the game, open **Online → Cloud Settings**, paste your `wss://...` URL, and click **Apply**.
   * To bake the URL in for all players at build time, set `cloudflare_ws_url` in [`scripts/net/online_dispatcher_client.gd`](../../scripts/net/online_dispatcher_client.gd).

---

## 4. Global World Map and Cross-Region Rooms (Cloudflare D1 — Free, No CLI)
The updated [`worker.js`](worker.js) uses the free **Cloudflare D1** database so players worldwide (Europe, Americas, Asia, etc.) can see each other on the world map, browse all open rooms, and join via `OBI-XXX` codes. Tables are created automatically and stale records are cleaned up with zero maintenance.

### One-Time Setup in the Cloudflare Dashboard (2 minutes):
1. Sign in at **[dash.cloudflare.com](https://dash.cloudflare.com/)**.
2. In the left sidebar, go to **Storage & Databases → D1 SQL Database**.
3. Click **Create Database**, name it `obi94-db`, and click **Create** (no manual SQL needed — the worker creates tables on first run).
4. Open your worker (**Compute (Workers) → Workers & Pages → your worker**, e.g. `obi94-lobby`):
   - First click **Edit code**, paste the full contents of [`worker.js`](worker.js), and click **Deploy**.
   - Return to the worker page, open **Settings → Bindings**, and click **Add**.
   - Choose type **D1 database**:
     - **Variable name:** `DB` *(strictly uppercase `DB`)*
     - **D1 database:** select `obi94-db`
   - Click **Save / Deploy**.
5. **Verify the connection:** open `https://obi94-lobby.your-name.workers.dev/` in a browser — the JSON response should contain `"storage":"d1"`.

---

### Updating an Existing Worker (Current Version with `rooms_unchanged` and `is_serious`)
If you already created the worker earlier, you do not need to recreate `obi94-db` or its bindings — just update the script:
1. Open [dash.cloudflare.com](https://dash.cloudflare.com/) → **Compute (Workers) → Workers & Pages** → your worker (e.g. `obi94-lobby`).
2. Click **Edit code** (top-right).
3. Select all and delete the old code (`Ctrl+A` → `Delete`).
4. Paste the entire contents of [`worker.js`](worker.js) (`Ctrl+V`).
5. Click **Deploy** (top-right) and wait for confirmation.
6. Verify: open `https://<worker-name>.workers.dev/` in your browser — you should see JSON with `"status":"online"` and `"storage":"d1"`. Older clients remain compatible.

---

## 5. Direct WebRTC P2P and Optional Self-Hosted TURN (No Card Required)
By default, the game connects players directly using WebRTC + free STUN servers (`stun.l.google.com`, `stun.cloudflare.com`). You do **not** need to attach a credit card to Cloudflare Realtime or configure paid `TURN_KEY_ID` / `TURN_KEY_API_TOKEN` variables.

If a self-hoster wants to add a fallback TURN relay for the rare case where **both** players are behind symmetric mobile NAT, configure any of these environment variables under **Settings → Variables and Secrets**:

### Option A — Self-Hosted Open-Source `coturn` (Ephemeral HMAC Credentials):
* `COTURN_URLS` — comma-separated URLs, e.g. `turn:turn.myserver.com:3478?transport=udp` (use UDP because `libjuice` does not support TCP/TLS TURN).
* `COTURN_SECRET` (type Secret) — shared `static-auth-secret` from your `coturn` config.

### Option B — Any Compatible TURN Server with Static Credentials:
* `CUSTOM_TURN_URLS` — comma-separated URLs (`turn:host:3478?transport=udp`).
* `CUSTOM_TURN_USERNAME` and `CUSTOM_TURN_CREDENTIAL` — username and password (if required).

When none of these variables are set, the worker responds with `"turn_mode": "stun_only"`, and the game runs completely free with no card required.
