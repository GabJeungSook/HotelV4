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

## 11. Local server + cloud copy (one writer at a time)

Decided by Gab on 2026-12-04. The hotel runs a **local server** (Linux, on the LAN) that is the
**only writer**. A **cloud server** keeps a live, read-only copy and takes over only when someone
deliberately switches it. Automatic two-way failover (both servers writing) is **not** supported:
two writers would break one-open-stay-per-room, one-open-shift and the Z/document numbering, and
an append-only ledger cannot be merged afterwards.

```
 desk PCs, phones, kiosk ──LAN──▶ LOCAL server (app + MySQL source, scheduler, queue)
                                        │  WireGuard tunnel (only when internet is up)
                                        ▼
 owner from anywhere ──HTTPS──▶ CLOUD server: nginx proxies to LOCAL over the tunnel
                                 MySQL replica (super_read_only), app installed but idle
```

| Situation | What happens | Who does what |
|---|---|---|
| Normal | Local writes; cloud replica follows within seconds; owner uses the cloud URL (proxied to local) | Nothing |
| Internet down | Desk keeps working on the LAN; owner's remote access is down; replica catches up on reconnect | Nothing. **Do NOT promote the cloud** — the local server is still writing |
| Local server dead | Cloud is promoted and becomes the writer; staff use the cloud URL | Failover runbook below |
| Local server repaired | Local becomes the replica of cloud, then roles swap back at a quiet hour | Failback runbook below |

### 11.1 Setup
- [ ] **Local server** set up as §1–§4 (LAN address, e.g. `http://homi.lan` or `http://<ip>`).
      Scheduler + queue run **here only**.
- [ ] **Cloud server** (OD1): same PHP/MySQL versions, the same app release, and the **same
      `APP_KEY`** as local (sessions and encrypted values must read on both). Scheduler cron and
      queue worker **installed but disabled**.
- [ ] **WireGuard** tunnel between them (free). MySQL 3306 is reachable **only over the tunnel**,
      never on a public interface.
- [ ] **MySQL replication**, GTID-based, async: local = source (`server_id=1`, `gtid_mode=ON`,
      `enforce_gtid_consistency=ON`, binlog on, `binlog_expire_logs_seconds` ≥ 7 days so a long
      internet outage can still catch up); cloud = replica (`server_id=2`, `read_only=ON`,
      `super_read_only=ON`). Seed the replica with the MySQL CLONE plugin or
      `mysqldump --single-transaction --source-data`.
      Async is chosen on purpose: semi-sync would stall the desk whenever the internet drops.
- [ ] **Cloud nginx** in normal mode = reverse proxy to the local server over the tunnel. The cloud
      app itself serves nothing while it is a replica (its database writes sessions/cache, which
      `super_read_only` refuses).
- [ ] **Files outside MySQL** (`storage/app`, uploaded logos/photos): `rsync` local → cloud every
      few minutes over the tunnel.
- [ ] **Clocks**: chrony/NTP on both. Homi takes time from the server (`Clock`), so the local
      clock must stay right during an internet outage (chrony keeps the drift small).
- [ ] **Monitoring**: a cron on cloud alerts (e.g. email/Telegram) if the replica stops or lags
      more than a few minutes while the internet is up.
- [ ] Backups (§8) still apply. **A replica is not a backup** — a bad change replicates too.

### 11.2 Failover — the local server is dead
Only when the local server **itself** is down (won't boot, disk failed), never because the
internet is down. If in doubt, don't — the desk can run on paper for an hour; two writers cannot
be undone.
1. Make sure local **cannot come back by itself**: power it off and/or unplug its network cable.
2. On cloud MySQL: `STOP REPLICA; RESET REPLICA ALL; SET GLOBAL super_read_only=OFF; SET GLOBAL read_only=OFF;`
3. On cloud: enable the scheduler cron and the queue worker; switch nginx from "proxy to local" to
   serving the cloud app.
4. Staff use the cloud URL. The open shift carries on (it is in the database).
5. Async replication can lose the last few seconds before the crash: compare the last check-ins,
   payments and sales on screen with the paper slips/receipts, and re-enter anything missing.
6. Write down the time of failover (for the reconciliation the next morning).

### 11.3 Failback — the local server is repaired
1. **Before it joins the network**, make sure its Homi app, cron and queue are stopped.
2. Wipe its database and clone it **from cloud**; make local a replica of cloud
   (`super_read_only=ON`). Wait until it has caught up.
3. At a quiet hour: front desk stops for 2–3 minutes. Cloud: `SET GLOBAL super_read_only=ON`,
   disable scheduler + queue. Check local has applied everything (same `gtid_executed`).
4. Local: `STOP REPLICA; RESET REPLICA ALL;` read_only off; start the app, scheduler and queue.
   Cloud: point replication at local again; nginx back to "proxy to local".
5. Run `php artisan homi:check-invariants` on local and confirm the Z-report of the shift that
   spanned the switch.

### 11.4 Test plan (office LAN, before any hotel)
- [ ] Local server on the office LAN; open it from the other PCs and a phone on Wi-Fi.
- [ ] Unplug the internet: run a full shift (open, 3 check-ins, POS sale, check-out, close,
      hand over) — all must work.
- [ ] With a cloud server (after OD1): check replication lag; unplug the internet for an hour,
      replug, confirm catch-up; rehearse §11.2 and §11.3 end to end and reconcile the shift.

## Known constraint
Homi is **online-only** by design (no offline queue / service worker). Decide §0 connectivity
accordingly. If the hotel's internet is unreliable, run the server on the local network so the desk
keeps working when the WAN is down.
