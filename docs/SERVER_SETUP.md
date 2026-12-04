# Server setup — office LAN test

Instructions for **Claude Code running on the server**. Goal: install Homi on this Linux machine as
the hotel's **local server** (GO_LIVE §11: the only writer), reachable from the other PCs on the
office switch, then prove it runs with the internet unplugged.

This is a **test install with demo data**, not production: plain HTTP on the LAN, demo seeders on.
The cloud copy (GO_LIVE §11.1 cloud side) is **out of scope** until hosting (OD1) is chosen.

Rules for you (Claude on the server):
- Do the steps in order; after each step, verify before moving on. Report real command output.
- Use `sudo` for system changes; ask Gab for the sudo password if it's needed, never guess.
- Don't change application code. If something in the app looks broken, stop and report it.
- Don't open MySQL to the network. Don't expose anything except SSH and HTTP on the LAN.
- Generate passwords with `openssl rand -base64 24`; put them only in `.env` and tell Gab where they are.
- Keep a log of what you did in `~/homi-setup-log.md` (commands, versions, IP, anything odd).

---

## 0. Check the machine
```bash
cat /etc/os-release; uname -m; nproc; free -h; df -h /
ip -4 addr show | grep inet        # find the LAN IP (e.g. 192.168.x.x)
timedatectl                        # NTP should be active
```
- Written for **Ubuntu 24.04 / Debian 12**. On Ubuntu 22.04 add `ppa:ondrej/php` for PHP 8.3.
  On another distro, map the packages and tell Gab before installing.
- Ask Gab to give this server a **fixed LAN IP** (DHCP reservation on the router, or a static IP
  in netplan). Every PC, phone and kiosk will point at it.
- `sudo timedatectl set-ntp true` if NTP is off. Homi takes its time from the server.

## 1. Packages
```bash
sudo apt update && sudo apt upgrade -y
sudo apt install -y git unzip curl nginx mysql-server \
  php8.3-fpm php8.3-cli php8.3-mysql php8.3-mbstring php8.3-bcmath php8.3-intl \
  php8.3-gd php8.3-zip php8.3-xml php8.3-curl
# Composer
curl -sS https://getcomposer.org/installer | php && sudo mv composer.phar /usr/local/bin/composer
# Node 20+ (only for building assets)
curl -fsSL https://deb.nodesource.com/setup_22.x | sudo -E bash - && sudo apt install -y nodejs
php -v; mysql --version; composer --version; node -v; nginx -v
```
Expect PHP 8.3.x, MySQL 8.0.x, Node ≥ 20.

## 2. MySQL
```bash
sudo mysql <<'SQL'
CREATE DATABASE hotelv4 CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE DATABASE hotelv4_test CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER 'homi'@'localhost' IDENTIFIED BY '<generated password>';
GRANT ALL PRIVILEGES ON hotelv4.* TO 'homi'@'localhost';
GRANT ALL PRIVILEGES ON hotelv4_test.* TO 'homi'@'localhost';
FLUSH PRIVILEGES;
SQL
```
- Confirm MySQL listens on 127.0.0.1 only: `sudo ss -ltnp | grep 3306`.
- For the later cloud replica (GO_LIVE §11.1) MySQL will need GTID + binlog settings. **Not now.**

## 3. The app
Install at `/var/www/homi`, owned by the login user, group `www-data`.
```bash
sudo mkdir -p /var/www/homi && sudo chown $USER:www-data /var/www/homi
git clone https://github.com/GabJeungSook/HotelV4.git /var/www/homi
cd /var/www/homi
composer install --optimize-autoloader   # with dev deps: the demo seeders need them
npm ci && npm run build                  # must end with the bundle-budget line ✓
cp .env.example .env && php artisan key:generate
```
Edit `.env`:
```
APP_ENV=production
APP_DEBUG=false
APP_URL=http://<LAN IP>
DB_DATABASE=hotelv4
DB_USERNAME=homi
DB_PASSWORD=<generated password>
SESSION_DRIVER=database
SESSION_SECURE_COOKIE=false     # plain HTTP on the LAN for this test
QUEUE_CONNECTION=database
CACHE_STORE=database
LOG_LEVEL=warning
```
Make sure there is **no `public/hot` file** (it makes every page wait ~2 s for a Vite dev server).
```bash
rm -f public/hot
php artisan migrate --seed --force       # demo hotel "Hotel Dalisay GenSan"
php artisan storage:link
php artisan config:cache && php artisan route:cache && php artisan view:cache && php artisan event:cache
sudo chgrp -R www-data storage bootstrap/cache && sudo chmod -R ug+rwX storage bootstrap/cache
```
Optional, for months of realistic history on the dashboards and reports (wipes the DB first):
`php artisan homi:generate-history` — ask Gab before running it.

## 4. nginx + PHP-FPM
`/etc/nginx/sites-available/homi`:
```nginx
server {
    listen 80 default_server;
    server_name _;
    root /var/www/homi/public;
    index index.php;
    client_max_body_size 20M;

    location / { try_files $uri $uri/ /index.php?$query_string; }
    location ~ \.php$ {
        include snippets/fastcgi-php.conf;
        fastcgi_pass unix:/run/php/php8.3-fpm.sock;
    }
    location ~ /\.(?!well-known) { deny all; }
    location /build/ { expires 1y; access_log off; }
}
```
```bash
sudo ln -sf /etc/nginx/sites-available/homi /etc/nginx/sites-enabled/homi
sudo rm -f /etc/nginx/sites-enabled/default
sudo nginx -t && sudo systemctl reload nginx
curl -sI http://localhost | head -1           # expect 200
```

## 5. Scheduler and queue (REQUIRED, GO_LIVE §4)
Queue worker as a systemd service, `/etc/systemd/system/homi-queue.service`:
```ini
[Unit]
Description=Homi queue worker
After=network.target mysql.service

[Service]
User=www-data
Group=www-data
WorkingDirectory=/var/www/homi
ExecStart=/usr/bin/php artisan queue:work --sleep=1 --tries=3 --max-time=3600
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
```
Scheduler, every minute as `www-data`:
```bash
echo '* * * * * cd /var/www/homi && php artisan schedule:run >> /dev/null 2>&1' | sudo crontab -u www-data -
sudo systemctl daemon-reload && sudo systemctl enable --now homi-queue
systemctl status homi-queue --no-pager
sudo -u www-data php /var/www/homi/artisan schedule:list
```
Both must survive a reboot. **Reboot the server once** and confirm nginx, php8.3-fpm, mysql,
homi-queue and the cron all come back without anyone signing in.

## 6. Firewall
```bash
sudo ufw allow OpenSSH && sudo ufw allow 80/tcp && sudo ufw --force enable && sudo ufw status
```

## 7. Verify on the server
```bash
cd /var/www/homi
php artisan homi:rebuild-summaries && php artisan homi:check-summaries
php artisan homi:check-invariants
grep -rhoE 'https?://[a-zA-Z0-9.-]+' public/build | sort -u   # external hosts the pages load
```
The last line should show nothing the pages **need** at runtime (links like Facebook are fine;
fonts, icons and scripts must all be local). Report anything else.

Optional but worth it (about 30 min): run the test suite against `hotelv4_test` to prove this
machine's PHP/MySQL. phpunit.xml switches the database to `hotelv4_test` (the `homi` user already
has rights on it). **Clear the config cache first** — with a cached config the tests ignore
phpunit.xml and would wipe the live `hotelv4` database:
```bash
php artisan config:clear && php artisan test; php artisan config:cache
```
Expect everything green. Don't leave `public/hot`.

## 8. Hand over to Gab
Tell Gab:
- The URL: `http://<LAN IP>`. Demo logins (password `password`, PIN `1234`): owner
  `ramon.alvarez`; the other demo staff are in `database/seeders/UserSeeder.php`. List them.
- Where the DB password is (`/var/www/homi/.env`) and the setup log (`~/homi-setup-log.md`).

## 9. The offline test (GO_LIVE §11.4), with Gab
1. From two other PCs and a phone on the office Wi-Fi, open `http://<LAN IP>` and sign in.
2. **Unplug the server's and the switch's internet uplink** (leave the switch itself on).
3. As front desk: open a shift → check in 3 guests (one hourly, one overnight, one with a deposit)
   → sell a drink on POS → extend one stay → check one out → close the shift (blind count)
   → hand over. Housekeeper on the phone: start and finish a clean. Kiosk: make a hold.
4. While offline, watch the board update on the second PC (polling), and that the dashboard
   refreshes (scheduler running).
5. Plug the internet back; nothing should change.
6. On the server: `php artisan homi:check-invariants` and open the Z-report of the closed shift.
7. Write the results (what worked, anything that waited for the internet) into
   `~/homi-setup-log.md` and tell Gab.

## Updating the app later
```bash
cd /var/www/homi && git pull
composer install --optimize-autoloader && npm ci && npm run build && rm -f public/hot
php artisan migrate --force
php artisan config:cache && php artisan route:cache && php artisan view:cache && php artisan event:cache
php artisan queue:restart
```
Back up first (`mysqldump --single-transaction hotelv4 > ~/hotelv4-$(date +%F).sql`).
