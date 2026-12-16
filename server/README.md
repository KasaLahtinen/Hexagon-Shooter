# Hexagon Shooter High Score Backend (`server/`)

MIT-licensed backend package for Milestone 6 (`#38`, `#39`, `#40`), designed for **Node-RED (`red.nekrodomos.eu`)** behind the **`shell.nekrodomos.eu`** reverse-proxy gatekeeper, with zero third-party trackers and zero `NonFreeNet` opacity.

## Contents

| File | Purpose |
|---|---|
| `schema.sql` | PostgreSQL 14+ schema (`players`, `sessions`, `device_codes`, `run_sessions`, `scores`, `audit_rejections`) |
| `openapi.yaml` | OpenAPI 3.1 contract for `https://scores.nekrodomos.eu` |
| `nodered_flows.json` | Importable Node-RED flow implementing `/v1/*` and `/auth/*` routes + JS anti-cheat validation |
| `nginx_scores.nekrodomos.eu.conf` | Strict Nginx allowlist reverse proxy for `shell.nekrodomos.eu` |
| `mock_server.py` | Zero-dependency Python 3 stdlib local server for offline/CI testing |
| `test_anticheat.py` | Unit + Node-RED flow + HTTP end-to-end verification suite |

---

## 1. PostgreSQL & Node-RED Setup (`red.nekrodomos.eu`)

1. Apply `schema.sql` to your PostgreSQL database:
   ```bash
   psql "$DATABASE_URL" -f server/schema.sql
   ```
2. Expose a `pg` connection pool in Node-RED `settings.js` (`functionGlobalContext.pgPool`):
   ```js
   const { Pool } = require('pg');
   functionGlobalContext: {
       pgPool: new Pool({ connectionString: process.env.DATABASE_URL })
   }
   ```
3. Set the following environment variables on the Node-RED service:
   - `PUBLIC_BASE_URL=https://scores.nekrodomos.eu`
   - `OAUTH_PROVIDER_NAME=github` *(or `nekrodomos` / `google`)*
   - `OAUTH_AUTHORIZE_URL=...`
   - `OAUTH_TOKEN_URL=...`
   - `OAUTH_USERINFO_URL=...`
   - `OAUTH_CLIENT_ID=...`
   - `OAUTH_CLIENT_SECRET=...`
   - `SESSION_SIGNING_SECRET=<64-char random hex>`
4. Import `server/nodered_flows.json` in the Node-RED editor and deploy.

---

## 2. Gatekeeper Reverse Proxy (`shell.nekrodomos.eu`)

1. Point DNS `scores.nekrodomos.eu` (`A` / `AAAA` or `CNAME`) to `shell.nekrodomos.eu`.
2. Issue TLS certificate via Certbot (`--webroot` or `--nginx`).
3. Install `server/nginx_scores.nekrodomos.eu.conf` (adjusting `red_nekrodomos_upstream` if needed).
   - **Important:** `proxy_pass http://red_nekrodomos_upstream;` intentionally has **no trailing slash** so exact paths pass verbatim to Node-RED.
   - Only `/v1/*` (including `POST /v1/feedback` for authenticated in-app bug reports & feedback), `/pair`, and `/auth/{verify,login,callback,approve}` are exposed; all other paths return `404` so the Node-RED admin UI stays firewalled.

---

## 3. Local Mock Server & Automated Tests

Run the full unit + Node-RED flow + HTTP end-to-end test suite locally:

```bash
python3 server/test_anticheat.py
```

Or run the mock server interactively on `http://127.0.0.1:8787`:

```bash
python3 server/mock_server.py --port 8787
```
