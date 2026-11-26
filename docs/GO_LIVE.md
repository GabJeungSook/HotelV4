# Go-live checklist

How to take Homi from a green build to a live front desk, safely. Work top to bottom; don't
open to real guests until every box in **§7 Final verification** is ticked.

The core (money ledger, shifts, reports, one-open-stay) is tested and verified. The real go-live
risks are **deployment** (the scheduler + queue must run, backups must exist) and **connectivity**
(Homi is online-only). This list is about getting those right.

---

## 0. Decisions to make first
- [ ] **Where the server runs.** Homi is online-only: if the desk can't reach the server, it stops
      (red bar, saving disabled, nothing queued). Pick one:
  - **On-prem / LAN box at the hotel (recommended for flaky internet):** the desk talks to a local
    Laravel + MySQL over the LAN; the internet is only needed for owner remote access + cloud backup.
    Survives WAN outages with no sync complexity.
  - **Cloud VPS:** simpler to manage, but a dropped internet connection halts the desk.
- [ ] One installation = one owner. Confirm the branch list and each branch's `code_prefix`.
- [ ] Domain / local hostname + who manages DNS and TLS certs.

## 1. Server provisioning
- [ ] PHP **8.3** (extensions: pdo_mysql, mbstring, bcmath, intl, gd, zip, openssl, fileinfo).
- [ ] **MySQL 8.0** (not SQLite). A dedicated DB + user; not reachable from the public internet.
- [ ] Web server (Nginx/Apache) → `public/`, with **HTTPS** (TLS cert; on-prem can use an internal CA).
- [ ] Node 20+ **on the build machine** only (to run `npm ci && npm run build`); not needed at runtime.
- [ ] A process supervisor (systemd / supervisor) for the queue worker, and cron for the scheduler.

## 2. Application setup (on the server)
```bash
composer install --no-dev --optimize-autoloader
cp .env.example .env            # then edit per §3
php artisan key:generate
php artisan migrate --force      # NOT migrate:fresh --seed (that is demo data)
php artisan homi:create-owner    # create the first owner account
php artisan config:cache && php artisan route:cache && php artisan event:cache
npm ci && npm run build          # build on a machine with Node; deploy public/build
php artisan storage:link         # if any public files are used
```
- [ ] `storage/` and `bootstrap/cache/` writable by the web user.
- [ ] Do **not** run the demo seeders (`DatabaseSeeder`, `DemoShiftSeeder`, `SecondBranchSeeder`,
      `homi:generate-history`, `homi:qa-sim`) on production — they create fake data / wipe the DB.

## 3. Environment (.env) essentials
- [ ] `APP_ENV=production`, `APP_DEBUG=false`, `APP_URL=https://…`
- [ ] `APP_KEY` set (from key:generate).
- [ ] DB_* point at the production MySQL.
- [ ] `QUEUE_CONNECTION=database`, `CACHE_STORE=database`, `SESSION_DRIVER=database`
      (the matching tables are created by migrations).
- [ ] `SESSION_SECURE_COOKIE=true` (HTTPS), `SESSION_ENCRYPT=true`.
- [ ] Timezone config correct (`config/hotel.php` display timezone = Asia/Manila; store UTC).
- [ ] `config/hotel.php` → `name`, brand, polling intervals reviewed.
- [ ] Mail settings only if notifications/email are used.

## 4. Background processes — REQUIRED
Without these, data is not corrupted but dashboards go stale and holds never expire.
- [ ] **Scheduler cron** (one line) runs Laravel's scheduler, which drives all six jobs:
  ```cron
  * * * * * cd /path/to/HotelV4 && php artisan schedule:run >> /dev/null 2>&1
  ```
  It runs: `homi:rebuild-summaries` (every min), `homi:check-summaries` (10 min),
  `homi:expire-kiosk-holds` (every min), `homi:release-no-shows` (5 min),
  `homi:reconcile-business-day` (daily 09:00), `homi:check-invariants` (daily 09:05).
- [ ] **Queue worker** running under supervisor and auto-restarting:
  ```bash
  php artisan queue:work --sleep=1 --tries=3 --max-time=3600
  ```
- [ ] After each deploy: `php artisan queue:restart` so workers pick up new code.

## 5. Branch & data setup (through the app, not seeders)
- [ ] Owner signs in → creates each **branch** (copy settings from the first if multi-branch).
- [ ] Per branch, the **admin** sets up: rooms + floors + room types, **rates** (every offered stay
      option has a rate — a missing rate blocks check-in), extension rates, discounts (incl. PWD/Senior
      eligibility), products + opening stock, expense categories, reasons, shift definitions.
- [ ] Branch **settings**: deposit on/off + amount, hourly blocks, VAT (mode, rate/amount, **TIN +
      registered name** if VAT-registered), payment methods, kiosk / kiosk-checkout / reservations /
      event-halls toggles, cash-count mode.
- [ ] Create **staff accounts** (front desk, supervisor, housekeeper, kiosk device); each sets a
      4-digit **PIN** at first sign-in.

## 6. Hardware & devices
- [ ] Thermal printer tested end to end: print a **check-in slip, a receipt, and a Z-report** on the
      real 80 mm printer; check alignment and that reprints are marked.
- [ ] Front-desk computers on a supported browser; kiosk device (if used) locked to `/kiosk`.
- [ ] Housekeeper phones can reach the server and sign in.

## 7. Final verification (do on staging first; then confirm on prod)
- [ ] Full gate green on the build:
  ```bash
  ./vendor/bin/pint --test && ./vendor/bin/phpstan analyse --memory-limit=512M \
    && php artisan test && npm run test && npm run build
  ```
- [ ] Smoke test one real cycle on prod: open a shift → walk-in check-in (cash + deposit) →
      add a POS charge → check out (settle + return deposit) → **close the shift** → open the
      **Z-report** and confirm the numbers.
- [ ] Run the integrity checks on prod and confirm they pass:
  ```bash
  php artisan homi:check-invariants
  php artisan homi:rebuild-summaries && php artisan homi:check-summaries
  ```
- [ ] Confirm the **cron is firing** (dashboards refresh; a kiosk hold expires on time) and the
      **queue worker is up**.
- [ ] Confirm the **connection bar** appears when the server is unreachable (pull the cable) and
      clears on reconnect — and that staff know not to take payments while it shows.

## 8. Backups & recovery
- [ ] Automated **daily MySQL dump** (`mysqldump`), kept **off the box** (and off-site for on-prem).
- [ ] **Test a restore** into a scratch DB before go-live — a backup you haven't restored is a guess.
- [ ] Keep the last app build + `.env` (without secrets in git) so you can redeploy fast.
- [ ] The ledger is append-only, so point-in-time restores are coherent; still, take backups before
      every deploy/migration.

## 9. Security
- [ ] `APP_DEBUG=false`; no stack traces to users.
- [ ] HTTPS everywhere; secure, encrypted session cookies.
- [ ] Strong owner/admin passwords; staff use PINs for switch-user/approvals; PIN-lockout works.
- [ ] MySQL not exposed publicly; OS + PHP patched; firewall on.
- [ ] Review who has owner/admin/supervisor roles before opening.

## 10. Pilot (before relying on it fully)
- [ ] Run a **supervised pilot**: one branch, a few real days, a supervisor watching.
- [ ] Each day: close the shift with a **blind count**, then confirm the next morning's
      `homi:reconcile-business-day` is clean and the Z-report ties out.
- [ ] Watch the **Attention list** and the daily invariant/reconcile results.
- [ ] Only widen to all branches / unsupervised once a few days reconcile cleanly.

## Known constraint
Homi is **online-only** by design (no offline queue / service worker). Decide §0 connectivity
accordingly. If the hotel's internet is unreliable, run the server on the local network so the desk
keeps working when the WAN is down.
