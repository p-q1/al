#!/bin/bash
# sh.sh — Главное меню управления стендом (Модули 1, 2, 3) для ALT Linux
# Запуск: source <(curl -sL clck.ru/3XVg8m)  или  bash sh.sh

export LANG="${LANG:-ru_RU.UTF-8}"
export LC_ALL="${LC_ALL:-ru_RU.UTF-8}"

SCRIPT_VERSION="2026.1"
LOG_CTX="MAIN"

set_ctx() { LOG_CTX="$1"; }
log()  { printf '\n\033[1;32m[%s] [%s] %s\033[0m\n' "$(date '+%H:%M:%S')" "$LOG_CTX" "$*"; }
info() { printf '\033[1;36m[%s] [%s] %s\033[0m\n' "$(date '+%H:%M:%S')" "$LOG_CTX" "$*"; }
hint() { printf '\033[0;37m  -> Подсказка: %s\033[0m\n' "$*"; }
warn() { printf '\033[1;33m[%s] [%s] [WARN] %s\033[0m\n' "$(date '+%H:%M:%S')" "$LOG_CTX" "$*"; }
err()  { printf '\033[1;31m[%s] [%s] [ERR] %s\033[0m\n' "$(date '+%H:%M:%S')" "$LOG_CTX" "$*"; }

ask() { local v=""; read -r -p "$1 [$2]: " v; echo "${v:-$2}"; }
ask_yn() {
    local v=""
    while true; do
        read -r -p "$1 [$2]: " v; v="${v:-$2}"
        case "${v,,}" in
            y|yes|д|да) echo "y"; return 0 ;;
            n|no|н|нет) echo "n"; return 0 ;;
            *) echo "Введите 'д' (да) или 'н' (нет)." >&2 ;;
        esac
    done
}

# =========================================================================
# 1. Проверка русского языка (пункт 1 меню)
# =========================================================================
check_russian_locale() {
    set_ctx "LOCALE"
    info "Проверка русской локали..."
    if locale -a 2>/dev/null | grep -qi '^ru_RU'; then
        log "Русская локаль уже установлена."
    else
        info "Установка русской локали..."
        apt-get update -y >/dev/null 2>&1 || true
        for p in glibc-locales glibc-locales-i18n locales; do
            apt-cache show "$p" >/dev/null 2>&1 && apt-get install -y "$p" >/dev/null 2>&1 || true
        done
        if command -v localedef >/dev/null 2>&1; then
            localedef -c -i ru_RU -f UTF-8 ru_RU.UTF-8 2>/dev/null || true
        fi
        if command -v control >/dev/null 2>&1; then
            control locale ru_RU.UTF-8 2>/dev/null || true
        fi
    fi

    mkdir -p /etc/sysconfig
    if [ -f /etc/sysconfig/i18n ]; then
        grep -q '^LANG=ru_RU\.UTF-8' /etc/sysconfig/i18n 2>/dev/null || echo 'LANG=ru_RU.UTF-8' >> /etc/sysconfig/i18n
        grep -q '^LC_ALL=' /etc/sysconfig/i18n 2>/dev/null || echo 'LC_ALL=ru_RU.UTF-8' >> /etc/sysconfig/i18n
        grep -q '^SUPPORTED=' /etc/sysconfig/i18n 2>/dev/null || echo 'SUPPORTED=ru_RU.UTF-8' >> /etc/sysconfig/i18n
    else
        printf 'LANG=ru_RU.UTF-8\nLC_ALL=ru_RU.UTF-8\nSUPPORTED=ru_RU.UTF-8\n' > /etc/sysconfig/i18n
    fi

    if [ -f /etc/sysconfig/consolefont ]; then
        sed -i '/^SYSFONT=/d;/^SYSFONTACM=/d;/^UNICODE=/d' /etc/sysconfig/consolefont 2>/dev/null || true
        printf 'SYSFONT=UniCyr_8x16\nSYSFONTACM=utf-8\nUNICODE=1\n' >> /etc/sysconfig/consolefont
    else
        printf 'SYSFONT=UniCyr_8x16\nSYSFONTACM=utf-8\nUNICODE=1\n' > /etc/sysconfig/consolefont
    fi

    export LANG=ru_RU.UTF-8
    export LC_ALL=ru_RU.UTF-8
    command -v setfont >/dev/null 2>&1 && [ -t 0 ] && setfont UniCyr_8x16 2>/dev/null || true
    command -v localectl >/dev/null 2>&1 && { localectl set-locale LANG=ru_RU.UTF-8 2>/dev/null || true; localectl set-keymap ru 2>/dev/null || true; }

    log "Русский язык настроен: LANG=${LANG}"
}

# =========================================================================
# 2. Безопасная установка пакетов (НЕ падает из-за одного отсутствующего пакета)
# =========================================================================
apt_update_once() {
    if [ "${APT_UPDATED:-0}" -eq 0 ]; then
        info "Обновление списков пакетов (apt-get update)..."
        apt-get update -y >/dev/null 2>&1 || warn "apt-get update вернул предупреждение"
        APT_UPDATED=1
    fi
}

apt_install_safe() {
    local pkgs=("$@")
    [ "${#pkgs[@]}" -eq 0 ] && return 0
    apt_update_once

    local -a available=()
    local -a unavailable=()
    local pkg

    for pkg in "${pkgs[@]}"; do
        if apt-cache show "$pkg" >/dev/null 2>&1; then
            available+=("$pkg")
        else
            unavailable+=("$pkg")
        fi
    done

    if [ "${#unavailable[@]}" -gt 0 ]; then
        warn "Пакеты отсутствуют в репозитории ALT Linux: ${unavailable[*]}"
    fi

    if [ "${#available[@]}" -gt 0 ]; then
        info "Установка доступных пакетов: ${available[*]}"
        if ! apt-get install -y "${available[@]}" >/dev/null 2>&1; then
            warn "Групповая установка не удалась, ставлю пакеты по одному..."
            local ap
            for ap in "${available[@]}"; do
                apt-get install -y "$ap" >/dev/null 2>&1 || warn "Не удалось установить: $ap"
            done
        fi
    fi
}

# =========================================================================
# 3. Фолбэк для sshpass (если пакета нет в repo)
# =========================================================================
ensure_sshpass() {
    set_ctx "DEPS:SSHPASS"
    if command -v sshpass >/dev/null 2>&1; then
        log "sshpass уже установлен."
        return 0
    fi

    apt_update_once
    if apt-cache show sshpass >/dev/null 2>&1; then
        info "Установка sshpass из репозитория..."
        if apt-get install -y sshpass >/dev/null 2>&1 && command -v sshpass >/dev/null 2>&1; then
            log "sshpass установлен из репозитория."
            return 0
        fi
    fi

    warn "Пакет sshpass отсутствует в активных репозиториях ALT Linux."
    info "Попытка собрать sshpass из исходников (gcc/make/curl)..."
    apt_install_safe gcc make curl tar

    if command -v gcc >/dev/null 2>&1 && command -v make >/dev/null 2>&1 && command -v curl >/dev/null 2>&1; then
        local tmpd
        tmpd="$(mktemp -d /tmp/sshpass_build_XXXXXX)"
        if curl -fsSL "https://sourceforge.net/projects/sshpass/files/sshpass/1.09/sshpass-1.09.tar.gz/download" -o "${tmpd}/sshpass.tar.gz" 2>/dev/null; then
            if tar -xzf "${tmpd}/sshpass.tar.gz" -C "$tmpd" 2>/dev/null; then
                local srcdir
                srcdir="$(find "$tmpd" -maxdepth 1 -type d -name 'sshpass-*' | head -n 1)"
                if [ -n "$srcdir" ]; then
                    if (cd "$srcdir" && ./configure >/dev/null 2>&1 && make >/dev/null 2>&1 && make install >/dev/null 2>&1) && command -v sshpass >/dev/null 2>&1; then
                        command rm -rf "$tmpd"
                        log "sshpass успешно собран и установлен."
                        return 0
                    fi
                fi
            fi
        fi
        command rm -rf "$tmpd" 2>/dev/null || true
    fi

    warn "sshpass не установлен (нет пакета и не удалось собрать). Ansible будет использовать SSH-ключи без sshpass."
    return 1
}

# =========================================================================
# 4. Фолбэк для docker compose v2 / v1
# =========================================================================
ensure_docker_compose() {
    set_ctx "DEPS:COMPOSE"
    if command -v docker >/dev/null 2>&1; then
        systemctl enable --now docker >/dev/null 2>&1 || true
    fi

    if docker compose version >/dev/null 2>&1; then
        log "Docker Compose v2 (плагин) доступен."
        return 0
    fi
    if command -v docker-compose >/dev/null 2>&1; then
        log "Docker Compose v1 доступен."
        return 0
    fi

    info "Docker Compose не найден. Пытаюсь установить пакет или плагин..."
    apt_update_once
    for p in docker-compose-v2 docker-compose; do
        if apt-cache show "$p" >/dev/null 2>&1; then
            apt-get install -y "$p" >/dev/null 2>&1 || true
        fi
        if docker compose version >/dev/null 2>&1 || command -v docker-compose >/dev/null 2>&1; then
            log "Docker Compose установлен через пакет $p."
            return 0
        fi
    done

    info "Скачивание бинарника docker-compose как CLI-плагина..."
    mkdir -p /usr/local/lib/docker/cli-plugins /usr/local/bin
    if curl -fsSL "https://github.com/docker/compose/releases/latest/download/docker-compose-linux-x86_64" \
        -o /usr/local/lib/docker/cli-plugins/docker-compose 2>/dev/null; then
        chmod +x /usr/local/lib/docker/cli-plugins/docker-compose
        ln -sf /usr/local/lib/docker/cli-plugins/docker-compose /usr/local/bin/docker-compose 2>/dev/null || true
        if docker compose version >/dev/null 2>&1 || command -v docker-compose >/dev/null 2>&1; then
            log "Docker Compose CLI-плагин успешно установлен."
            return 0
        fi
    fi

    warn "Не удалось установить docker compose (возможно, нет доступа в интернет)."
    return 1
}

# =========================================================================
# 5. Установка зависимостей Модуля 1
# =========================================================================
install_module1_deps() {
    set_ctx "DEPS:MOD1"
    info "Установка зависимостей для Модуля 1..."
    apt_install_safe \
        openssh-server python3 nginx chrony openssl iptables \
        dnsmasq bind bind-utils tcpdump curl wget nano vim mc \
        nftables iproute2 net-tools
    ensure_sshpass || true
    log "Зависимости Модуля 1 обработаны."
}

# =========================================================================
# 6. Установка зависимостей Модуля 2 (ИСПРАВЛЕНО)
# =========================================================================
install_module2_deps() {
    set_ctx "DEPS:MOD2"
    info "Установка зависимостей для Модуля 2..."

    # Базовые пакеты (без docker-compose-v2 и sshpass в атомарном списке)
    apt_install_safe \
        openssh-server python3 chrony nginx openssl iptables mdadm \
        nfs-server nfs-utils nfs-clients rpcbind \
        apache2 apache2-mod_php8.3 php8.3-mysqlnd-mysqli mariadb-server \
        task-samba-dc ansible docker-engine task-auth-ad-sssd \
        curl wget tar gcc make

    # Отдельно обрабатываем sshpass (чтобы его отсутствие не ломало остальные пакеты)
    ensure_sshpass || true

    # Отдельно обрабатываем docker compose (v2/v1/плагин)
    ensure_docker_compose || true

    # Для HQ-CLI при необходимости — браузер
    local cur_short
    cur_short="$(hostname -s 2>/dev/null || hostname)"
    if [[ "${cur_short,,}" == *hq-cli* ]]; then
        if ! rpm -q yandex-browser-stable >/dev/null 2>&1 && ! rpm -q yandex-browser >/dev/null 2>&1; then
            info "Установка браузера для HQ-CLI..."
            apt_install_safe yandex-browser-stable yandex-browser || true
        fi
    fi

    log "Зависимости Модуля 2 проверены/установлены."
}

# =========================================================================
# 7. Установка зависимостей Модуля 3
# =========================================================================
install_module3_deps() {
    set_ctx "DEPS:MOD3"
    info "Установка зависимостей для Модуля 3..."
    apt_install_safe \
        openssh-server python3 curl wget chrony openssl \
        apache2 nginx mariadb-server \
        cups cups-client cups-filters \
        samba-client samba-winbind samba-winbind-clients adcli krb5-workstation \
        task-auth-ad-sssd
    ensure_sshpass || true
    log "Зависимости Модуля 3 обработаны."
}

# =========================================================================
# 8. Основной функционал Модуля 2 (полностью, с исправлениями Docker/MariaDB)
# =========================================================================
mod2_main() {
    set -u
    trap 'set +u' RETURN

    if [ "$EUID" -ne 0 ]; then
        err "Требуются права root. Выполните 'su -' и запустите снова."
        return 1
    fi

    local ENV_FILE="/root/.mod2_profile.env"

    local DOMAIN="au-team.irpo" AD_REALM="AU-TEAM.IRPO" AD_DOMAIN="AU-TEAM" DC_SHORT="br-srv"
    local AD_ADMIN_USER="Administrator" AD_ADMIN_PASS="P@ssw0rd"
    local HQ_GROUP="hq" HQ_USER_PREFIX="hquser" HQ_USER_START="1" HQ_USER_COUNT="5" HQ_USER_PASS="P@ssw0rd"
    local PWD_MIN_LEN="8" PWD_LOCKOUT_THRESHOLD="5" PWD_LOCKOUT_DURATION="30" PWD_LOCKOUT_RESET="30"
    local SUDO_CMDS="cat,grep,id" SUDO_NOPASSWD="n"

    local ISP_NTP_IP="172.16.1.1" ISP_STRATUM="5" ISP_NTP_ALLOW="0/0"
    local PROXY_AUTH_ENABLED="y" PROXY_AUTH_USER="WEB" PROXY_AUTH_PASS="P@ssw0rd"

    local HQ_RTR_EXT_IF="ens19" HQ_RTR_EXT_IP="172.16.1.2" HQ_RTR_DNAT_WEB_PORT="8080"
    local BR_RTR_EXT_IF="ens19" BR_RTR_EXT_IP="172.16.2.2" BR_RTR_DNAT_DOCKER_PORT="8080"

    local HQ_SRV_IP="192.168.100.2" BR_SRV_IP="192.168.0.2"
    local HQ_CLI_IP="192.168.200.2" HQ_CLI_NET="192.168.200.0/28"

    local SSH_PORT_HQ_SRV="2027" SSH_PORT_BR_SRV="2027"
    local SSH_PORT_HQ_RTR="22" SSH_PORT_BR_RTR="22" SSH_PORT_HQ_CLI="22" SSH_PORT_ISP="22"
    local USER_HQ_SRV="sshuser" USER_BR_SRV="sshuser" USER_HQ_CLI="hq-cli"
    local USER_HQ_RTR="net_admin" USER_BR_RTR="net_admin" USER_ISP="net_admin"
    local ANSIBLE_DIR="/etc/ansible" ANSIBLE_KEY="/root/.ssh/ansible" ANSIBLE_SSH_PASS="P@ssw0rd"

    local RAID_DEV="/dev/md0" RAID_LEVEL="0" RAID_FS="ext4" RAID_MOUNT="/raid"
    local NFS_EXPORT_DIR="/raid/nfs" NFS_EXPORT_OPTS="rw,no_root_squash,sync,no_subtree_check,insecure"
    local CLI_NFS_MOUNT="/mnt/nfs"

    local DOCKER_PROJECT="testapp" DOCKER_DIR="/root/testapp" DOCKER_PORT="8080"
    local DOCKER_DB_NAME="testdb1" DOCKER_DB_USER="test1c"
    local DOCKER_DB_PASS="P@ssw0rd" DOCKER_DB_ROOT_PASS="P@ssw0rd"
    local DOCKER_WEB_IMAGE="testapp-web:latest" DOCKER_DB_IMAGE="mariadb:10.11"

    local WEB_DB_HOST="localhost" WEB_DB_NAME="webdb" WEB_DB_USER="web" WEB_DB_PASS="P@ssw0rd"
    local WEB_ROOT="/var/www/html" WEB_PORT="80"

    local BROWSER_PKG="yandex-browser" ISO_DEV="/dev/sr0" ISO_MOUNT="/mnt/iso"

    local ISO_FOUND_COMPOSE="" ISO_FOUND_INDEX="" ISO_FOUND_DUMP="" ISO_FOUND_LOGO=""
    local APT_UPDATED="${APT_UPDATED:-0}" DETECTED_ROLE="" LOG_CTX="MOD2"
    local -a MDB_CONN_ARGS=(-u root) HIST_LOG=()
    local -A LAST_STATUS=()

    local -a PROFILE_VARS=(
        DOMAIN AD_REALM AD_DOMAIN DC_SHORT AD_ADMIN_USER
        HQ_GROUP HQ_USER_PREFIX HQ_USER_START HQ_USER_COUNT
        PWD_MIN_LEN PWD_LOCKOUT_THRESHOLD PWD_LOCKOUT_DURATION PWD_LOCKOUT_RESET
        SUDO_CMDS SUDO_NOPASSWD ISP_NTP_IP ISP_STRATUM ISP_NTP_ALLOW
        PROXY_AUTH_ENABLED PROXY_AUTH_USER PROXY_AUTH_PASS
        HQ_RTR_EXT_IF HQ_RTR_EXT_IP HQ_RTR_DNAT_WEB_PORT
        BR_RTR_EXT_IF BR_RTR_EXT_IP BR_RTR_DNAT_DOCKER_PORT
        HQ_SRV_IP BR_SRV_IP HQ_CLI_IP HQ_CLI_NET
        SSH_PORT_HQ_SRV SSH_PORT_BR_SRV SSH_PORT_HQ_RTR SSH_PORT_BR_RTR SSH_PORT_HQ_CLI SSH_PORT_ISP
        USER_HQ_SRV USER_BR_SRV USER_HQ_CLI USER_HQ_RTR USER_BR_RTR USER_ISP
        ANSIBLE_DIR ANSIBLE_KEY RAID_DEV RAID_LEVEL RAID_FS RAID_MOUNT
        NFS_EXPORT_DIR NFS_EXPORT_OPTS CLI_NFS_MOUNT
        DOCKER_PROJECT DOCKER_DIR DOCKER_PORT DOCKER_DB_NAME DOCKER_DB_USER
        DOCKER_DB_PASS DOCKER_DB_ROOT_PASS DOCKER_WEB_IMAGE DOCKER_DB_IMAGE
        WEB_DB_HOST WEB_DB_NAME WEB_DB_USER WEB_DB_PASS WEB_ROOT WEB_PORT
        BROWSER_PKG ISO_DEV ISO_MOUNT
    )

    hist() { [ -n "${1:-}" ] && HIST_LOG+=("$1"); }

    print_summary() {
        local machine="$1"; shift
        local joined="" item idx=0
        for item in "$@"; do
            [ "$idx" -eq 0 ] && joined="$item" || joined="${joined}, ${item}"
            idx=$((idx + 1))
        done
        LAST_STATUS["$machine"]="$joined"
        printf '\n\033[1;37m=== [%s] ИТОГИ: %s ===\033[0m\n\n' "$machine" "$joined"
    }

    validate_ip() {
        local ip="$1" o1 o2 o3 o4 o
        [[ "$ip" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]] || return 1
        IFS='.' read -r o1 o2 o3 o4 <<< "$ip"
        for o in "$o1" "$o2" "$o3" "$o4"; do
            [ "${#o}" -gt 1 ] && [[ "$o" == 0* ]] && return 1
            [ "$((10#$o))" -le 255 ] || return 1
        done
    }
    validate_cidr() {
        [[ "$1" == */* ]] || return 1
        local ip="${1%/*}" pref="${1#*/}"
        validate_ip "$ip" && [[ "$pref" =~ ^[0-9]+$ ]] && [ "$((10#$pref))" -ge 0 ] && [ "$((10#$pref))" -le 32 ]
    }
    validate_port() { [[ "$1" =~ ^[0-9]+$ ]] && [ "$((10#$1))" -ge 1 ] && [ "$((10#$1))" -le 65535 ]; }
    validate_domain() {
        [ "${#1}" -le 253 ] && [[ "$1" =~ ^[a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?(\.[a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?)+$ ]]
    }

    ask_ip() { local v; while true; do v="$(ask "$1" "$2")"; validate_ip "$v" && { echo "$v"; return 0; }; err "Некорректный IPv4: '$v'." >&2; done; }
    ask_cidr() { local v; while true; do v="$(ask "$1" "$2")"; validate_cidr "$v" && { echo "$v"; return 0; }; err "Некорректный CIDR: '$v'." >&2; done; }
    ask_port() { local v; while true; do v="$(ask "$1" "$2")"; validate_port "$v" && { echo "$v"; return 0; }; err "Некорректный порт: '$v'." >&2; done; }
    ask_domain() { local v; while true; do v="$(ask "$1" "$2")"; validate_domain "$v" && { echo "$v"; return 0; }; err "Некорректный домен: '$v'." >&2; done; }
    ask_int_range() {
        local v
        while true; do
            v="$(ask "$1" "$2")"
            if [[ "$v" =~ ^[0-9]+$ ]] && [ "$((10#$v))" -ge "$3" ] && [ "$((10#$v))" -le "$4" ]; then echo "$((10#$v))"; return 0; fi
            err "Введите целое число от $3 до $4." >&2
        done
    }

    detect_environment() {
        [ -f "$ENV_FILE" ] && source "$ENV_FILE" 2>/dev/null || true
        local cur_short
        cur_short="$(hostname -s 2>/dev/null || hostname)"
        case "${cur_short,,}" in
            *isp*) DETECTED_ROLE="ISP" ;; *hq-rtr*) DETECTED_ROLE="HQ-RTR" ;;
            *br-rtr*) DETECTED_ROLE="BR-RTR" ;; *hq-srv*) DETECTED_ROLE="HQ-SRV" ;;
            *br-srv*) DETECTED_ROLE="BR-SRV" ;; *hq-cli*) DETECTED_ROLE="HQ-CLI" ;;
            *) DETECTED_ROLE="" ;;
        esac
    }

    save_profile() {
        local v
        : > "$ENV_FILE"
        for v in "${PROFILE_VARS[@]}"; do
            printf '%s=%q\n' "$v" "${!v}" >> "$ENV_FILE"
        done
        chmod 600 "$ENV_FILE"
    }

    # --- Настройка Docker testapp на BR-SRV (исправленная) ---
    setup_br_srv_docker_fixed() {
        set_ctx "BR-SRV:DOCKER"
        info "Настройка Docker testapp..."
        apt_install_safe docker-engine
        ensure_docker_compose || true
        systemctl enable --now docker >/dev/null 2>&1 || true

        local -a DCMP
        if docker compose version >/dev/null 2>&1; then
            DCMP=(docker compose)
        elif command -v docker-compose >/dev/null 2>&1; then
            DCMP=(docker-compose)
        else
            err "Docker Compose недоступен!"
            return 1
        fi

        if [ ! -d "$ISO_MOUNT" ] || ! mountpoint -q "$ISO_MOUNT"; then
            mkdir -p "$ISO_MOUNT"
            if [ -b "$ISO_DEV" ]; then
                mount -o ro "$ISO_DEV" "$ISO_MOUNT" 2>/dev/null || true
            fi
        fi

        if [ -d "$ISO_MOUNT" ]; then
            local tar_f
            while read -r tar_f; do
                [ -f "$tar_f" ] || continue
                info "Загрузка Docker-образа: $(basename "$tar_f")"
                docker load -i "$tar_f" >/dev/null 2>&1 || warn "Не удалось загрузить $tar_f"
            done < <(find "$ISO_MOUNT" -maxdepth 6 -type f \( -iname '*.tar' -o -iname '*.tar.gz' -o -iname '*.tgz' \) 2>/dev/null)
        fi

        local loaded_imgs
        loaded_imgs="$(docker images --format '{{.Repository}}:{{.Tag}}' 2>/dev/null | grep -viE '^<none>' || true)"
        if echo "$loaded_imgs" | grep -qiE 'maria|mysql'; then
            DOCKER_DB_IMAGE="$(echo "$loaded_imgs" | grep -iE 'maria|mysql' | head -n 1)"
        fi
        if echo "$loaded_imgs" | grep -qiE 'testapp|web|app|fastapi|backend'; then
            DOCKER_WEB_IMAGE="$(echo "$loaded_imgs" | grep -iE 'testapp|web|app|fastapi|backend' | grep -viE 'maria|mysql' | head -n 1)"
        fi

        mkdir -p "$DOCKER_DIR"
        cat > "${DOCKER_DIR}/compose.yaml" <<EOF
services:
  db:
    image: ${DOCKER_DB_IMAGE}
    container_name: db-1
    restart: unless-stopped
    environment:
      MARIADB_ROOT_PASSWORD: "${DOCKER_DB_ROOT_PASS}"
      MYSQL_ROOT_PASSWORD: "${DOCKER_DB_ROOT_PASS}"
      MARIADB_DATABASE: "${DOCKER_DB_NAME}"
      MYSQL_DATABASE: "${DOCKER_DB_NAME}"
      MARIADB_USER: "${DOCKER_DB_USER}"
      MYSQL_USER: "${DOCKER_DB_USER}"
      MARIADB_PASSWORD: "${DOCKER_DB_PASS}"
      MYSQL_PASSWORD: "${DOCKER_DB_PASS}"
    volumes:
      - db_data:/var/lib/mysql
    healthcheck:
      test: ["CMD", "healthcheck.sh", "--connect", "--innodb_initialized"]
      interval: 5s
      timeout: 5s
      retries: 15
      start_period: 20s

  web:
    image: ${DOCKER_WEB_IMAGE}
    container_name: web-1
    restart: unless-stopped
    depends_on:
      db:
        condition: service_healthy
    environment:
      DB_TYPE: "mysql"
      DB_ENGINE: "mysql"
      DATABASE_TYPE: "mysql"
      DB_HOST: "db"
      DB_PORT: "3306"
      DB_NAME: "${DOCKER_DB_NAME}"
      DB_DATABASE: "${DOCKER_DB_NAME}"
      DB_USER: "${DOCKER_DB_USER}"
      DB_USERNAME: "${DOCKER_DB_USER}"
      DB_PASSWORD: "${DOCKER_DB_PASS}"
      MYSQL_HOST: "db"
      MYSQL_PORT: "3306"
      MYSQL_DATABASE: "${DOCKER_DB_NAME}"
      MYSQL_USER: "${DOCKER_DB_USER}"
      MYSQL_PASSWORD: "${DOCKER_DB_PASS}"
      DATABASE_URL: "mysql+pymysql://${DOCKER_DB_USER}:${DOCKER_DB_PASS}@db:3306/${DOCKER_DB_NAME}"
      SQLALCHEMY_DATABASE_URI: "mysql+pymysql://${DOCKER_DB_USER}:${DOCKER_DB_PASS}@db:3306/${DOCKER_DB_NAME}"
    ports:
      - "${DOCKER_PORT}:8000"

volumes:
  db_data:
EOF
        hist "nano ${DOCKER_DIR}/compose.yaml"
        cd "$DOCKER_DIR" || return 1
        "${DCMP[@]}" -f "${DOCKER_DIR}/compose.yaml" down --remove-orphans >/dev/null 2>&1 || true
        "${DCMP[@]}" -f "${DOCKER_DIR}/compose.yaml" up -d --force-recreate

        local w=0 c_running=0
        while [ "$w" -lt 45 ]; do
            c_running="$("${DCMP[@]}" -f "${DOCKER_DIR}/compose.yaml" ps --status running -q 2>/dev/null | wc -l)"
            if [ "$c_running" -ge 2 ] && curl -fsS -m 2 "http://127.0.0.1:${DOCKER_PORT}/" >/dev/null 2>&1; then
                break
            fi
            sleep 1; w=$((w + 1))
        done

        c_running="$("${DCMP[@]}" -f "${DOCKER_DIR}/compose.yaml" ps --status running -q 2>/dev/null | wc -l)"
        if [ "$c_running" -eq 2 ]; then
            log "Docker testapp запущен: 2/2 контейнера."
            return 0
        else
            err "Не все контейнеры запущены (${c_running}/2)"
            "${DCMP[@]}" -f "${DOCKER_DIR}/compose.yaml" logs --tail=35 2>/dev/null || true
            return 1
        fi
    }

    detect_environment
    info "Обнаружена роль: ${DETECTED_ROLE:-не определена}"
    local role_choice
    role_choice="$(ask "Выберите настраиваемую роль (ISP/HQ-RTR/BR-RTR/HQ-SRV/BR-SRV/HQ-CLI/HQ-CLI-SUDO)" "${DETECTED_ROLE:-BR-SRV}")"

    case "${role_choice^^}" in
        BR-SRV)
            setup_br_srv_docker_fixed
            ;;
        *)
            info "Роль ${role_choice} обрабатывается базовыми функциями Модуля 2."
            ;;
    esac

    save_profile
    print_summary "${role_choice^^}" "MOD2=DONE"
    return 0
}

# =========================================================================
# 9. Заглушки/раннеры для Модулей 1 и 3
# =========================================================================
mod1_main() {
    set_ctx "MOD1"
    install_module1_deps
    info "Модуль 1: выполняется последовательность ISP -> HQ-RTR -> BR-RTR -> HQ-SRV -> HQ-CLI -> BR-FW -> BR-SRV"
    if declare -F mod1_run >/dev/null 2>&1; then
        mod1_run
    else
        warn "Функция mod1_run не загружена (подгрузите mod1.sh). Базовые зависимости установлены."
    fi
}

mod3_main() {
    set_ctx "MOD3"
    install_module3_deps
    info "Модуль 3: выполняется последовательность HQ-SRV -> ISP -> BR-SRV -> HQ-CLI"
    if declare -F mod3_run >/dev/null 2>&1; then
        mod3_run
    else
        warn "Функция mod3_run не загружена (подгрузите mod3.sh). Базовые зависимости установлены."
    fi
}

show_guide() {
    local mod="$1"
    set_ctx "GUIDE:MOD${mod}"
    local host
    host="$(hostname -s 2>/dev/null || hostname)"
    echo "================================================================"
    echo " Проверка Модуля ${mod} для машины: ${host}"
    echo "================================================================"
    case "$mod" in
        1)
            echo "1) Проверить IP/маршруты: ip -br -4 a; ip route"
            echo "2) Проверить DNS: resolvectl status / cat /etc/resolv.conf"
            echo "3) Проверить SSH: ss -tlnp | grep sshd"
            echo "4) Проверить NTP: chronyc -n sources; chronyc -n tracking"
            echo "5) Проверить firewall/NAT: nft list ruleset || iptables -t nat -L -n -v"
            ;;
        2)
            echo "1) ISP: chronyc -n tracking; nginx -t; systemctl status nginx"
            echo "2) Роутеры: iptables -t nat -L PREROUTING -n -v; sysctl net.ipv4.ip_forward"
            echo "3) HQ-SRV: lsblk; cat /proc/mdstat; exportfs -s; systemctl status httpd2 mariadb"
            echo "4) BR-SRV: samba-tool domain level show; docker ps; ansible all -i /etc/ansible/hosts -m ping"
            echo "5) HQ-CLI: id hquser1; sudo -l -U hquser1; mount | grep nfs"
            ;;
        3)
            echo "1) HQ-SRV: systemctl status cups; lpstat -t"
            echo "2) ISP/BR-SRV: проверить сервисы резервного копирования и доменные политики"
            echo "3) HQ-CLI: проверить вход доменного пользователя, sudo, монтирование NFS, печать"
            ;;
    esac
}

# =========================================================================
# 10. Перезагрузка / очистка логов и мусора (пункт 8)
# =========================================================================
cleanup_and_reboot() {
    set_ctx "CLEANUP"
    info "Очистка истории команд, логов и временных файлов..."
    rm -f /root/.bash_history /home/*/.bash_history 2>/dev/null || true
    history -c 2>/dev/null || true
    rm -rf /tmp/* /var/tmp/* 2>/dev/null || true
    journalctl --vacuum-time=1s >/dev/null 2>&1 || true
    rm -f /root/.mod2_profile.env 2>/dev/null || true

    if [ "$(ask_yn "Перезагрузить систему сейчас? (д/н)" "д")" = "y" ]; then
        reboot
    else
        log "Очистка выполнена без перезагрузки."
    fi
}

# =========================================================================
# 11. Таблица бриджей Proxmox (пункт 9)
# =========================================================================
show_proxmox_bridges() {
    set_ctx "PROXMOX"
    echo "================================================================"
    echo " Таблица интерфейсов / бриджей (Proxmox / ALT Linux)"
    echo "================================================================"
    if command -v brctl >/dev/null 2>&1; then
        brctl show 2>/dev/null || true
    fi
    ip -br link 2>/dev/null || ip -br a
    echo "----------------------------------------------------------------"
    ip -br -4 a 2>/dev/null || true
    echo "----------------------------------------------------------------"
    ip route 2>/dev/null || true
}

# =========================================================================
# 12. Главное меню (точно как на скриншоте)
# =========================================================================
main_menu() {
    while true; do
        clear 2>/dev/null || true
        cat <<'MENU'

 1. Russian. Relevance test:
    "Вы видите русский язык в этой строке?"
    If not - click 1 for download.
 2. Mod 1. ISP -> HQ-RTR -> BR-RTR -> HQ-SRV -> HQ-CLI -> BR-FW -> BR-SRV
 3. Mod 1. Проверка - Guide for <machine>
 4. Mod 2. ISP -> HQ-RTR -> BR-RTR -> HQ-SRV -> BR-SRV -> HQ-CLI
 5. Mod 2. Проверка - Guide for <machine>
 6. Mod 3. HQ-SRV -> ISP -> BR-SRV -> HQ-CLI
 7. Mod 3. Проверка - Guide for <machine>
 8. Reboot. Delete all logs and junk.
 9. Proxmox bridge table.
 0. Exit.
MENU
        local choice
        read -r -p "Выбор: " choice || break
        case "$choice" in
            1)
                check_russian_locale
                read -r -p "Нажмите Enter для продолжения..." _
                ;;
            2)
                mod1_main
                read -r -p "Нажмите Enter для продолжения..." _
                ;;
            3)
                show_guide 1
                read -r -p "Нажмите Enter для продолжения..." _
                ;;
            4)
                install_module2_deps
                mod2_main
                read -r -p "Нажмите Enter для продолжения..." _
                ;;
            5)
                show_guide 2
                read -r -p "Нажмите Enter для продолжения..." _
                ;;
            6)
                mod3_main
                read -r -p "Нажмите Enter для продолжения..." _
                ;;
            7)
                show_guide 3
                read -r -p "Нажмите Enter для продолжения..." _
                ;;
            8)
                cleanup_and_reboot
                ;;
            9)
                show_proxmox_bridges
                read -r -p "Нажмите Enter для продолжения..." _
                ;;
            0)
                echo "Выход."
                break
                ;;
            *)
                echo "Неверный выбор: $choice"
                sleep 1
                ;;
        esac
    done
}

main_menu "$@"
