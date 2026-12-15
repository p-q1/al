#!/bin/bash
# ==============================================================================
# Главный лаунчер автоматизации стенда Alt Server 11.1 (Домен: au-team.irpo)
# Файл: sh.sh (управляет запуском t.sh, k.sh, f.sh, локалью и историей команд)
# ==============================================================================

# Защита от запуска не из-под root
if [ "$(id -u)" -ne 0 ]; then
    echo "[ОШИБКА] Запустите скрипт от имени пользователя root (su - или sudo -i)."
    return 1 2>/dev/null || exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Автоисправление CRLF (\r) во всех скриптах каталога, чтобы не было ошибок и знаков '?'
for s in "$SCRIPT_DIR"/*.sh; do
    [ -f "$s" ] && sed -i 's/\r$//' "$s" 2>/dev/null
done

# Настройка русской локали и шрифта консоли без перезагрузки
setup_ru_locale() {
    echo "[ИНФО] Проверка и настройка русской локали ru_RU.UTF-8..."
    if ! locale -a 2>/dev/null | grep -qiE '^ru_RU\.(utf8|UTF-8)$'; then
        if command -v apt-get >/dev/null 2>&1; then
            apt-get update -y >/dev/null 2>&1
            apt-get install -y glibc-locales >/dev/null 2>&1
        fi
        # Офлайн-генерация локали, если пакет не установился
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

    # Загрузка кириллического шрифта для TTY, чтобы русский текст не превращался в '?'
    if command -v setfont >/dev/null 2>&1; then
        setfont UniCyr_8x16 2>/dev/null || setfont cyr-sun16 2>/dev/null || true
    fi
    echo "[OK] Русская локаль и кодировка UTF-8 активированы без перезагрузки."
}

# Настройка мгновенной синхронизации history для root и sshuser
configure_shell_history_hook() {
    for rc_file in /root/.bashrc /home/sshuser/.bashrc; do
        if [ -f "$rc_file" ]; then
            if ! grep -q "HISTCONTROL=ignoredups" "$rc_file"; then
                cat << 'EOF' >> "$rc_file"

# Автосинхронизация истории команд стенда
export HISTSIZE=2000
export HISTFILESIZE=4000
export HISTCONTROL=ignoredups
shopt -s histappend 2>/dev/null
PROMPT_COMMAND="history -n; ${PROMPT_COMMAND}"
EOF
            fi
        fi
    done
    chown sshuser:sshuser /home/sshuser/.bashrc 2>/dev/null || true
}

# Автоопределение роли текущей виртуальной машины по имени или IP-адресу
detect_node_role() {
    local hn
    hn="$(hostname -s 2>/dev/null | tr '[:lower:]' '[:upper:]')"
    local ips
    ips="$(ip -4 -o addr show 2>/dev/null | awk '{print $4}')"

    case "$hn" in
        ISP) echo "ISP"; return ;;
        HQ-RTR) echo "HQ-RTR"; return ;;
        BR-RTR) echo "BR-RTR"; return ;;
        HQ-SRV) echo "HQ-SRV"; return ;;
        BR-SRV) echo "BR-SRV"; return ;;
        BR-FW) echo "BR-FW"; return ;;
        HQ-CLI) echo "HQ-CLI"; return ;;
    esac

    if echo "$ips" | grep -q "172.16.1.1/"; then echo "ISP"
    elif echo "$ips" | grep -q "172.16.1.2/"; then echo "HQ-RTR"
    elif echo "$ips" | grep -q "172.16.2.2/"; then echo "BR-RTR"
    elif echo "$ips" | grep -q "192.168.100.2/"; then echo "HQ-SRV"
    elif echo "$ips" | grep -q "192.168.10.2/"; then echo "BR-SRV"
    elif echo "$ips" | grep -q "10.0.0.2/"; then echo "BR-FW"
    elif echo "$ips" | grep -q "192.168.200."; then echo "HQ-CLI"
    else echo "UNKNOWN"
    fi
}

# Встроенный модуль самопроверки всех сервисов стенда
run_diagnostics() {
    local role="$1"
    echo "+------------------------------------------------------------------+"
    echo "| ДИАГНОСТИКА СТЕНДА (УЗЕЛ: $role | ДОМЕН: au-team.irpo)"
    echo "+------------------------------------------------------------------+"
    echo "[ИНФО] Имя хоста: $(hostname -f 2>/dev/null || hostname)"
    echo "[ИНФО] Текущая локаль: $(locale | grep LANG=)"
    echo "[ИНФО] Активные IPv4-адреса:"
    ip -4 -br addr show | awk '{printf "  - %-12s %-10s %s\n", $1, $2, $3}'

    case "$role" in
        ISP)
            echo "[ПРОВЕРКА] IP Forwarding: $(cat /proc/sys/net/ipv4/ip_forward)"
            iptables -t nat -L POSTROUTING -n -v 2>/dev/null | grep -q MASQUERADE && echo "[OK] NAT MASQUERADE активен" || echo "[ВНИМАНИЕ] NAT MASQUERADE не найден"
            ;;
        HQ-RTR|BR-RTR)
            echo "[ПРОВЕРКА] Туннель gre1: $(ip -br addr show gre1 2>/dev/null || echo 'не поднят')"
            systemctl is-active --quiet frr && echo "[OK] Служба маршрутизации FRR (OSPF) работает" || echo "[ОШИБКА] Служба FRR не запущена"
            systemctl is-active --quiet chronyd && echo "[OK] Служба времени Chrony работает" || echo "[ВНИМАНИЕ] Chrony не запущен"
            if [ "$role" = "HQ-RTR" ]; then
                systemctl is-active --quiet dhcpd && echo "[OK] DHCP-сервер (VLAN 200) работает" || echo "[ВНИМАНИЕ] DHCP-сервер не запущен"
            fi
            ;;
        BR-FW)
            echo "[ПРОВЕРКА] IP Forwarding: $(cat /proc/sys/net/ipv4/ip_forward)"
            nft list ruleset >/dev/null 2>&1 && echo "[OK] Набор правил nftables загружен" || echo "[ВНИМАНИЕ] Проверьте правила nftables/iptables"
            ;;
        BR-SRV)
            systemctl is-active --quiet samba && echo "[OK] Контроллер домена Samba AD DC работает" || echo "[ОШИБКА] Служба samba не запущена"
            samba-tool domain level show 2>/dev/null | head -n 4
            systemctl is-active --quiet fail2ban && echo "[OK] Fail2ban активен" || echo "[ВНИМАНИЕ] Fail2ban не запущен"
            ;;
        HQ-SRV)
            systemctl is-active --quiet bind && echo "[OK] DNS-сервер BIND9 работает" || echo "[ОШИБКА] BIND9 не запущен"
            [ -b /dev/md0 ] && echo "[OK] RAID0 массив /dev/md0 активен" || echo "[ВНИМАНИЕ] /dev/md0 не найден"
            systemctl is-active --quiet nfs-server && echo "[OK] NFS-сервер работает" || echo "[ВНИМАНИЕ] NFS-сервер не запущен"
            systemctl is-active --quiet docker && echo "[OK] Docker Engine работает" || echo "[ОШИБКА] Docker не запущен"
            docker ps --format "  Контейнер: {{.Names}} | Статус: {{.Status}} | Порты: {{.Ports}}" 2>/dev/null
            systemctl is-active --quiet atop && echo "[OK] Мониторинг atop (интервал 7 мин) работает" || echo "[ВНИМАНИЕ] atop не запущен"
            systemctl is-active --quiet fail2ban && echo "[OK] Fail2ban (порт 2027) работает" || echo "[ВНИМАНИЕ] Fail2ban не запущен"
            ss -tulpn | grep -q ":9877" && echo "[OK] Веб/API портал Кибер Бэкапа (9877) слушает порт" || echo "[ВНИМАНИЕ] Порт 9877 Кибер Бэкапа не активен"
            ;;
        HQ-CLI)
            mountpoint -q /mnt/nfs && echo "[OK] NFS-каталог /mnt/nfs примонтирован" || echo "[ВНИМАНИЕ] /mnt/nfs не примонтирован"
            [ -d /backup ] && echo "[OK] Каталог хранилища /backup существует ($(ls -1 /backup 2>/dev/null | wc -l) файлов)" || echo "[ВНИМАНИЕ] Каталог /backup отсутствует"
            systemctl is-active --quiet fail2ban && echo "[OK] Fail2ban активен" || echo "[ВНИМАНИЕ] Fail2ban не запущен"
            ;;
    esac
    echo "+------------------------------------------------------------------+"
}

# Очистка следов скриптов при сохранении целевой истории команд
clean_script_traces() {
    echo "[ИНФО] Очистка временных файлов и следов запуска скриптов..."
    for hf in /root/.bash_history /home/sshuser/.bash_history; do
        if [ -f "$hf" ]; then
            sed -i -E '/(\/sh\.sh|\/t\.sh|\/k\.sh|\/f\.sh|source .*sh\.sh|bash .*\.sh|chmod \+x .*\.sh)/d' "$hf"
        fi
    done
    rm -rf /tmp/iso_extract_* /var/tmp/setup_*.log 2>/dev/null
    history -c
    history -r /root/.bash_history 2>/dev/null
    echo "[OK] Следы запуска скриптов очищены, рабочая история команд сохранена."
}

setup_ru_locale
configure_shell_history_hook

CURRENT_ROLE="$(detect_node_role)"

if [ "$CURRENT_ROLE" = "UNKNOWN" ]; then
    echo "+------------------------------------------------------------------+"
    echo "| Не удалось автоматически определить узел по IP или hostname."
    echo "| Выберите роль текущей машины:"
    echo "|  1) ISP     (Провайдер: 172.16.1.1 / 172.16.2.1 / 10.0.0.1)"
    echo "|  2) HQ-RTR  (Маршрутизатор офиса HQ: 172.16.1.2, VLAN 100/200)"
    echo "|  3) BR-RTR  (Маршрутизатор филиала BR: 172.16.2.2, 192.168.10.1)"
    echo "|  4) BR-FW   (Межсетевой экран филиала: 10.0.0.2)"
    echo "|  5) HQ-SRV  (Главный сервер HQ: 192.168.100.2)"
    echo "|  6) BR-SRV  (Контроллер домена AD BR: 192.168.10.2)"
    echo "|  7) HQ-CLI  (Клиентская машина HQ: 192.168.200.x)"
    echo "+------------------------------------------------------------------+"
    read -r -p "Введите номер узла [1-7]: " node_choice
    case "$node_choice" in
        1) CURRENT_ROLE="ISP" ;;
        2) CURRENT_ROLE="HQ-RTR" ;;
        3) CURRENT_ROLE="BR-RTR" ;;
        4) CURRENT_ROLE="BR-FW" ;;
        5) CURRENT_ROLE="HQ-SRV" ;;
        6) CURRENT_ROLE="BR-SRV" ;;
        7) CURRENT_ROLE="HQ-CLI" ;;
        *) echo "[ОШИБКА] Некорректный выбор."; return 1 2>/dev/null || exit 1 ;;
    esac
fi

export TARGET_NODE="$CURRENT_ROLE"

while true; do
    echo ""
    echo "+==================================================================+"
    echo "| ГЛАВНОЕ МЕНЮ НАСТРОЙКИ СТЕНДА ALT SERVER 11.1"
    echo "| Текущий узел: $TARGET_NODE | Домен: au-team.irpo"
    echo "+==================================================================+"
    echo "| 1) Модуль 1 (t.sh) - Сеть, VLAN, GRE, OSPF, NAT, пользователи"
    echo "| 2) Модуль 2 (k.sh) - Samba AD, RAID0, NFS, DNS, Docker, Ansible"
    echo "| 3) Модуль 3 (f.sh) - Кибер Бэкап (CLI+API), atop, Fail2ban, SSH"
    echo "| 4) Выполнить ВСЕ модули подряд (Модуль 1 -> Модуль 2 -> Модуль 3)"
    echo "| 5) Проверить состояние всех служб узла (Факт-чекинг)"
    echo "| 6) Очистить следы скриптов и обновить историю команд (history)"
    echo "| 0) Выход в консоль"
    echo "+==================================================================+"
    read -r -p "Выберите действие [0-6]: " action

    case "$action" in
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
            run_diagnostics "$TARGET_NODE"
            ;;
        6)
            clean_script_traces
            ;;
        0)
            history -r /root/.bash_history 2>/dev/null
            echo "[OK] Выход из меню. Команды загружены в history (проверьте стрелкой ВВЕРХ)."
            break
            ;;
        *)
            echo "[ВНИМАНИЕ] Выберите пункт от 0 до 6."
            ;;
    esac
done
