# Secrets and local config

Never commit real keys, JSON configs, generated Firebase options, or GitHub App `*.pem` files.

## Local `.secrets` (gitignored KEY=value)

Repo-root `.secrets` is gitignored and synced with other local config (`make config-export` / `make config-import`). Never print values. Known keys:

| Key | Purpose |
|-----|---------|
| `PLAY_REVIEW_EMAIL` | Play review Google password. Email stays in [PLAY_REVIEW_ACCESS.md](../../docs/PLAY_REVIEW_ACCESS.md) (`sprout.play.review@gmail.com`). Not a GitHub Actions secret. |

## Gitignored (must exist locally to run)

- `sprout_app/assets/config/development.json`
- `sprout_app/assets/config/production.json`
- `sprout_app/android/app/src/development/google-services.json`
- `sprout_app/android/app/src/production/google-services.json`

Do not add `firebase_options*.dart`. Copy Firebase fields into the flavor JSON `firebase` object instead.

## Copy to another machine

Gitignored files are not in the clone. Copy them to `<OneDrive>/Projects/sprout-local-config` and restore on the other PC. Never print file contents. Do not copy `android/local.properties` (SDK path is machine-specific).

- Windows: `make config-import` (needs Git for Windows) or `scripts/sync-local-config.ps1 import -OneDrive "$env:OneDrive"`. `set-onedrive` writes gitignored `.sprout-onedrive`. Use `powershell -ExecutionPolicy Bypass -File ...` if scripts are blocked.
- macOS: `scripts/sync-local-config.sh` or `make config-import`. Optional `ONEDRIVE=` / `DEST=`.

## Flavor JSON (shape)

See `README.md`. Empty `supabaseUrl`/`supabaseAnonKey` → local-only. Empty `revenueCatAndroidApiKey` → skip Purchases. Empty `googleWebClientId` → hide Google sign-in. Empty `firebase.webAppId` (web) → skip Firebase Remote Config / Analytics on web without crashing.

`--dart-define=SUPABASE_URL`, `SUPABASE_ANON_KEY`, and `REVENUECAT_ANDROID_API_KEY` override JSON when non-empty (CI).

## Human-only

Dashboard logins, 2FA, App Store / Play Console, pasting keys into JSON or GitHub secrets. State that single action; do not dump secret values into chat, commits, or rules.

**GitHub Actions secrets (full inventory + update/restore):** [`docs/GITHUB_SECRETS.md`](../../docs/GITHUB_SECRETS.md).

CI encoding snippets also appear in `supabase/README.md` and the Firebase/Play docs. Version bot create steps: `docs/BUILD_NUMBER.md`.
