# Deploying MavensFly on Coolify & cutting over to mavensflytravel.com

A precise, click-by-click runbook for taking this Flutter **web** app off Firebase
Hosting and onto a self-hosted **Coolify** deployment behind Coolify's built-in
Traefik proxy, then pointing **mavensflytravel.com** (apex + www) at it.

> **What this deploys:** two Coolify applications from this one repository.
> The **site** is a static Flutter web build (`flutter build web --release --no-web-resources-cdn`)
> served by nginx from an `alpine:3.21` image with Alpine's `nginx` and
> `nginx-mod-http-brotli` packages (root `Dockerfile`); that container serves
> **only** static files and needs **no** runtime secrets or env vars (Firebase's
> publishable client config is compiled into the JS bundle). The **API**
> (`server/Dockerfile`, build context = repo root) is the former Cloud Functions
> backend as a plain Node service — fan-out, vendor pull, notifications,
> `trackRequest` — and needs one secret env var, `FIREBASE_SERVICE_ACCOUNT`; its
> setup is in [`COOLIFY_MIGRATION.md`](COOLIFY_MIGRATION.md) and its sizing in
> Step 10. Firestore and Auth stay on Firebase (Spark plan); Firebase Storage and
> Cloud Functions are not used. Routing is a single-page app: any unknown path
> must fall back to `/index.html`.

---

## Step 0 — Deployment files (already in the repo)

The Coolify **Dockerfile** build pack needs a `Dockerfile` at the repo root. These
files are **already committed** - you do not need to create anything:

- **`Dockerfile`** - multi-stage build: `ghcr.io/cirruslabs/flutter:stable` runs
  `flutter build web --release --no-web-resources-cdn`, a `node:20-alpine` stage
  runs the build guards and the prerender, then an `alpine:3.21` stage with
  Alpine's `nginx` and `nginx-mod-http-brotli` packages serves the static
  `build/web` output on port **80** (with a `/healthz` HEALTHCHECK). Not
  `nginx:alpine`: that image ships no brotli module.
- **`docker/nginx.conf`** - the SPA server block the Dockerfile copies to
  `/etc/nginx/http.d/default.conf` (Alpine's `nginx.conf` includes `http.d/`, not
  `conf.d/` — a file placed in `conf.d/` is never read): `try_files ... /index.html` fallback for deep
  links, per-path `Cache-Control` (canvaskit immutable, `*.js`/`index.html`
  revalidate), correct `.wasm`/`.js`/`.json` MIME, and **no** COOP/COEP headers
  (those would break Firebase Auth popups).
- **`.dockerignore`** - trims the build context (drops `build/`, `.dart_tool/`,
  the android/ios/windows folders, `.git`, etc.).

> **Do NOT** add `Cross-Origin-Opener-Policy: same-origin` or
> `Cross-Origin-Embedder-Policy`. They break Firebase Auth `signInWithPopup`/redirect,
> and cross-origin isolation is not needed here (CanvasKit is bundled, no threads).

Everything below is the live-cutover work.
## Step 1 — Prerequisites

1. **A server running Coolify**, one of:
   - **Self-hosted:** a fresh Ubuntu 22.04/24.04 VPS (2 vCPU / 2 GB RAM minimum;
     4 GB recommended because the Flutter build runs in a container) with a **public
     IPv4** address and ports **80** and **443** open. Install Coolify with the
     official one-liner (run as root):
     ```bash
     curl -fsSL https://cdn.coollabs.io/coolify/install.sh | bash
     ```
     Then open `http://<SERVER_IP>:8000` and create the admin account.
   - **OR Coolify Cloud** (managed) at <https://app.coolify.io> — no server install;
     you attach your own server or one of theirs.
2. **GitHub repo connected as a source.** In Coolify: **Sources** (or **Keys &
   Tokens → GitHub Apps**) → **+ Add** → **GitHub App** → install it on the account/org
   that owns this repo and grant access to the `Mavensflymainwebsitenew` repository.
   (A public-repo URL clone also works, but a GitHub App gives you auto-deploy on push.)
3. Note the server's **public IPv4** — you'll need it for DNS in Step 4.

---

## Step 2 — Create the Application in Coolify

1. **Projects → + New → Project** (name it e.g. `MavensFly`). Open its
   **production** environment.
2. **+ New Resource** (a.k.a. **+ Add New Resource**).
3. Choose **Private Repository (with GitHub App)** and select the GitHub App from
   Step 1, then pick the **`Mavensflymainwebsitenew`** repository.
   (If you connected via public URL instead, choose **Public Repository** and paste
   the clone URL.)
4. **Branch:** `main`.
5. **Build Pack:** select **`Dockerfile`** (not Nixpacks, not Static).
   - Leave **Base Directory** / **Dockerfile Location** at the defaults (`/` and
     `/Dockerfile`) since both live at the repo root.
6. **Ports Exposes:** set to **`80`** (this is the port nginx listens on inside the
   container; it must match `EXPOSE 80`).
7. Click **Save** / **Continue** to create the application (don't deploy yet — set the
   domain first, Step 3).

---

## Step 3 — Set the domain, SSL, and www redirect

Open the application → **Configuration → General**.

1. **Domains** field: enter **both** full URLs, comma-separated, **with the `https://`
   scheme** (the scheme is how Coolify knows to request a certificate):
   ```
   https://mavensflytravel.com,https://www.mavensflytravel.com
   ```
2. **Force HTTPS:** enable the **Force Https** toggle (redirects `http://` → `https://`).
3. **SSL / Let's Encrypt:** Coolify + Traefik auto-issue a Let's Encrypt certificate
   for every domain in the Domains field the first time the app is reachable over
   HTTP on port 80. There's nothing to paste — just make sure DNS (Step 4) resolves to
   this server **before** you deploy, or the HTTP-01 challenge can't complete.
4. **www → apex redirect (choose a canonical host):** this repo's `sitemap.xml`,
   `robots.txt`, and `web/index.html` Open Graph/JSON-LD all use the **apex**
   (`https://mavensflytravel.com/...`), so make the **apex the canonical** host and
   redirect **www → apex**.
   - In current Coolify, keep both domains in the **Domains** field so both get certs,
     then add a redirect. The version-independent way is a custom Traefik label — open
     **Configuration → Advanced → Custom Labels** (or **Labels**) and add:
     ```
     traefik.http.middlewares.mf-www-to-apex.redirectregex.regex=^https://www\.mavensflytravel\.com/(.*)
     traefik.http.middlewares.mf-www-to-apex.redirectregex.replacement=https://mavensflytravel.com/$${1}
     traefik.http.middlewares.mf-www-to-apex.redirectregex.permanent=true
     traefik.http.routers.<router-name>.middlewares=mf-www-to-apex
     ```
     (Coolify shows the auto-generated router name in the Labels list — substitute it
     for `<router-name>`. Note the doubled `$$` so Coolify doesn't treat `${1}` as a
     variable.)
   - If your Coolify build exposes a simpler **Redirect** dropdown near the Domains
     field with a **non-www** / **Redirect to non-www** option, you can use that
     instead of the label. **Decision recorded: apex is canonical; www 301-redirects to apex.**
5. **Save**.

---

## Step 4 — DNS at the registrar

Point the domain at the server. At your DNS provider for `mavensflytravel.com`:

| Type  | Name / Host | Value                     | TTL            |
|-------|-------------|---------------------------|----------------|
| A     | `@`         | `<SERVER_PUBLIC_IPv4>`    | 300 (5 min)    |
| A     | `www`       | `<SERVER_PUBLIC_IPv4>`    | 300 (5 min)    |

- Using an **A record for `www`** (same IP) is simplest. A **CNAME `www → mavensflytravel.com`**
  also works if you prefer.
- **Lower the TTL to ~300s a few hours before cutover** so you can roll back fast
  (Step 9). Raise it back to a normal value (e.g. 3600) once you're happy.
- **Cloudflare caveat:** if the domain is on Cloudflare, set **both** records to
  **DNS only (grey cloud)** for the first certificate issuance — Let's Encrypt's
  HTTP-01 challenge must reach the origin directly through Coolify's Traefik.
  After the cert is issued and the site loads over HTTPS, you may **re-enable the
  proxy (orange cloud)**; if you do, set Cloudflare **SSL/TLS mode to "Full (strict)"**
  so it trusts the Let's Encrypt cert on the origin. (Leaving it grey-cloud
  permanently is also fine and avoids double-proxying.)
- Verify propagation before deploying:
  ```bash
  nslookup mavensflytravel.com
  nslookup www.mavensflytravel.com
  ```
  Both must return `<SERVER_PUBLIC_IPv4>`.

---

## Step 5 — Deploy and watch the build

1. Back on the application in Coolify, click **Deploy**.
2. Open **Deployments → (latest) → Logs** and watch:
   - Stage 1 pulls the Flutter image, runs `flutter pub get`, then
     `flutter build web --release --no-web-resources-cdn` (this is the slow part —
     several minutes on first run).
   - Stage 2 (`node:20-alpine`) runs the build guards and the prerender
     (`docs/ARCHITECTURE.md` → Build guards); any of them failing stops the
     deploy here.
   - Stage 3 copies `build/web` into the `alpine:3.21` nginx image and starts
     nginx.
3. Confirm the container is **Running / Healthy** on the application's **General**
   page (status pill). If it exits, check the logs for a Flutter build error (most
   common on a fresh server: out-of-memory during compile → give the box more RAM or
   add swap).
4. First HTTPS load may take 10-30s while Traefik obtains the Let's Encrypt cert.

---

## Step 6 — Add the new domains to Firebase Auth (critical)

Sign-in uses `signInWithPopup`/redirect, which only works from **authorized domains**.
The new host isn't authorized yet, so admin login will fail on it until you add it.

1. **Firebase Console** → project **`mavensfly`** → **Authentication → Settings →
   Authorized domains**.
2. Click **Add domain** and add **both**:
   - `mavensflytravel.com`
   - `www.mavensflytravel.com`
3. Leave the existing `mavensfly.firebaseapp.com`, `mavensfly.web.app`, and
   `localhost` entries in place.

> **Do not change the app's `authDomain`.** In `lib/data/firebase/firebase_bootstrap.dart`
> it is `mavensfly.firebaseapp.com` — that's the Firebase-hosted OAuth handshake
> domain (serves `/__/auth/handler`), **not** your site's hosting host. It must stay
> `mavensfly.firebaseapp.com`; changing it to the custom domain breaks auth.
>
> **Firestore needs no domain change** — it is reached by project ID
> (`mavensfly`) over Google's APIs, independent of where the frontend is served.

---

## Step 7 — Post-cutover

1. **Google Search Console** (<https://search.google.com/search-console>):
   - **Add property** → **URL prefix** → `https://mavensflytravel.com/` and verify
     (DNS TXT record is easiest and reusable, or the HTML-file method — drop the file
     in `web/` and redeploy).
   - **Sitemaps → Add a new sitemap** → submit `sitemap.xml`
     (full URL: `https://mavensflytravel.com/sitemap.xml`). It's already served by the
     app and lists all deep links.
2. **Verify OG / canonical already target the new domain** (they do in this repo):
   `web/index.html` has `og:url = https://mavensflytravel.com/` and the JSON-LD
   `TravelAgency` block uses `https://mavensflytravel.com/`. Optional improvement:
   add an explicit `<link rel="canonical" href="https://mavensflytravel.com/">` in
   `web/index.html` (there isn't one today).
3. **Old Firebase Hosting URL (`mavensfly.web.app`):** decide one:
   - **Keep as a warm backup** (recommended short-term) — it still serves the last
     `firebase deploy` build, useful for instant rollback (Step 9).
   - **OR 301 it to the new domain** once you're confident, by replacing
     `firebase.json`'s `rewrites` with a redirect to `https://mavensflytravel.com`
     and running `firebase deploy --only hosting`, so the old URL doesn't compete in
     search or confuse users.

---

## Step 8 — Verification checklist

Run through all of these on the live domain:

- [ ] **SSL padlock** shows on `https://mavensflytravel.com` and
      `https://www.mavensflytravel.com` (no cert warning).
- [ ] **www → apex redirect:** `https://www.mavensflytravel.com/` 301s to
      `https://mavensflytravel.com/`.
- [ ] **HTTP → HTTPS:** `http://mavensflytravel.com` redirects to HTTPS.
- [ ] **SPA deep-link refresh:** open `https://mavensflytravel.com/umrah-packages`
      directly (or hard-refresh it) — it must load via the `index.html` fallback,
      **not** a 404. Repeat for `/admin` and `/visas`.
- [ ] **Auth popup works:** open `/admin`, sign in — the Firebase popup completes and
      returns you signed-in (this is what Step 6 unblocks).
- [ ] **Images & fonts load** (no broken assets, correct typography).
- [ ] **CanvasKit cached:** DevTools → Network → reload → files under `/canvaskit/`
      show `Cache-Control: public, max-age=31536000, immutable`; `main.dart.js` and
      `index.html` show `no-cache, must-revalidate`.
- [ ] **MIME types:** `canvaskit.wasm` served as `application/wasm`, `*.js` as
      `text/javascript`, `manifest.json` as `application/json`.
- [ ] **Firestore live data** renders (not the built-in sample data) and the admin
      console reads/writes.

---

## Step 9 — Rollback

The site's previous home, Firebase Hosting, is unchanged during this cutover, so
rollback is pure DNS:

1. At the registrar, **repoint DNS back to Firebase Hosting**:
   - Remove the A records added in Step 4 and restore the records Firebase Hosting
     gave you (either the Firebase **A records** for a custom domain, or simply rely
     on `mavensfly.web.app` if the apex was never on Firebase custom-domain).
   - Because you lowered TTL to 300s in Step 4, this takes effect within minutes.
2. If you had **301'd** `mavensfly.web.app` to the new domain in Step 7, revert that
   `firebase.json` change and `firebase deploy --only hosting` so the old URL serves
   the app again.
3. Leave the Coolify application running (stopped or idle) while you diagnose — no
   need to delete it; a later `Deploy` brings it back.

> Superseded: the move is done and nobody runs `deploy.sh`, see `AGENTS.md`. The
> paragraph below describes July 2026.
>
> Keep the old Firebase Hosting deploy path healthy until you've watched the Coolify
> deployment run cleanly for a few days. The repo's `deploy.sh` still performs a
> Firebase Hosting build+deploy and is your fallback publish route.

---

## Step 10 — Sizing the API container

The API (`server/Dockerfile`, the `pdvrco8o7ll4fkxht16cws57` app) has been
measured rather than guessed at. `tool/build/measure_server.mjs` boots the
real service against the Firestore emulator and samples memory, boot time
and request latency:

```sh
npx firebase-tools emulators:exec --only firestore \
  --project mavensfly-measure "node tool/build/measure_server.mjs"

# MEASURE_REQUESTS=2000 turns it into a soak.
```

Measured on node 22, two batches of 1000 `/trackRequest` calls:

| | |
|---|---|
| boot → first `/healthz` | ~0.6 s |
| `/healthz` response | 2–7 ms |
| RSS at first healthz | 93 MB |
| RSS plateau after 2000 requests | ~125 MB |
| heap after a forced full GC | 22.0 → 23.4 → 22.8 MB |
| `/trackRequest` p50 / p90 / p99 | 5 / 8 / 13 ms |

**There is no leak.** RSS grew ~25 MB during the first thousand requests
and ~1 MB during the second, while reachable memory after a forced
collection stayed flat — a working set reaching its size. The script
reports that verdict itself; it reads the post-GC heap over the inspector
protocol, because RSS alone cannot distinguish the two (V8 grows its heap
eagerly and returns very little of it to the OS).

**Recommended Coolify settings for the API app:**

- **Memory limit: 384–512 MB.** RSS plateaus near 125 MB; the rest is
  headroom for a concurrent PDF render and GC.
- The Dockerfile already sets `NODE_OPTIONS=--max-old-space-size=256`.
  This matters more than the limit itself: **V8 sizes its heap from total
  host memory, not from the container's cgroup limit**, so on a 16 GB box
  an uncapped Node believes it may grow to gigabytes, does not collect
  urgently near the container ceiling, and gets OOM-killed instead. The
  symptom is a process that vanishes with no error, no stack and no log
  line, then restarts clean — it reads as a crash and is not one.
- If you ever set a limit below 384 MB, lower `--max-old-space-size` with
  it. They are one setting living in two places, and only one of them is
  in this repository.
- **CPU: 1 core is enough.** The service is I/O-bound (Firestore, Apps
  Script, Twilio); p99 latency is 13 ms under sustained load.

Re-run the script after any dependency bump that touches the Admin SDK or
adds a native module, and before changing the HEALTHCHECK `start-period`.

## Step 11 — One API container at a time

Every guard inside the API — the in-flight sets that stop a notification
being delivered twice, the gateway-job lock that stops a double-click
starting two migrations, the "last pull" clock — lives in the memory of
ONE process. Coolify's default **rolling update** starts the new
container, health-checks it for at least one 30-second interval, and
only then stops the old one. For those 30–60 seconds **two API
containers are live**, both listening to Firestore and both running the
crons; the new one's first minute tick pulls every vendor sheet while
the old one may be mid-pull, and a request that lands in that window can
be fanned out by both.

In the application's settings turn on **Consistent Container Names**
(General → Advanced). Coolify then stops the old container before it
starts the new one. The cost is roughly one second of downtime per
deploy — the public site is static and unaffected; a tracker or admin
request in that second retries. That is the right trade for a system
whose guards are per-process.
