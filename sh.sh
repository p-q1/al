#!/bin/bash
# sh.sh — Главное меню управления стендом (ALT Linux)
# Запуск: source <(curl -sL clck.ru/3XVg8m)  или  bash sh.sh
# Модули настраиваются внешними скриптами по ссылкам.

export LANG="${LANG:-ru_RU.UTF-8}"
export LC_ALL="${LC_ALL:-ru_RU.UTF-8}"

# =========================================================================
# Ссылки на скрипты модулей
# =========================================================================
readonly MOD1_URL="clck.ru/3X7bsN"
readonly MOD2_URL="clck.ru/3X9Hae"
readonly MOD3_URL="clck.ru/3XPtw2"

# =========================================================================
# Логирование
# =========================================================================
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
# Загрузка и выполнение внешнего скрипта модуля
# =========================================================================
run_external_module() {
    local url="$1" mod_name="$2"
    set_ctx "MOD:${mod_name}"

    info "Загрузка скрипта Модуля ${mod_name}..."
    local tmp_script
    tmp_script="$(mktemp "/tmp/mod${mod_name}_XXXXXX.sh")"

    if ! curl -fsSL "$url" -o "$tmp_script"; then
        err "Не удалось загрузить скрипт по ссылке: $url"
        rm -f "$tmp_script"
        return 1
    fi

    if [ ! -s "$tmp_script" ]; then
        err "Загруженный скрипт пуст: $url"
        rm -f "$tmp_script"
        return 1
    fi

    info "Скрипт Модуля ${mod_name} загружен ($(wc -l < "$tmp_script") строк). Запуск..."
    # Выполняем в текущем shell, чтобы скрипт мог использовать функции/переменные
    # shellcheck disable=SC1090
    if source "$tmp_script"; then
        log "Модуль ${mod_name} завершил работу."
    else
        err "Скрипт Модуля ${mod_name} завершился с ошибкой."
    fi

    rm -f "$tmp_script"
    return 0
}

# =========================================================================
# Проверка русского языка (пункт 1 меню)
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
# Справочник (Guide) по модулям
# =========================================================================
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
# Очистка и перезагрузка (пункт 8)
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
# Таблица бриджей Proxmox (пункт 9)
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
# Главное меню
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
                run_external_module "$MOD1_URL" "1"
                read -r -p "Нажмите Enter для продолжения..." _
                ;;
            3)
                show_guide 1
                read -r -p "Нажмите Enter для продолжения..." _
                ;;
            4)
                run_external_module "$MOD2_URL" "2"
                read -r -p "Нажмите Enter для продолжения..." _
                ;;
            5)
                show_guide 2
                read -r -p "Нажмите Enter для продолжения..." _
                ;;
            6)
                run_external_module "$MOD3_URL" "3"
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
