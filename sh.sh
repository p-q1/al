#!/bin/bash
# launcher.sh — Меню модулей 1-3 для ALT Linux
# Запуск: source <(curl -sL <URL>)
#
# Скрипт сам устанавливает русскую локаль ДО показа русского текста.
# Если локаль не установилась — форсирует UTF-8, чтобы кириллица отображалась.

# =========================================================================
# ЗАЩИТА ОТ ПРЯМОГО ЗАПУСКА
# (сообщение на английском — локаль ещё не проверена)
# =========================================================================
if [ -n "${BASH_VERSION:-}" ] && [ "${BASH_SOURCE[0]:-}" = "$0" ]; then
    echo "Error: this script must be SOURCED, not executed."
    echo "Use: source <(curl -sL <URL>)"
    return 1 2>/dev/null || exit 1
fi

# =========================================================================
# ПРОВЕРКА ROOT
# =========================================================================
if [ "${EUID:-$(id -u)}" -ne 0 ]; then
    echo "Error: root privileges required."
    echo "Run: sudo -i"
    return 1
fi

# =========================================================================
# ПРОВЕРКА CURL
# =========================================================================
if ! command -v curl >/dev/null 2>&1; then
    echo "Error: curl is not installed."
    echo "Run: apt-get update && apt-get install -y curl"
    return 1
fi

# =========================================================================
# BOOTSTRAP: УСТАНОВКА РУССКОЙ ЛОКАЛИ
# (выполняется ДО любого русского текста)
# =========================================================================
bootstrap_russian_locale() {
    # Уже установлена?
    if locale -a 2>/dev/null | grep -qi '^ru_RU'; then
        return 0
    fi

    echo "[*] Installing Russian locale (this may take a moment)..."
    apt-get update -y >/dev/null 2>&1 || true

    # Пакеты локалей в ALT Linux
    apt-get install -y glibc-locales 2>/dev/null || \
        apt-get install -y glibc-locales-i18n 2>/dev/null || true

    # Генерация через localedef
    if [ -f /usr/share/i18n/SUPPORTED ] && \
       grep -q 'ru_RU\.UTF-8' /usr/share/i18n/SUPPORTED 2>/dev/null; then
        localedef -c -i ru_RU -f UTF-8 ru_RU.UTF-8 2>/dev/null || true
    fi

    # Альтернативные способы генерации
    if command -v locale-gen >/dev/null 2>&1; then
        locale-gen ru_RU.UTF-8 2>/dev/null || true
    fi
    if command -v control >/dev/null 2>&1; then
        control locale ru_RU.UTF-8 2>/dev/null || true
    fi

    # Проверка результата
    if locale -a 2>/dev/null | grep -qi '^ru_RU'; then
        echo "[+] Russian locale installed successfully."
        return 0
    fi

    echo "[!] WARNING: Russian locale could not be installed."
    echo "[!] Continuing in UTF-8 mode; Cyrillic should still display."
    return 1
}

# =========================================================================
# УСТАНОВКА ЛОКАЛИ + ФОЛБЭК
# =========================================================================
if bootstrap_russian_locale; then
    export LANG=ru_RU.UTF-8
    export LC_ALL=ru_RU.UTF-8
else
    # Фолбэк: хотя бы UTF-8, чтобы кириллица корректно отображалась
    if locale -a 2>/dev/null | grep -qiE '^en_US\.utf-?8$|^C\.utf-?8$'; then
        export LANG=en_US.UTF-8
    else
        export LANG=C.UTF-8
    fi
fi

# =========================================================================
# TUI: ТАБЛИЦА МОСТОВ PROXMOX
# (без указания подсетей — у каждого стенда свои)
# =========================================================================
show_bridge_table() {
    printf '\n\033[1;36m'
    cat <<'EOF'
╔════╦═══════════════════════╦══════════════════════════════════════╗
║ №  ║ Мост (Proxmox)        ║ Кого подключаем (net0, net1 и т.д.)  ║
╠════╬═══════════════════════╬══════════════════════════════════════╣
║ 1  ║ vmbr0 (NAT/Bridge)    ║ ISP (net0)                           ║
║ 2  ║ vmbr1                 ║ ISP (net1), HQ-RTR (net0)            ║
║ 3  ║ vmbr2                 ║ ISP (net2), BR-RTR (net0)            ║
║ 4  ║ vmbr3                 ║ HQ-RTR (net1/ens20), HQ-SRV (net0)   ║
║ 5  ║ vmbr4                 ║ HQ-RTR (net2/ens21), HQ-CLI (net0)   ║
║ 6  ║ vmbr5                 ║ BR-RTR (net1/ens20), BR-FW (net0)    ║
║ 7  ║ vmbr6                 ║ BR-FW (net1/ens20), BR-SRV (net0)    ║
╚════╩═══════════════════════╩══════════════════════════════════════════╝
EOF
    printf '\033[0m\n'
    echo "  ВАЖНО: подсети (IP-адреса) у каждого стенда свои — настраиваются вручную."
    echo "  Эта таблица показывает только структуру связей (кто к какому мосту подключён)."
    echo ""
}

# =========================================================================
# TUI: КРАТКИЙ ГАЙД ПО ТЕСТИРОВАНИЮ
# (без конкретных IP — только плейсхолдеры)
# =========================================================================
show_testing_guide() {
    printf '\n\033[1;33m'
    cat <<'EOF'
╔══════════════════════════════════════════════════════════════════════╗
║                    КРАТКИЙ ГАЙД ПО ТЕСТИРОВАНИЮ                      ║
╚══════════════════════════════════════════════════════════════════════╝
EOF
    printf '\033[0m\n'
    cat <<'EOF'
Задание 1 (Сеть и маршрутизация):
  • На ISP:     ip a ; ping <HQ_RTR_EXT_IP> ; ping <BR_RTR_EXT_IP>
  • На HQ-RTR:  ip r ; ping <ISP_IP> ; ping <HQ_SRV_IP>
  • На BR-RTR:  ip r ; ping <ISP_IP> ; ping <BR_SRV_IP>

Задание 2 (RAID + NFS на HQ-SRV):
  • HQ-SRV:     mdadm --detail /dev/md0 ; df -h /raid ; exportfs -s
  • HQ-CLI:     showmount -e <HQ_SRV_IP> ; mount | grep nfs

Задание 3 (Samba DC + пользователи + sudo):
  • BR-SRV:     samba-tool domain level show
                samba-tool group listmembers hq
  • HQ-CLI:     wbinfo -u   (или  getent passwd hquser1)
                id hquser1
                sudo -l -U hquser1

Задание 4 (Chrony):
  • Все узлы:   chronyc -n sources ; chronyc -n tracking
                (Leap status должен быть "Normal")

Задание 5 (SSH и Ansible):
  • BR-SRV:     cd /etc/ansible && ansible all -m ping
                ansible all -m command -a 'uptime'

Задание 6 (Docker):
  • BR-SRV:     docker ps
                curl http://127.0.0.1:<DOCKER_PORT>

Задание 7 (Веб-приложение):
  • HQ-SRV:     curl http://127.0.0.1:<WEB_PORT>
  • ISP:        curl -u <PROXY_USER>:<PROXY_PASS> http://web.<DOMAIN>

EOF
}

# =========================================================================
# УСТАНОВКА ЗАВИСИМОСТЕЙ ДЛЯ ВЫБРАННОГО МОДУЛЯ
# =========================================================================
install_deps_for_module() {
    local module_num="$1"

    echo ""
    echo "[*] Установка зависимостей для Модуля ${module_num}..."
    apt-get update -y >/dev/null 2>&1 || true

    case "$module_num" in
        1)
            apt-get install -y iproute2 iptables bind bind-utils dhcp-server frr \
                openssh-server sudo systemd-timesyncd iputils procps openvswitch curl
            ;;
        2)
            apt-get install -y sshpass chrony nginx openssl iptables mdadm \
                nfs-server nfs-utils nfs-clients rpcbind apache2 apache2-mod_php8.3 \
                php8.3-mysqlnd-mysqli mariadb-server task-samba-dc ansible \
                docker-engine docker-compose-v2 task-auth-ad-sssd

            # Для HQ-CLI — браузер
            if [ "$(hostname -s 2>/dev/null || hostname)" = "hq-cli" ]; then
                apt-get install -y yandex-browser-stable 2>/dev/null || \
                    apt-get install -y yandex-browser 2>/dev/null || true
            fi
            ;;
        3)
            apt-get install -y task-samba-dc task-auth-ad-sssd samba-winbind \
                samba-winbind-clients mdadm e2fsprogs nfs-server nfs-utils nfs-clients \
                rpcbind chrony ansible openssh-clients sshpass docker-engine \
                docker-compose-v2 apache2 mariadb-server apache2-mod_php8.3 \
                php8.3-mysqlnd-mysqli yandex-browser-stable 2>/dev/null || \
                apt-get install -y yandex-browser 2>/dev/null || true
            ;;
    esac

    echo "[+] Готово."
}

# =========================================================================
# ГЛАВНОЕ МЕНЮ
# =========================================================================
launcher_menu() {
    local choice=""

    while true; do
        printf '\n\033[1;37m'
        cat <<'EOF'
╔══════════════════════════════════════════════╗
║           ГЛАВНОЕ МЕНЮ (МОДУЛИ 1-3)          ║
╠══════════════════════════════════════════════╣
║  1 - Модуль 1 (Сеть, маршрутизация)          ║
║  2 - Модуль 2 (AD, RAID, NFS, Web, Docker)   ║
║  3 - Модуль 3 (Интеграция и сервисы)         ║
╠══════════════════════════════════════════════╣
║  8 - Таблица мостов Proxmox                  ║
║  9 - Гайд по тестированию                    ║
║  0 - Выход                                   ║
╚══════════════════════════════════════════════╝
EOF
        printf '\033[0m'
        printf "Выбор: "
        read -r choice || return 1

        case "$choice" in
            1|2|3) break ;;
            8) show_bridge_table; continue ;;
            9) show_testing_guide; continue ;;
            0) return 0 ;;
            *) echo "Неверный ввод. Введите 1, 2, 3, 8, 9 или 0." ;;
        esac
    done

    install_deps_for_module "$choice"

    # Запуск выбранного модуля
    if [ -n "${BASH_VERSION:-}" ]; then
        case "$choice" in
            1) source <(curl -sL clck.ru/3X7bsN) ;;
            2) source <(curl -sL clck.ru/3X9Hae) ;;
            3) source <(curl -sL clck.ru/3XPtw2) ;;
        esac
    else
        case "$choice" in
            1) bash -c 'source <(curl -sL clck.ru/3X7bsN)' ;;
            2) bash -c 'source <(curl -sL clck.ru/3X9Hae)' ;;
            3) bash -c 'source <(curl -sL clck.ru/3XPtw2)' ;;
        esac
    fi
}

launcher_menu "$@"
