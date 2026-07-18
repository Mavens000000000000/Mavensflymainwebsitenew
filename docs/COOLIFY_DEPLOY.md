# Deploying mavensflytravel.com on Coolify (auto-deploy)

The repo now carries a `Dockerfile` + `nginx.conf`, so Coolify can
build and serve the site itself — no more manual build uploads, and
every git push goes live on the domain automatically.

## One-time setup in Coolify

1. In Coolify, open (or create) the application for
   `mavensflytravel.com`.
2. **Source**: connect the GitHub repository
   `Mavens000000000000/Mavensflymainwebsitenew`, branch
   `claude/travel-agency-landing-page-3nfl8f`
   (switch to `main` after the branch is merged).
3. **Build pack**: choose **Dockerfile** (it is at the repo root).
4. **Port**: 80.
5. Enable **Auto Deploy** (Coolify installs a GitHub webhook) — every
   push rebuilds and redeploys the domain.
6. Deploy once manually to switch over from the old static upload.

## Notes

- The Docker build runs `flutter build web --release
  --no-web-resources-cdn`, identical to CI — CanvasKit is bundled, so
  the site works even where gstatic.com is blocked.
- The nginx config mirrors firebase.json: SPA fallback for deep links
  (`/plan`, `/hotels`, …), no-cache on the app shell so deploys reach
  visitors immediately, long cache on engine assets.
- First build takes ~5–10 minutes (Flutter SDK image + compile);
  later builds reuse the Docker layer cache.
- Firebase Hosting (mavensfly.web.app) keeps deploying in parallel via
  GitHub Actions — both stay in sync with the repo.
