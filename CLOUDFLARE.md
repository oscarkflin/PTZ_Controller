# Publishing to Cloudflare Pages (Multi-Church Setup)

The web UI in `static/` is a pure static site (no build step) and is open to anyone with no passcode wall. Each church enters its own **Church bridge server URL** and **camera IP** in the Connection panel; those values are saved only in that user's browser (`localStorage`), never hardcoded on the public website.

## 1. Deploy the Website to Cloudflare Pages (no CLI needed)

1. Go to **Cloudflare Dashboard → Workers & Pages → Create → Pages → Connect to Git**.
2. Select **`oscarkflin/PTZ_Controller`**.
3. Configure the build:
   - **Production branch:** `python-local-controller`
   - **Framework preset:** `None`
   - **Build command:** *(leave empty)*
   - **Build output directory:** `static`
4. Click **Save and Deploy**.

Your open website will be live at `https://<project-name>.pages.dev` (or a custom domain you attach in Cloudflare).

### Alternative: Deploy via Wrangler CLI

If Node.js is installed:

```sh
npx wrangler pages deploy static --project-name ptz-controller
```

## 2. Connect a Church's Local Camera

Because a Sony SRG-300SE sits on a private church LAN (`192.168.x.x`) and uses **UDP port 52381** (VISCA-over-IP) plus unauthenticated HTTP CGI for slow preset recalls, Cloudflare Pages cannot talk to `192.168.x.x` directly.

At each church:

1. Run the local bridge (`PTZ Local.app` or `python3 server.py --host 0.0.0.0`) on a Mac/PC/Raspberry Pi on the church LAN.
2. Expose that local HTTP port (`8765`) via **Cloudflare Tunnel (`cloudflared`)** — outbound HTTPS only, **no router port-forwarding needed**, and resilient to changing home/ISP IPs:
   ```sh
   brew install cloudflare/cloudflare/cloudflared
   cloudflared tunnel --url http://localhost:8765
   ```
   *(For a permanent URL per church, create a named tunnel in Cloudflare Zero Trust instead of a quick tunnel.)*
3. On the Cloudflare Pages website, paste the church's tunnel URL into **Connection → Church bridge server URL** and click **Connect**.
   - You can also bookmark or share a pre-filled link:
     `https://<project-name>.pages.dev/?bridge=https://your-church-bridge.example.com`
4. Enter the camera's private LAN IP (e.g., `192.168.1.100`, port `52381`) and turn **Live control ON**.

## 3. Private Per-Church Reference Files

- Generic template (safe to share): `examples/church.example.json`
- Private local configs (gitignored, never pushed or deployed): `*.local.json`, `camera.json`, `preset-names.json`, `preset-layout.json`

## Security Note

With no login wall on the website, anyone who discovers a church's public tunnel URL can reach its `server.py` bridge (which has Live control OFF on restart, but no user password). Use a hard-to-guess named tunnel hostname, Cloudflare Access on the tunnel hostname, or turn off `cloudflared` when services end if you want tighter protection.
