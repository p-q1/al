#!/bin/bash

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    echo "Запускайте скрипт через source: source <(curl -sL clck.ru/3XVg8m)"
    exit 1
fi

URL_MOD1="clck.ru/3X7bsN"
URL_MOD2="clck.ru/3X9Hae"
URL_MOD3="clck.ru/3XPtw2"

detect_current_host() {
    local hn
    hn=$(hostname -s 2>/dev/null | tr '[:lower:]' '[:upper:]')
    case "$hn" in
        ISP|HQ-RTR|BR-RTR|BR-FW|HQ-SRV|BR-SRV|HQ-CLI)
            echo "$hn"
            return 0
            ;;
    esac

    local ips
    ips=$(ip -4 -o addr show 2>/dev/null | awk '{print $4}')
    if echo "$ips" | grep -q "172.16.1.1/" && echo "$ips" | grep -q "172.16.2.1/"; then
        echo "ISP"
    elif echo "$ips" | grep -q "172.16.1.2/"; then
        echo "HQ-RTR"
    elif echo "$ips" | grep -q "172.16.2.2/"; then
        if echo "$ips" | grep -q "192.168.10.1/"; then
            echo "BR-RTR"
        else
            echo "BR-FW"
        fi
    elif echo "$ips" | grep -q "192.168.100.2/"; then
        echo "HQ-SRV"
    elif echo "$ips" | grep -q "192.168.10.2/"; then
        echo "BR-SRV"
    elif echo "$ips" | grep -q "192.168.200."; then
        echo "HQ-CLI"
    else
        echo "ISP"
    fi
}

setup_russian_console() {
    echo "[*] Настройка кириллицы и UTF-8 в консоли без перезагрузки..."
    export LANG=ru_RU.UTF-8
    export LC_ALL=ru_RU.UTF-8

    if [[ -d /etc/sysconfig ]]; then
        cat << 'EOF' > /etc/sysconfig/i18n
LANG=ru_RU.UTF-8
SUPPORTED=ru_RU.UTF-8:ru_RU:ru:en_US.UTF-8:en_US:en
SYSFONT=cyr-sun16
EOF
    fi

    if command -v unicode_start >/dev/null 2>&1; then
        unicode_start cyr-sun16 2>/dev/null || true
    elif command -v setfont >/dev/null 2>&1; then
        setfont cyr-sun16 2>/dev/null || true
    fi

    echo "[OK] Тест кириллицы: Вы видите русский язык в этой строке!"
}

select_target_machine() {
    local title="$1"
    local default_host
    default_host=$(detect_current_host)
    local raw_choice=""

    echo "" >&2
    echo "==================================================================" >&2
    echo "${title}: Определена машина: ${default_host}." >&2
    echo "Нажмите Enter для её проверки или выберите другую (цифрой или именем):" >&2
    echo "  1) ISP   2) HQ-RTR   3) BR-RTR   4) BR-FW   5) HQ-SRV   6) BR-SRV   7) HQ-CLI" >&2
    read -r -p "Choice [${default_host}]: " raw_choice

    local normalized
    normalized=$(echo "${raw_choice}" | tr -d '[:space:]' | tr '[:lower:]' '[:upper:]')

    if [[ -z "${normalized}" ]]; then
        echo "${default_host}"
        return 0
    fi

    case "${normalized}" in
        1|ISP)    echo "ISP" ;;
        2|HQ-RTR) echo "HQ-RTR" ;;
        3|BR-RTR) echo "BR-RTR" ;;
        4|BR-FW)  echo "BR-FW" ;;
        5|HQ-SRV) echo "HQ-SRV" ;;
        6|BR-SRV) echo "BR-SRV" ;;
        7|HQ-CLI) echo "HQ-CLI" ;;
        *)
            echo "[WARN] Неизвестный ввод '${raw_choice}', выбрана машина по умолчанию: ${default_host}" >&2
            echo "${default_host}"
            ;;
    esac
}

run_quick_checks() {
    local mod="$1"
    local host="$2"
    echo "--- Автоматическая экспресс-диагностика (${host}, Модуль ${mod}) ---"
    echo "[*] Сетевые интерфейсы:"
    ip -br a
    echo "[*] Таблица маршрутизации:"
    ip route

    if [[ "${mod}" == "1" ]]; then
        case "${host}" in
            ISP)
                ping -c 1 -W 1 172.16.1.2 >/dev/null 2>&1 && echo "[OK] Доступен HQ-RTR (172.16.1.2)" || echo "[FAIL] Нет пинга до HQ-RTR (172.16.1.2)"
                ping -c 1 -W 1 172.16.2.2 >/dev/null 2>&1 && echo "[OK] Доступен BR-RTR/BR-FW (172.16.2.2)" || echo "[FAIL] Нет пинга до BR-RTR/BR-FW (172.16.2.2)"
                ;;
            HQ-RTR)
                systemctl is-active --quiet dhcpd && echo "[OK] dhcpd: active" || echo "[FAIL] dhcpd: inactive"
                systemctl is-active --quiet frr && echo "[OK] frr (OSPF): active" || echo "[FAIL] frr (OSPF): inactive"
                ping -c 1 -W 1 10.10.10.2 >/dev/null 2>&1 && echo "[OK] GRE peer BR-RTR (10.10.10.2) доступен" || echo "[FAIL] GRE peer BR-RTR (10.10.10.2) недоступен"
                command -v vtysh >/dev/null 2>&1 && vtysh -c "show ip ospf neighbor"
                ;;
            BR-RTR)
                systemctl is-active --quiet frr && echo "[OK] frr (OSPF): active" || echo "[FAIL] frr (OSPF): inactive"
                ping -c 1 -W 1 10.10.10.1 >/dev/null 2>&1 && echo "[OK] GRE peer HQ-RTR (10.10.10.1) доступен" || echo "[FAIL] GRE peer HQ-RTR (10.10.10.1) недоступен"
                command -v vtysh >/dev/null 2>&1 && vtysh -c "show ip ospf neighbor"
                ;;
            BR-FW)
                ping -c 1 -W 1 172.16.2.1 >/dev/null 2>&1 && echo "[OK] Шлюз ISP (172.16.2.1) доступен" || echo "[FAIL] Шлюз ISP (172.16.2.1) недоступен"
                iptables -L -n | head -n 15
                ;;
            HQ-SRV)
                systemctl is-active --quiet bind && echo "[OK] bind (DNS): active" || echo "[FAIL] bind (DNS): inactive"
                ping -c 1 -W 1 192.168.100.1 >/dev/null 2>&1 && echo "[OK] Шлюз HQ-RTR (192.168.100.1) доступен" || echo "[FAIL] Шлюз HQ-RTR (192.168.100.1) недоступен"
                ping -c 1 -W 1 192.168.10.2 >/dev/null 2>&1 && echo "[OK] Связь HQ-SRV <-> BR-SRV (192.168.10.2) работает" || echo "[FAIL] Нет связи HQ-SRV <-> BR-SRV (192.168.10.2)"
                ;;
            BR-SRV)
                ping -c 1 -W 1 192.168.10.1 >/dev/null 2>&1 && echo "[OK] Шлюз BR-RTR (192.168.10.1) доступен" || echo "[FAIL] Шлюз BR-RTR (192.168.10.1) недоступен"
                ping -c 1 -W 1 192.168.100.2 >/dev/null 2>&1 && echo "[OK] Связь BR-SRV <-> HQ-SRV (192.168.100.2) работает" || echo "[FAIL] Нет связи BR-SRV <-> HQ-SRV (192.168.100.2)"
                ;;
            HQ-CLI)
                ping -c 1 -W 1 192.168.200.1 >/dev/null 2>&1 && echo "[OK] Шлюз VLAN 200 (192.168.200.1) доступен" || echo "[FAIL] Шлюз VLAN 200 (192.168.200.1) недоступен"
                ping -c 1 -W 1 192.168.100.2 >/dev/null 2>&1 && echo "[OK] DNS HQ-SRV (192.168.100.2) доступен" || echo "[FAIL] DNS HQ-SRV (192.168.100.2) недоступен"
                ;;
        esac
    fi
}

guide_mod1() {
    local target
    target=$(select_target_machine "ПРОВЕРКА МОДУЛЯ 1 - ГАЙД ДЛЯ МАШИНЫ")
    echo "=================================================================="
    echo "ГАЙД ПРОВЕРКИ МОДУЛЯ 1 ДЛЯ: ${target}"
    echo "=================================================================="
    case "${target}" in
        ISP)
            echo "1. Эталонные интерфейсы:"
            echo "   - ens19 (WAN): DHCP (192.168.122.x/24)"
            echo "   - ens20 (-> HQ-RTR): 172.16.1.1/28"
            echo "   - ens21 (-> BR-RTR/BR-FW): 172.16.2.1/28"
            echo "2. Команды ручной проверки:"
            echo "   sysctl net.ipv4.ip_forward   # должно быть 1"
            echo "   iptables -t nat -L -n -v     # должен быть MASQUERADE на ens19"
            echo "   ping -c 2 172.16.1.2 && ping -c 2 172.16.2.2"
            echo "   Примечание: внутренние сети 192.168.x.x скрыты за NAT и GRE, ISP пингует только внешние стыки 172.16.1.2 и 172.16.2.2."
            ;;
        HQ-RTR)
            echo "1. Эталонные интерфейсы:"
            echo "   - ens19: 172.16.1.2/28 (gw 172.16.1.1)"
            echo "   - vlan100 (ens20.100): 192.168.100.1/27 (HQ-SRV)"
            echo "   - vlan200 (ens20.200): 192.168.200.1/28 (HQ-CLI)"
            echo "   - vlan999 (ens20.999): 192.168.99.1/29 (MGMT)"
            echo "   - gre1: 10.10.10.1/30 (peer 10.10.10.2)"
            echo "2. Команды ручной проверки:"
            echo "   systemctl status dhcpd frr"
            echo "   vtysh -c 'show ip ospf neighbor'"
            echo "   vtysh -c 'show ip route ospf'"
            echo "   ss -tulpn | grep 2027"
            ;;
        BR-RTR)
            echo "1. Эталонные интерфейсы:"
            echo "   - ens19: 172.16.2.2/28 (gw 172.16.2.1)"
            echo "   - ens20: 192.168.10.1/28 (BR-SRV)"
            echo "   - gre1: 10.10.10.2/30 (peer 10.10.10.1)"
            echo "2. Команды ручной проверки:"
            echo "   systemctl status frr"
            echo "   vtysh -c 'show ip ospf neighbor'"
            echo "   ping -c 2 10.10.10.1 && ping -c 2 192.168.100.2"
            ;;
        BR-FW)
            echo "1. Эталонные интерфейсы:"
            echo "   - ens19 (WAN -> ISP): 172.16.2.2/28"
            echo "   - ens20 (LAN -> BR-RTR/BR-SRV): внутренняя стыковая сеть или 192.168.10.1/28"
            echo "2. Команды ручной проверки:"
            echo "   iptables -L -n -v && iptables -t nat -L -n -v"
            echo "   Убедитесь, что разрешены ICMP, GRE (proto 47) и OSPF (proto 89)."
            ;;
        HQ-SRV)
            echo "1. Эталонный адрес: 192.168.100.2/27 (gw 192.168.100.1, DNS 127.0.0.1)"
            echo "2. Команды ручной проверки:"
            echo "   systemctl status bind"
            echo "   dig @127.0.0.1 au-team.irpo SOA +short"
            echo "   dig @127.0.0.1 hq-srv.au-team.irpo +short"
            echo "   dig @127.0.0.1 br-srv.au-team.irpo +short"
            echo "   ping -c 2 192.168.10.2 && ping -c 2 ya.ru"
            ;;
        BR-SRV)
            echo "1. Эталонный адрес: 192.168.10.2/28 (gw 192.168.10.1, DNS 192.168.100.2)"
            echo "2. Команды ручной проверки:"
            echo "   ping -c 2 192.168.100.2"
            echo "   nslookup hq-srv.au-team.irpo 192.168.100.2"
            echo "   ping -c 2 ya.ru"
            ;;
        HQ-CLI)
            echo "1. Эталонный интерфейс: <iface>.200 (VLAN 200), IP по DHCP из 192.168.200.2 - 192.168.200.14/28"
            echo "2. Команды ручной проверки:"
            echo "   ip -br a | grep 200"
            echo "   ip route   # default via 192.168.200.1"
            echo "   ping -c 2 192.168.200.1 && ping -c 2 192.168.100.2 && ping -c 2 192.168.10.2"
            echo "   nslookup br-srv.au-team.irpo"
            ;;
    esac
    echo ""
    run_quick_checks "1" "${target}"
    echo "=================================================================="
}

guide_mod2() {
    local target
    target=$(select_target_machine "ПРОВЕРКА МОДУЛЯ 2 - ГАЙД ДЛЯ МАШИНЫ")
    echo "=================================================================="
    echo "ГАЙД ПРОВЕРКИ МОДУЛЯ 2 ДЛЯ: ${target}"
    echo "Порядок настройки Модуля 2: ISP -> HQ-RTR -> BR-RTR -> HQ-SRV -> BR-SRV -> HQ-CLI"
    echo "=================================================================="
    case "${target}" in
        ISP)
            echo "1. Проверка проброса портов и маршрутизации на ISP:"
            echo "   iptables -t nat -L PREROUTING -n -v"
            echo "   sysctl net.ipv4.ip_forward"
            ;;
        HQ-RTR)
            echo "1. Проверка NAT / DNAT / межсетевого экрана и маршрутов:"
            echo "   iptables -t nat -L -n -v"
            echo "   vtysh -c 'show ip route'"
            ;;
        BR-RTR)
            echo "1. Проверка туннеля и маршрутов филиала:"
            echo "   vtysh -c 'show ip ospf neighbor'"
            echo "   iptables -t nat -L -n -v"
            ;;
        BR-FW)
            echo "1. Проверка правил фильтрации между HQ и BR:"
            echo "   iptables -L -n -v"
            ;;
        HQ-SRV)
            echo "1. Проверка домена Samba AD DC / NFS / веб-сервисов / БД:"
            echo "   systemctl status samba smb nmb nfs-server docker 2>/dev/null"
            echo "   samba-tool domain level show 2>/dev/null || true"
            echo "   exportfs -v 2>/dev/null || true"
            echo "   ss -tulpn"
            ;;
        BR-SRV)
            echo "1. Проверка второго контроллера домена / Docker / приложений:"
            echo "   systemctl status samba docker 2>/dev/null"
            echo "   docker ps -a 2>/dev/null || true"
            echo "   samba-tool drs showrepl 2>/dev/null || true"
            ;;
        HQ-CLI)
            echo "1. Проверка ввода клиента в домен, монтирования NFS и доступности сервисов:"
            echo "   realm list 2>/dev/null || wbinfo -u 2>/dev/null || id administrator@au-team.irpo 2>/dev/null"
            echo "   df -hT | grep nfs"
            echo "   mount | grep nfs"
            ;;
    esac
    echo "=================================================================="
}

guide_mod3() {
    local target
    target=$(select_target_machine "ПРОВЕРКА МОДУЛЯ 3 - ГАЙД ДЛЯ МАШИНЫ")
    echo "=================================================================="
    echo "ГАЙД ПРОВЕРКИ МОДУЛЯ 3 ДЛЯ: ${target}"
    echo "Порядок настройки Модуля 3: HQ-SRV -> ISP -> BR-SRV -> HQ-CLI"
    echo "=================================================================="
    case "${target}" in
        HQ-SRV)
            echo "1. Проверка УЦ (CA), мониторинга, печати (CUPS), fail2ban и резервного копирования:"
            echo "   systemctl status cups fail2ban atop 2>/dev/null"
            echo "   fail2ban-client status 2>/dev/null || true"
            echo "   ls -la /etc/pki /var/backup /backup 2>/dev/null || true"
            ;;
        ISP)
            echo "1. Проверка правил безопасности и журналов на периметре:"
            echo "   iptables -L -n -v"
            echo "   ss -tulpn"
            ;;
        BR-SRV)
            echo "1. Проверка агентов мониторинга, резервного копирования и сертификатов:"
            echo "   systemctl status atop fail2ban 2>/dev/null"
            echo "   ls -la /var/backup /backup 2>/dev/null || true"
            ;;
        HQ-CLI)
            echo "1. Проверка клиентских сертификатов, печати CUPS и доступа к сервисам:"
            echo "   lpstat -p -d 2>/dev/null || true"
            echo "   systemctl status cups 2>/dev/null"
            ;;
        *)
            echo "1. Для ${target} в Модуле 3 активная настройка не требуется; проверьте сетевую связность:"
            echo "   ip -br a && ip route"
            ;;
    esac
    echo "=================================================================="
}

cleanup_and_reboot() {
    echo "[*] Очистка логов, временных файлов и истории команд..."
    rm -f /root/report_*.txt /tmp/sshd_err /tmp/*.sh /tmp/mod*.log 2>/dev/null || true
    cat /dev/null > /root/.bash_history 2>/dev/null || true
    history -c 2>/dev/null || true
    sync
    local ans=""
    read -r -p "Перезагрузить машину сейчас? (y/n) [y]: " ans
    ans="${ans:-y}"
    if [[ "${ans,,}" == "y" || "${ans,,}" == "д" ]]; then
        reboot
    else
        echo "[OK] Очистка завершена без перезагрузки."
    fi
}

while true; do
    echo ""
    echo "> 1. Russian. Relevance test: Вы видите русский язык в этой строке? If not - click for download."
    echo "> 2. Mod 1. ISP -> HQ-RTR -> BR-RTR -> HQ-SRV -> HQ-CLI -> BR-FW (if there is) -> BR-SRV."
    echo "> 3. Mod 1. Proverka - (Guide for $(detect_current_host))."
    echo "> 4. Mod 2. ISP -> HQ-RTR -> BR-RTR -> HQ-SRV -> BR-SRV -> HQ-CLI."
    echo "> 5. Mod 2. Proverka - (Guide for $(detect_current_host))."
    echo "> 6. Mod 3. HQ-SRV -> ISP -> BR-SRV -> HQ-CLI."
    echo "> 7. Mod 3. Proverka - (Guide for $(detect_current_host))."
    echo "> 8. Reboot. Delete all logs and other junk."
    echo ""
    read -r -p "Выберите пункт (1-8, 0 - выход): " menu_choice

    case "${menu_choice}" in
        1)
            setup_russian_console
            ;;
        2)
            echo "[*] Запуск Модуля 1 (${URL_MOD1})..."
            source <(curl -sL "${URL_MOD1}")
            ;;
        3)
            guide_mod1
            ;;
        4)
            echo "[*] Запуск Модуля 2 (${URL_MOD2})..."
            source <(curl -sL "${URL_MOD2}")
            ;;
        5)
            guide_mod2
            ;;
        6)
            echo "[*] Запуск Модуля 3 (${URL_MOD3})..."
            source <(curl -sL "${URL_MOD3}")
            ;;
        7)
            guide_mod3
            ;;
        8)
            cleanup_and_reboot
            ;;
        0)
            echo "Выход из меню."
            break
            ;;
        *)
            echo "[WARN] Неверный пункт меню: '${menu_choice}'. Введите цифру от 0 до 8."
            ;;
    esac
done
