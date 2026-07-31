#!/bin/bash

# ==============================================================================
# Paymenter Installer Script - 100% Aligned with Official Documentation
# GitHub: https://github.com/mrwolfdk12/paymenter-installer
# Reference: https://paymenter.org/docs/installation/install
# Supports: Debian 11, 12, 13 (Trixie), Ubuntu 22.04, 24.04+ & CentOS / RHEL 8, 9
# ==============================================================================

set -e

# Prevent debconf / apt from prompting interactively
export DEBIAN_FRONTEND=noninteractive
export NEEDRESTART_MODE=a

# Debug Mode flag (run with DEBUG=1 ./paymenter-install.sh for live output)
DEBUG="${DEBUG:-0}"

# Color Palette
GREEN='\033[0;32m'
RED='\033[0;31m'
WHITE='\033[1;37m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

# Icons
checkmark="${WHITE}[${GREEN}✓${WHITE}]${NC}"
cross="${WHITE}[${RED}✗${WHITE}]${NC}"
ask="${WHITE}[${YELLOW}?${WHITE}]${NC}"
info="${WHITE}[${CYAN}i${WHITE}]${NC}"

# Root Check
if [[ $EUID -ne 0 ]]; then
   echo -e "${cross} Denne script skal køres som root (sudo)."
   exit 1
fi

# ------------------------------------------------------------------------------
# Helper: Run command with live output in DEBUG mode or error capture
# ------------------------------------------------------------------------------
run_cmd() {
    local desc="$1"
    shift
    if [[ "$DEBUG" == "1" ]]; then
        echo -e "${info} [DEBUG] Kører: $*"
        "$@"
    else
        local output
        output=$("$@" 2>&1) || {
            local status=$?
            echo -e "${cross} FEJL under step: ${RED}${desc}${NC}"
            echo -e "${RED}==================== FEJL-LOG ====================${NC}"
            echo "$output"
            echo -e "${RED}==================================================${NC}"
            exit $status
        }
    fi
}

# ------------------------------------------------------------------------------
# 1. Distribution Check (Official Paymenter OS Matrix)
# ------------------------------------------------------------------------------
check_distribution() {
    echo -e "${info} Tjekker Linux-distribution..."
    
    if [[ -f /etc/os-release ]]; then
        source /etc/os-release
        OS_ID="$ID"
        OS_VERSION_ID="${VERSION_ID:-}"
        OS_CODENAME="${VERSION_CODENAME:-}"
        OS_NAME="$PRETTY_NAME"
    else
        echo -e "${cross} Kan ikke finde /etc/os-release."
        exit 1
    fi

    SUPPORTED=0

    # Debian checks (11, 12, 13 Trixie)
    if [[ "$OS_ID" == "debian" ]]; then
        case "$OS_VERSION_ID" in
            10|11|12|13) SUPPORTED=1 ;;
        esac
        if [[ "$OS_CODENAME" == "trixie" || "$OS_CODENAME" == "bookworm" || "$OS_CODENAME" == "bullseye" || "$OS_CODENAME" == "buster" ]]; then
            SUPPORTED=1
        fi
    # Ubuntu checks (22.04, 24.04 LTS og nyere Ubuntu 24+)
    elif [[ "$OS_ID" == "ubuntu" ]]; then
        MAJOR_VER=$(echo "$OS_VERSION_ID" | cut -d. -f1)
        if [[ -n "$MAJOR_VER" && "$MAJOR_VER" -ge 20 ]]; then
            SUPPORTED=1
        fi
    # CentOS / RHEL / AlmaLinux / Rocky Linux checks (8, 9)
    elif [[ "$OS_ID" == "centos" || "$OS_ID" == "almalinux" || "$OS_ID" == "rocky" || "$OS_ID" == "rhel" ]]; then
        MAJOR_VER=$(echo "$OS_VERSION_ID" | cut -d. -f1)
        case "$MAJOR_VER" in
            8|9) SUPPORTED=1 ;;
        esac
    fi

    if [[ $SUPPORTED -eq 1 ]]; then
        echo -e "${checkmark} Detekteret understøttet operativsystem: ${GREEN}${OS_NAME}${NC}"
    else
        echo -e "${cross} Usupporteret operativsystem: ${OS_NAME}"
        echo -e "${info} Officielt understøttede operativsystemer:"
        echo -e "  - Ubuntu: 24.04, 22.04"
        echo -e "  - Debian: 13, 12, 11"
        echo -e "  - CentOS / AlmaLinux / Rocky Linux: 9, 8"
        exit 1
    fi
}

# ------------------------------------------------------------------------------
# 2. User Input & Configuration Prompts
# ------------------------------------------------------------------------------
get_user_inputs() {
    echo ""
    echo -e "${CYAN}=== Konfiguration af Paymenter ===${NC}"

    # Debug prompt option
    if [[ "$DEBUG" != "1" ]]; then
        echo -e -n "${ask} Vil du aktivere Debug-visning (viser alle detaljerede kommandoer)? [j/N]: "
        read -r ENABLE_DBG
        if [[ "$ENABLE_DBG" =~ ^[jJyY] ]]; then
            DEBUG=1
            echo -e "${checkmark} Debug-tilstand AKTIVERET."
        fi
    fi

    # App URL
    while true; do
        echo -e -n "${ask} Indtast Paymenter Domæne eller IP (f.eks. https://billing.ditdomaene.dk): "
        read -r APP_URL
        if [[ "$APP_URL" =~ ^https?://.+ ]]; then
            # Strip trailing slash if present
            APP_URL="${APP_URL%/}"
            break
        else
            echo -e "${cross} Ugyldig URL. Husk at inkludere http:// eller https://"
        fi
    done

    # Database Name
    echo -e -n "${ask} Indtast MariaDB database navn [Standard: paymenter]: "
    read -r DB_NAME
    DB_NAME="${DB_NAME:-paymenter}"

    # Database User
    echo -e -n "${ask} Indtast MariaDB bruger [Standard: paymenter]: "
    read -r DB_USER
    DB_USER="${DB_USER:-paymenter}"

    # Database Password
    DEFAULT_DB_PASS=$(tr -dc 'a-zA-Z0-9' < /dev/urandom | head -c 20)
    echo -e -n "${ask} Indtast MariaDB adgangskode [Standard (genereret): ${DEFAULT_DB_PASS}]: "
    read -r DB_PASS
    DB_PASS="${DB_PASS:-$DEFAULT_DB_PASS}"

    # Timezone
    echo -e -n "${ask} Indtast tidszone [Standard: Europe/Copenhagen]: "
    read -r APP_TIMEZONE
    APP_TIMEZONE="${APP_TIMEZONE:-Europe/Copenhagen}"
}

# ------------------------------------------------------------------------------
# 3. Install Required Dependencies & PHP Extensions
# ------------------------------------------------------------------------------
install_dependencies() {
    echo ""

    if [[ "$OS_ID" == "debian" || "$OS_ID" == "ubuntu" ]]; then
        echo -e "${info} Opdaterer systempakker (apt update)..."
        run_cmd "apt update" apt-get update -y

        echo -e "${info} Installerer påkrævede basispakker..."
        apt-get install -y curl apt-transport-https ca-certificates gnupg2 lsb-release sudo wget tar unzip git software-properties-common > /dev/null 2>&1 || \
        apt-get install -y curl apt-transport-https ca-certificates gnupg2 lsb-release sudo wget tar unzip git > /dev/null 2>&1 || true

        echo -e "${info} Konfigurerer PHP repository..."

        HAS_PHP=0
        if apt-cache show "php8.3-fpm" > /dev/null 2>&1 || apt-cache show "php8.2-fpm" > /dev/null 2>&1; then
            HAS_PHP=1
            echo -e "${checkmark} PHP 8.x pakker fundet i systemets repositories."
        fi

        if [[ $HAS_PHP -eq 0 ]]; then
            if [[ "$OS_ID" == "debian" ]]; then
                echo -e "${info} Opsætter Sury PHP repo til Debian..."
                CODENAME="${OS_CODENAME:-trixie}"
                echo "deb https://packages.sury.org/php/ ${CODENAME} main" | tee /etc/apt/sources.list.d/sury-php.list > /dev/null
                curl -fsSL https://packages.sury.org/php/apt.gpg | gpg --dearmor -o /etc/apt/trusted.gpg.d/sury-keyring.gpg > /dev/null 2>&1 || true
                apt-get update -y -qq || true
            elif [[ "$OS_ID" == "ubuntu" ]]; then
                echo -e "${info} Opsætter Ondrej PHP PPA til Ubuntu..."
                LC_ALL=C.UTF-8 add-apt-repository -y ppa:ondrej/php < /dev/null > /dev/null 2>&1 || true
                apt-get update -y -qq || true
            fi
        fi

        # Setup MariaDB 10.11 Repository if needed
        if ! command -v mariadb &> /dev/null && ! command -v mysql &> /dev/null; then
            echo -e "${info} Opsætter MariaDB 10.11 repository..."
            curl -sSL https://downloads.mariadb.com/MariaDB/mariadb_repo_setup | bash -s -- --mariadb-server-version="mariadb-10.11" > /dev/null 2>&1 || true
            apt-get update -y -qq || true
        fi

        # Detect active PHP CLI version if installed
        PHP_ACTIVE_VER=$(php -r 'echo PHP_MAJOR_VERSION.".".PHP_MINOR_VERSION;' 2>/dev/null || true)
        
        if apt-cache show "php8.3-fpm" > /dev/null 2>&1; then
            PHP_VER="8.3"
        elif apt-cache show "php8.2-fpm" > /dev/null 2>&1; then
            PHP_VER="8.2"
        else
            PHP_VER="${PHP_ACTIVE_VER:-8.3}"
        fi

        echo -e "${info} Installerer PHP ${PHP_VER}, PHP extensions (xml, dom, intl, mysql, zip, curl), MariaDB & Nginx..."

        # Base PHP packages + version-specific packages to cover all CLI/FPM versions
        PHP_PKGS="php-fpm php-common php-cli php-mysql php-mbstring php-bcmath php-xml php-curl php-zip php-intl php-gd php-sqlite3 php-redis mariadb-server nginx redis-server composer"
        
        if [[ -n "$PHP_VER" ]]; then
            PHP_PKGS="$PHP_PKGS php${PHP_VER} php${PHP_VER}-common php${PHP_VER}-cli php${PHP_VER}-gd php${PHP_VER}-mysql php${PHP_VER}-mbstring php${PHP_VER}-bcmath php${PHP_VER}-xml php${PHP_VER}-fpm php${PHP_VER}-curl php${PHP_VER}-zip php${PHP_VER}-intl php${PHP_VER}-redis"
        fi

        if [[ -n "$PHP_ACTIVE_VER" && "$PHP_ACTIVE_VER" != "$PHP_VER" ]]; then
            PHP_PKGS="$PHP_PKGS php${PHP_ACTIVE_VER}-common php${PHP_ACTIVE_VER}-cli php${PHP_ACTIVE_VER}-gd php${PHP_ACTIVE_VER}-mysql php${PHP_ACTIVE_VER}-mbstring php${PHP_ACTIVE_VER}-bcmath php${PHP_ACTIVE_VER}-xml php${PHP_ACTIVE_VER}-curl php${PHP_ACTIVE_VER}-zip php${PHP_ACTIVE_VER}-intl php${PHP_ACTIVE_VER}-redis"
        fi

        run_cmd "apt install PHP & servere" apt-get install -y -qq $PHP_PKGS || true

        # Ensure redis & xml & mysql & intl & zip are enabled
        phpenmod redis xml dom intl pdo_mysql mysqlnd mbstring bcmath curl zip gd 2>/dev/null || true

        if [[ -z "$PHP_VER" ]]; then
            PHP_VER=$(php -r 'echo PHP_MAJOR_VERSION.".".PHP_MINOR_VERSION;' 2>/dev/null || echo "8.3")
        fi

    elif [[ "$OS_ID" == "centos" || "$OS_ID" == "almalinux" || "$OS_ID" == "rocky" || "$OS_ID" == "rhel" ]]; then
        echo -e "${info} Konfigurerer EPEL og Remi PHP repositories til CentOS/RHEL..."
        MAJOR_VER=$(echo "$OS_VERSION_ID" | cut -d. -f1)
        run_cmd "dnf epel-release" dnf install -y epel-release
        run_cmd "dnf remi-release" dnf install -y https://rpms.remirepo.net/enterprise/remi-release-${MAJOR_VER}.rpm || true
        run_cmd "reset php module" dnf module reset php -y || true
        run_cmd "enable php:remi-8.3" dnf module enable php:remi-8.3 -y || true

        echo -e "${info} Installerer PHP, Nginx, MariaDB, Redis & Composer via DNF..."
        run_cmd "dnf install packages" dnf install -y php php-fpm php-common php-cli php-gd php-mysqlnd php-mbstring php-bcmath php-xml php-curl php-zip php-intl php-sqlite3 php-pecl-redis5 mariadb-server nginx redis composer wget tar unzip git
        
        systemctl enable --now php-fpm > /dev/null 2>&1 || true
        PHP_VER="8.3"
    fi

    # Install or verify Composer globally
    if ! command -v composer &> /dev/null && [ ! -x "/usr/local/bin/composer" ]; then
        echo -e "${info} Downloader Composer manuelt..."
        curl -sSLo /usr/local/bin/composer --connect-timeout 15 https://getcomposer.org/download/latest-stable/composer.phar || \
        curl -sS --connect-timeout 15 https://getcomposer.org/installer | php -- --install-dir=/usr/local/bin --filename=composer
        chmod +x /usr/local/bin/composer
    fi

    echo -e "${checkmark} Afhængigheder installeret succesfuldt (PHP ${PHP_VER} med alle extensions)."
}

# ------------------------------------------------------------------------------
# 4. Database Setup (Officielt Paymenter schema)
# ------------------------------------------------------------------------------
setup_database() {
    echo -e "${info} Opsætter MariaDB database og rettigheder..."

    run_cmd "start mariadb" systemctl start mariadb
    systemctl enable mariadb > /dev/null 2>&1 || true

    # Create database and grant access to both 127.0.0.1 and localhost as per official docs
    mariadb -u root <<EOF
CREATE DATABASE IF NOT EXISTS \`${DB_NAME}\`;
CREATE USER IF NOT EXISTS '${DB_USER}'@'127.0.0.1' IDENTIFIED BY '${DB_PASS}';
CREATE USER IF NOT EXISTS '${DB_USER}'@'localhost' IDENTIFIED BY '${DB_PASS}';
GRANT ALL PRIVILEGES ON \`${DB_NAME}\`.* TO '${DB_USER}'@'127.0.0.1' WITH GRANT OPTION;
GRANT ALL PRIVILEGES ON \`${DB_NAME}\`.* TO '${DB_USER}'@'localhost' WITH GRANT OPTION;
FLUSH PRIVILEGES;
EOF

    echo -e "${checkmark} Database '${DB_NAME}' og bruger '${DB_USER}' oprettet."
}

# ------------------------------------------------------------------------------
# 5. Download & Install Paymenter (Officielle skridt)
# ------------------------------------------------------------------------------
install_paymenter() {
    echo -e "${info} Downloader og installerer Paymenter..."

    INSTALL_DIR="/var/www/paymenter"

    if [ -d "$INSTALL_DIR" ]; then
        echo -e "${info} Fjerner eksisterende Paymenter-mappe..."
        rm -rf "$INSTALL_DIR"
    fi

    mkdir -p "$INSTALL_DIR"
    cd "$INSTALL_DIR"

    # Download latest release
    run_cmd "download paymenter release" curl -Lo paymenter.tar.gz --connect-timeout 15 https://github.com/paymenter/paymenter/releases/latest/download/paymenter.tar.gz
    run_cmd "udpak paymenter.tar.gz" tar -xzvf paymenter.tar.gz
    rm -f paymenter.tar.gz

    # Official Permissions
    chmod -R 755 storage/ bootstrap/cache/

    # Configure .env file
    cp .env.example .env

    # Update .env settings according to official documentation
    sed -i "s|^APP_URL=.*|APP_URL=${APP_URL}|g" .env
    sed -i "s|^APP_TIMEZONE=.*|APP_TIMEZONE=${APP_TIMEZONE}|g" .env
    sed -i "s|^DB_HOST=.*|DB_HOST=127.0.0.1|g" .env
    sed -i "s|^DB_PORT=.*|DB_PORT=3306|g" .env
    sed -i "s|^DB_DATABASE=.*|DB_DATABASE=${DB_NAME}|g" .env
    sed -i "s|^DB_USERNAME=.*|DB_USERNAME=${DB_USER}|g" .env
    sed -i "s|^DB_PASSWORD=.*|DB_PASSWORD=${DB_PASS}|g" .env
    sed -i "s|^CACHE_DRIVER=.*|CACHE_DRIVER=redis|g" .env
    sed -i "s|^SESSION_DRIVER=.*|SESSION_DRIVER=redis|g" .env
    sed -i "s|^QUEUE_CONNECTION=.*|QUEUE_CONNECTION=redis|g" .env

    # Detect exact composer binary path
    COMPOSER_BIN=$(command -v composer 2>/dev/null || true)
    if [ -z "$COMPOSER_BIN" ]; then
        if [ -x "/usr/local/bin/composer" ]; then
            COMPOSER_BIN="/usr/local/bin/composer"
        elif [ -x "/usr/bin/composer" ]; then
            COMPOSER_BIN="/usr/bin/composer"
        else
            echo -e "${info} Henter Composer direkte..."
            curl -sSLo /usr/local/bin/composer https://getcomposer.org/download/latest-stable/composer.phar
            chmod +x /usr/local/bin/composer
            COMPOSER_BIN="/usr/local/bin/composer"
        fi
    fi

    echo -e "${info} Installerer Composer-afhængigheder..."
    export COMPOSER_ALLOW_SUPERUSER=1
    run_cmd "composer install" "$COMPOSER_BIN" install --no-dev --optimize-autoloader --ignore-platform-reqs

    echo -e "${info} Genererer applikationsnøgle (key:generate)..."
    run_cmd "php artisan key:generate" php artisan key:generate --force

    echo -e "${info} Opretter storage link..."
    php artisan storage:link > /dev/null 2>&1 || true

    echo -e "${info} Kører databasemigreringer (php artisan migrate --force --seed)..."
    run_cmd "php artisan migrate" php artisan migrate --force --seed

    echo -e "${info} Seeder databasen (CustomPropertySeeder)..."
    php artisan db:seed --class=CustomPropertySeeder --force 2>&1 || true

    chown -R www-data:www-data "$INSTALL_DIR" 2>/dev/null || chown -R nginx:nginx "$INSTALL_DIR" 2>/dev/null || true
    echo -e "${checkmark} Paymenter filer installeret."
}

# ------------------------------------------------------------------------------
# 6. Nginx Web Server Configuration (Officielt Nginx setup)
# ------------------------------------------------------------------------------
setup_nginx() {
    echo -e "${info} Konfigurerer Nginx webserver (Officiel konfiguration)..."

    # Extract hostname from APP_URL
    DOMAIN=$(echo "$APP_URL" | sed -e 's|https://||' -e 's|http://||' -e 's|:.*||' -e 's|/.*||')

    SOCKET_PATH="/var/run/php/php${PHP_VER}-fpm.sock"
    if [ ! -S "$SOCKET_PATH" ]; then
        if [ -S "/run/php/php${PHP_VER}-fpm.sock" ]; then
            SOCKET_PATH="/run/php/php${PHP_VER}-fpm.sock"
        elif [ -S "/var/run/php/php8.3-fpm.sock" ]; then
            SOCKET_PATH="/var/run/php/php8.3-fpm.sock"
        elif [ -S "/run/php-fpm/www.sock" ]; then
            SOCKET_PATH="/run/php-fpm/www.sock"
        elif [ -S "/run/php/php-fpm.sock" ]; then
            SOCKET_PATH="/run/php/php-fpm.sock"
        fi
    fi

    # Determine Nginx config path
    if [ -d "/etc/nginx/sites-available" ]; then
        CONF_FILE="/etc/nginx/sites-available/paymenter.conf"
    else
        CONF_FILE="/etc/nginx/conf.d/paymenter.conf"
    fi

    # Official Nginx block from Paymenter Webserver Documentation
    cat <<EOF > "$CONF_FILE"
server {
    listen 80;
    listen [::]:80;
    server_name ${DOMAIN};
    root /var/www/paymenter/public;

    add_header X-Frame-Options "SAMEORIGIN";
    add_header X-Content-Type-Options "nosniff";

    index index.php;

    charset utf-8;

    location / {
        try_files \$uri \$uri/ /index.php?\$query_string;
    }

    location ~ ^/index\.php(/|$) {
        fastcgi_pass unix:${SOCKET_PATH};
        fastcgi_param SCRIPT_FILENAME \$realpath_root\$fastcgi_script_name;
        include fastcgi_params;
        fastcgi_hide_header X-Powered-By;
    }
}
EOF

    # Symlink on Debian/Ubuntu
    if [ -d "/etc/nginx/sites-available" ]; then
        rm -f /etc/nginx/sites-enabled/default
        ln -sf /etc/nginx/sites-available/paymenter.conf /etc/nginx/sites-enabled/paymenter.conf
    fi

    # Set official permissions
    chown -R www-data:www-data /var/www/paymenter/ 2>/dev/null || chown -R nginx:nginx /var/www/paymenter/ 2>/dev/null || true

    # Test and restart Nginx
    run_cmd "nginx test" nginx -t
    run_cmd "restart nginx" systemctl restart nginx
    systemctl enable nginx > /dev/null 2>&1 || true

    echo -e "${checkmark} Nginx konfigureret og startet."
}

# ------------------------------------------------------------------------------
# 7. Systemd Queue Worker & Cron Job (Officielt Systemd & Cron setup)
# ------------------------------------------------------------------------------
setup_services() {
    echo -e "${info} Opsætter Systemd Queue Worker og Cron (Officielt setup)..."

    RUN_USER="www-data"
    id -u www-data >/dev/null 2>&1 || RUN_USER="nginx"

    # Official Systemd Service File from Paymenter Documentation
    cat <<EOF > /etc/systemd/system/paymenter.service
[Unit]
Description=Paymenter Queue Worker

[Service]
User=${RUN_USER}
Group=${RUN_USER}
Restart=always
ExecStart=/usr/bin/php /var/www/paymenter/artisan queue:work
StartLimitInterval=180
StartLimitBurst=30
RestartSec=5s

[Install]
WantedBy=multi-user.target
EOF

    run_cmd "systemctl daemon-reload" systemctl daemon-reload
    run_cmd "enable paymenter.service" systemctl enable --now paymenter.service
    systemctl enable --now redis-server > /dev/null 2>&1 || systemctl enable --now redis > /dev/null 2>&1 || true

    # Official Cron job for schedule:run
    CRON_CMD="* * * * * php /var/www/paymenter/artisan schedule:run >> /dev/null 2>&1"
    (crontab -u ${RUN_USER} -l 2>/dev/null | grep -Fv "paymenter/artisan schedule:run" ; echo "$CRON_CMD") | crontab -u ${RUN_USER} -

    echo -e "${checkmark} Queue worker service og Cron opsat."
}

# ------------------------------------------------------------------------------
# 8. Create Admin User & App Init
# ------------------------------------------------------------------------------
initialize_admin() {
    echo ""
    echo -e "${CYAN}=== Initialisering af Paymenter & Admin Bruger ===${NC}"
    cd /var/www/paymenter
    
    echo -e "${info} Kører php artisan app:init..."
    php artisan app:init || true

    echo -e "${info} Kører php artisan app:user:create..."
    php artisan app:user:create || true
}

# ------------------------------------------------------------------------------
# Main Execution
# ------------------------------------------------------------------------------
main() {
    clear
    echo -e "${CYAN}"
    echo "========================================================"
    echo " Paymenter Installer - mrwolfdk12/paymenter-installer  "
    echo "========================================================"
    echo -e "${NC}"

    check_distribution
    get_user_inputs
    install_dependencies
    setup_database
    install_paymenter
    setup_nginx
    setup_services
    initialize_admin

    echo ""
    echo -e "${GREEN}========================================================${NC}"
    echo -e "${GREEN}   Paymenter installation er udført succesfuldt!      ${NC}"
    echo -e "${GREEN}========================================================${NC}"
    echo -e "${WHITE}URL:${NC} ${APP_URL}"
    echo -e "${WHITE}Database Navn:${NC} ${DB_NAME}"
    echo -e "${WHITE}Database Bruger:${NC} ${DB_USER}"
    echo -e "${WHITE}Database Kode:${NC} ${DB_PASS}"
    echo -e "${WHITE}Installationssti:${NC} /var/www/paymenter"
    echo ""
    echo -e "${YELLOW}Tip: Hvis du skal bruge SSL (HTTPS), kan du køre Certbot:${NC}"
    echo -e "  apt-get install certbot python3-certbot-nginx -y (Debian/Ubuntu)"
    echo -e "  dnf install certbot python3-certbot-nginx -y (CentOS/RHEL)"
    echo -e "  certbot --nginx -d $(echo "$APP_URL" | sed -e 's|https://||' -e 's|http://||' -e 's|:.*||' -e 's|/.*||')"
    echo -e "${GREEN}========================================================${NC}"
}

main "$@"
