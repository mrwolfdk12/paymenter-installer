# Paymenter Universal Installer - 100% Official Docs Compliant

Dette installation-script er **100% afstemt og overholder alle instruktioner** fra den officielle [Paymenter Dokumentation](https://paymenter.org/docs/installation/install) og [Webserver Setup](https://paymenter.org/docs/installation/webserver).

---

## 📋 Understøttede Operativsystemer (Officiel Matrix)

| Operativsystem | Versioner | Status |
| :--- | :--- | :---: |
| **Ubuntu** | **24.04 LTS**, **22.04 LTS** (samt 24+) | ✅ |
| **Debian** | **13 (Trixie)**, **12 (Bookworm)**, **11 (Bullseye)** | ✅ |
| **CentOS / AlmaLinux / Rocky Linux** | **9**, **8** | ✅ |

---

## ⚙️ 100% Overensstemmelse med den Officielle Dokumentation

Scriptet udfører præcist de samme trin som beskrevet i Paymenters dokumentation:

1. **Pakker & MariaDB 10.11 Repo**: 
   - Opsætter MariaDB 10.11 repository og installerer PHP 8.3/8.2 med alle påkrævede moduler (`common`, `cli`, `gd`, `mysql`, `mbstring`, `bcmath`, `xml`, `fpm`, `curl`, `zip`, `intl`, `redis`).
2. **Database Rettigheder**: 
   - Opretter database og tildeler `GRANT ALL PRIVILEGES ON paymenter.* TO 'paymenter'@'127.0.0.1' WITH GRANT OPTION;` og `'paymenter'@'localhost'`.
3. **Mappe- & Filer-opsætning**:
   - Downloader seneste Paymenter release til `/var/www/paymenter`, udpakker og sætter `chmod -R 755 storage/ bootstrap/cache/`.
4. **Environment & Migrations**:
   - Kører `php artisan key:generate --force`, `php artisan storage:link`, `php artisan migrate --force --seed`, `php artisan db:seed --class=CustomPropertySeeder`, `php artisan app:init` samt `php artisan app:user:create`.
5. **Officiel Nginx Vhost**:
   - Opretter Nginx-konfiguration med de officielle sikkerheds-headers (`X-Frame-Options`, `X-Content-Type-Options`, `fastcgi_hide_header X-Powered-By`) og korrekte fastcgi pass regler.
6. **Officiel Systemd Service & Cron**:
   - Genererer `/etc/systemd/system/paymenter.service` med de officielle parametre (`StartLimitInterval=180`, `StartLimitBurst=30`, `RestartSec=5s`) og aktiverer `redis-server` samt `paymenter.service`.
   - Tilføjer cronjob `* * * * * php /var/www/paymenter/artisan schedule:run >> /dev/null 2>&1` for web-brugeren (`www-data` / `nginx`).

---

## 🛠️ Kør installationen på din server

Som **root** (eller via `sudo`):

```bash
# 1. Download scriptet
curl -Lo paymenter-install.sh https://raw.githubusercontent.com/DIT_BRUGERNAVN/Paymenter-CLI/main/paymenter-install.sh

# 2. Gør scriptet eksekverbart
chmod +x paymenter-install.sh

# 3. Kør scriptet
./paymenter-install.sh
```

---

## 🔐 SSL (HTTPS) Certifikat

Efter installationen anbefales det at køre Certbot:

```bash
# På Debian / Ubuntu:
apt-get install certbot python3-certbot-nginx -y

# På CentOS / AlmaLinux / Rocky Linux:
dnf install certbot python3-certbot-nginx -y

# Opret SSL certifikat:
certbot --nginx -d ditdomaene.dk
```
