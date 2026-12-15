#!/bin/bash
# ==============================================================================
# ГЛАВНЫЙ ЛАУНЧЕР СТЕНДА ALT SERVER 11.1 (sh.sh)
# Адаптивное меню (0-8), выбор машины (1-7), русская локаль, факт-чекинг и history
# ==============================================================================

if [ "$(id -u)" -ne 0 ]; then
    echo "[ОШИБКА] Запустите скрипт от имени пользователя root."
    return 1 2>/dev/null || exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Удаление символов возврата каретки CRLF (\r) во всех скриптах каталога
for f in "$SCRIPT_DIR"/*.sh; do
    [ -f "$f" ] && sed -i 's/\r$//' "$f" 2>/dev/null
done

# Базовые интерактивные функции (экспортируются для модулей t.sh, k.sh, f.sh)
ask() {
    local prompt="$1"
    local default="$2"
    local var_name="$3"
    local answer=""
    if [ -n "$default" ]; then
        read -r -p "[ВОПРОС] ${prompt} [${default}]: " answer </dev/tty
        answer="${answer:-$default}"
    else
        read -r -p "[ВОПРОС] ${prompt}: " answer </dev/tty
    fi
    printf -v "$var_name" '%s' "$answer"
}

ask_yn() {
    local prompt="$1"
    local default="${2:-y}"
    local answer=""
    local hint="Y/n"
    [ "$default" = "n" ] && hint="y/N"
    while true; do
        read -r -p "[ВОПРОС] ${prompt} (${hint}): " answer </dev/tty
        answer="${answer:-$default}"
        case "$answer" in
            [YyДд]*) return 0 ;;
            [NnНн]*) return 1 ;;
            *) echo "[ВНИМАНИЕ] Введите y (да) или n (нет)." ;;
        esac
    done
}

export -f ask ask_yn

# Установка и мгновенная активация русской локали + шрифта TTY без перезагрузки
setup_ru_locale() {
    echo "[ИНФО] Настройка русской локали ru_RU.UTF-8 и кириллического шрифта TTY..."
    if ! locale -a 2>/dev/null | grep -qiE '^ru_RU\.(utf8|UTF-8)$'; then
        if command -v apt-get >/dev/null 2>&1; then
            apt-get update -y >/dev/null 2>&1
            apt-get install -y glibc-locales console-vt-tools >/dev/null 2>&1
        fi
        if ! locale -a 2>/dev/null | grep -qiE '^ru_RU\.(utf8|UTF-8)$'; then
            localedef -c -i ru_RU -f UTF-8 ru_RU.UTF-8 >/dev/null 2>&1
        fi
    fi

    mkdir -p /etc/sysconfig
    cat << 'EOF' > /etc/locale.conf
LANG=ru_RU.UTF-8
LC_ALL=ru_RU.UTF-8
EOF
    cat << 'EOF' > /etc/sysconfig/i18n
LANG=ru_RU.UTF-8
SUPPORTED=ru_RU.UTF-8:ru_RU:ru:en_US.UTF-8:en_US:en
SYSFONT=UniCyr_8x16
EOF

    export LANG=ru_RU.UTF-8
    export LC_ALL=ru_RU.UTF-8
    export LC_MESSAGES=ru_RU.UTF-8

    if command -v setfont >/dev/null 2>&1; then
        setfont UniCyr_8x16 2>/dev/null || setfont cyr-sun16 2>/dev/null || true
    fi
    echo "[OK] Русская локаль ru_RU.UTF-8 активна в текущей сессии без перезагрузки."
}

# Подключение автоматической подгрузки history в .bashrc
setup_history_sync() {
    for rc in /root/.bashrc /home/sshuser/.bashrc; do
        if [ -f "$rc" ] && ! grep -q "PROMPT_COMMAND=.*history -n" "$rc"; then
            cat << 'EOF' >> "$rc"

# Синхронизация истории команд стенда
export HISTSIZE=2000
export HISTFILESIZE=4000
export HISTCONTROL=ignoredups
shopt -s histappend 2>/dev/null
PROMPT_COMMAND="history -n; ${PROMPT_COMMAND}"
EOF
        fi
    done
    [ -f /home/sshuser/.bashrc ] && chown sshuser:sshuser /home/sshuser/.bashrc 2>/dev/null || true
}

# Автоопределение предполагаемой роли узла (для подсказки по умолчанию)
guess_node() {
    local hn
    hn="$(hostname -s 2>/dev/null | tr '[:lower:]' '[:upper:]')"
    case "$hn" in
        ISP|HQ-RTR|BR-RTR|BR-FW|HQ-SRV|BR-SRV|HQ-CLI) echo "$hn"; return ;;
    esac
    local ips
    ips="$(ip -4 -o addr show 2>/dev/null | awk '{print $4}')"
    if echo "$ips" | grep -q "172.16.1.1/"; then echo "ISP"
    elif echo "$ips" | grep -q "172.16.1.2/"; then echo "HQ-RTR"
    elif echo "$ips" | grep -q "172.16.2.2/"; then echo "BR-RTR"
    elif echo "$ips" | grep -q "10.0.0.2/"; then echo "BR-FW"
    elif echo "$ips" | grep -q "192.168.100.2/"; then echo "HQ-SRV"
    elif echo "$ips" | grep -q "192.168.10.2/"; then echo "BR-SRV"
    elif echo "$ips" | grep -q "192.168.200."; then echo "HQ-CLI"
    else echo "HQ-SRV"
    fi
}

# Факт-чекинг всех служб выбранного узла
run_node_factcheck() {
    local node="$1"
    echo "+==================================================================+"
    echo "| ФАКТ-ЧЕКИНГ И ДИАГНОСТИКА УЗЛА: $node"
    echo "+==================================================================+"
    echo "[ИНФО] Hostname: $(hostname -f 2>/dev/null || hostname)"
    echo "[ИНФО] Локаль: $(locale | grep LANG=)"
    echo "[ИНФО] Часовой пояс: $(timedatectl 2>/dev/null | awk -F': ' '/Time zone/{print $2}')"
    echo "[ИНФО] Сетевые интерфейсы:"
    ip -4 -br addr show | awk '{printf "  - %-14s %-10s %s\n", $1, $2, $3}'

    case "$node" in
        ISP)
            echo "[ПРОВЕРКА] IP Forward: $(cat /proc/sys/net/ipv4/ip_forward)"
            iptables -t nat -L POSTROUTING -n -v 2>/dev/null | grep -q MASQUERADE && echo "[OK] NAT MASQUERADE активен" || echo "[ОШИБКА] NAT MASQUERADE отсутствует"
            ;;
        HQ-RTR|BR-RTR)
            ip -br addr show gre1 2>/dev/null && echo "[OK] Туннель gre1 поднят" || echo "[ВНИМАНИЕ] Туннель gre1 не найден"
            systemctl is-active --quiet frr && echo "[OK] Маршрутизация FRR (OSPF) активна" || echo "[ОШИБКА] FRR не запущен"
            systemctl is-active --quiet chronyd && echo "[OK] NTP-сервер Chrony активен" || echo "[ВНИМАНИЕ] Chrony не запущен"
            [ "$node" = "HQ-RTR" ] && { systemctl is-active --quiet dhcpd && echo "[OK] DHCP-сервер активен" || echo "[ВНИМАНИЕ] DHCP-сервер не запущен"; }
            ;;
        BR-FW)
            echo "[ПРОВЕРКА] IP Forward: $(cat /proc/sys/net/ipv4/ip_forward)"
            iptables -L -n | head -n 15
            ;;
        BR-SRV)
            systemctl is-active --quiet samba && echo "[OK] Контроллер домена Samba AD DC работает" || echo "[ОШИБКА] Samba AD DC не запущен"
            samba-tool user list 2>/dev/null | tr '\n' ' ' && echo ""
            systemctl is-active --quiet fail2ban && echo "[OK] Fail2ban активен" || echo "[ВНИМАНИЕ] Fail2ban не запущен"
            ;;
        HQ-SRV)
            systemctl is-active --quiet bind && echo "[OK] DNS BIND9 работает" || echo "[ОШИБКА] BIND9 не работает"
            [ -b /dev/md0 ] && echo "[OK] RAID0 /dev/md0 собран" || echo "[ВНИМАНИЕ] RAID0 /dev/md0 не найден"
            systemctl is-active --quiet nfs-server && echo "[OK] NFS-сервер работает" || echo "[ВНИМАНИЕ] NFS не запущен"
            systemctl is-active --quiet docker && echo "[OK] Docker работает" || echo "[ОШИБКА] Docker не запущен"
            docker ps --format "  Контейнер: {{.Names}} ({{.Status}}) -> {{.Ports}}" 2>/dev/null
            systemctl is-active --quiet httpd2 && echo "[OK] Веб-сервер Apache2 работает" || echo "[ВНИМАНИЕ] Apache2 не запущен"
            systemctl is-active --quiet mariadb && echo "[OK] СУБД MariaDB работает" || echo "[ВНИМАНИЕ] MariaDB не запущена"
            systemctl is-active --quiet cups && echo "[OK] Сервер печати CUPS работает" || echo "[ВНИМАНИЕ] CUPS не запущен"
            systemctl is-active --quiet atop && echo "[OK] Мониторинг atop работает" || echo "[ВНИМАНИЕ] atop не запущен"
            systemctl is-active --quiet fail2ban && echo "[OK] Fail2ban работает" || echo "[ВНИМАНИЕ] Fail2ban не запущен"
            ss -tulpn | grep -q ":9877" && echo "[OK] Кибер Бэкап (порт 9877) работает" || echo "[ВНИМАНИЕ] Порт 9877 Кибер Бэкапа не слушается"
            ;;
        HQ-CLI)
            mountpoint -q /mnt/nfs && echo "[OK] NFS примонтирован в /mnt/nfs" || echo "[ВНИМАНИЕ] /mnt/nfs не примонтирован"
            [ -d /backup ] && echo "[OK] Каталог /backup готов" || echo "[ВНИМАНИЕ] /backup отсутствует"
            systemctl is-active --quiet fail2ban && echo "[OK] Fail2ban работает" || echo "[ВНИМАНИЕ] Fail2ban не запущен"
            ;;
    esac
    echo "+==================================================================+"
}

# Санитарная очистка следов запуска скриптов с сохранением полезной истории команд
flush_clean_history() {
    echo "[ИНФО] Очистка временных файлов и удаление следов запуска скриптов из history..."
    for hf in /root/.bash_history /home/sshuser/.bash_history; do
        if [ -f "$hf" ]; then
            sed -i -E '/(\/sh\.sh|\/t\.sh|\/k\.sh|\/f\.sh|source .*sh\.sh|bash .*\.sh|chmod \+x .*\.sh)/d' "$hf"
        fi
    done
    rm -rf /tmp/cb_install /tmp/cb_agent /tmp/cb_cookies.txt /tmp/iso_extract_* 2>/dev/null
    history -c
    history -r /root/.bash_history 2>/dev/null
    echo "[OK] Следы запуска скриптов удалены, рабочие команды в history сохранены."
}

if ask_yn "Настроить и активировать русский язык (ru_RU.UTF-8) без перезагрузки?" "y"; then
    setup_ru_locale
fi
setup_history_sync

DETECTED="$(guess_node)"
echo "+------------------------------------------------------------------+"
echo "| ВЫБОР РОЛИ ТЕКУЩЕЙ ВИРТУАЛЬНОЙ МАШИНЫ (Автоопределено: $DETECTED)"
echo "+------------------------------------------------------------------+"
echo "| 1) ISP     - Провайдер (172.16.1.1 / 172.16.2.1 / 10.0.0.1)"
echo "| 2) HQ-RTR  - Маршрутизатор главного офиса HQ"
echo "| 3) BR-RTR  - Маршрутизатор филиала BR"
echo "| 4) BR-FW   - Межсетевой экран филиала BR"
echo "| 5) HQ-SRV  - Сервер главного офиса HQ"
echo "| 6) BR-SRV  - Контроллер домена Samba AD филиала BR"
echo "| 7) HQ-CLI  - Клиентская рабочая станция главного офиса HQ"
echo "+------------------------------------------------------------------+"

DEFAULT_NUM="5"
case "$DETECTED" in
    ISP) DEFAULT_NUM="1" ;;
    HQ-RTR) DEFAULT_NUM="2" ;;
    BR-RTR) DEFAULT_NUM="3" ;;
    BR-FW) DEFAULT_NUM="4" ;;
    HQ-SRV) DEFAULT_NUM="5" ;;
    BR-SRV) DEFAULT_NUM="6" ;;
    HQ-CLI) DEFAULT_NUM="7" ;;
esac

ask "Выберите номер текущей машины [1-7]" "$DEFAULT_NUM" NODE_NUM
case "$NODE_NUM" in
    1) TARGET_NODE="ISP" ;;
    2) TARGET_NODE="HQ-RTR" ;;
    3) TARGET_NODE="BR-RTR" ;;
    4) TARGET_NODE="BR-FW" ;;
    5) TARGET_NODE="HQ-SRV" ;;
    6) TARGET_NODE="BR-SRV" ;;
    7) TARGET_NODE="HQ-CLI" ;;
    *) echo "[ОШИБКА] Неверный номер машины."; return 1 2>/dev/null || exit 1 ;;
esac

export TARGET_NODE

while true; do
    echo ""
    echo "+==================================================================+"
    echo "| МЕНЮ УПРАВЛЕНИЯ СТЕНДОМ ALT SERVER 11.1 | УЗЕЛ: $TARGET_NODE"
    echo "+==================================================================+"
    echo "| 1) Запустить Модуль 1 (t.sh) - Сеть, VLAN, GRE, OSPF, DHCP, SSH"
    echo "| 2) Запустить Модуль 2 (k.sh) - Samba AD, RAID0, NFS, Docker, Web, Ansible"
    echo "| 3) Запустить Модуль 3 (f.sh) - УЦ, CUPS, atop, Fail2ban, Кибер Бэкап"
    echo "| 4) Выполнить ВСЕ модули последовательно (1 -> 2 -> 3)"
    echo "| 5) Запустить полную проверку Модуля 3 (check_mod3_all)"
    echo "| 6) Выполнить общий факт-чекинг всех служб узла $TARGET_NODE"
    echo "| 7) Повторно применить русскую локаль (ru_RU.UTF-8)"
    echo "| 8) Очистить временные файлы и следы скриптов из history"
    echo "| 0) Выход в терминал"
    echo "+==================================================================+"
    ask "Выберите пункт меню [0-8]" "1" MENU_CHOICE

    case "$MENU_CHOICE" in
        1)
            bash "$SCRIPT_DIR/t.sh" "$TARGET_NODE"
            history -r /root/.bash_history 2>/dev/null
            ;;
        2)
            bash "$SCRIPT_DIR/k.sh" "$TARGET_NODE"
            history -r /root/.bash_history 2>/dev/null
            ;;
        3)
            bash "$SCRIPT_DIR/f.sh" "$TARGET_NODE"
            history -r /root/.bash_history 2>/dev/null
            ;;
        4)
            bash "$SCRIPT_DIR/t.sh" "$TARGET_NODE"
            bash "$SCRIPT_DIR/k.sh" "$TARGET_NODE"
            bash "$SCRIPT_DIR/f.sh" "$TARGET_NODE"
            history -r /root/.bash_history 2>/dev/null
            ;;
        5)
            bash "$SCRIPT_DIR/f.sh" "$TARGET_NODE" "--check-only"
            ;;
        6)
            run_node_factcheck "$TARGET_NODE"
            ;;
        7)
            setup_ru_locale
            ;;
        8)
            flush_clean_history
            ;;
        0)
            history -r /root/.bash_history 2>/dev/null
            echo "[OK] Работа лаунчера завершена. Проверьте историю команд клавишей ВВЕРХ."
            break
            ;;
        *)
            echo "[ВНИМАНИЕ] Введите число от 0 до 8."
            ;;
    esac
done
