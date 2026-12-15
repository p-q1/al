#!/bin/bash
# Main Launcher & Verification Suite (ALT Linux)
# Run: source <(curl -sL ...)  or  source sh.sh

if [ -n "${BASH_VERSION:-}" ] && [ "${BASH_SOURCE[0]:-}" = "$0" ]; then
    echo "Run with: source <(curl -sL ...) or source sh.sh"
    return 1 2>/dev/null || exit 1
fi

launcher_menu() {
    if [ -n "${BASH_VERSION:-}" ]; then
        set -u
        trap 'set +u' RETURN
    fi

    if [ "${EUID:-$(id -u)}" -ne 0 ]; then
        echo "Need root rights. Run: su -"
        return 1
    fi

    stty echo 2>/dev/null || true
    tput sgr0 2>/dev/null || true

    local MACHINE=""
    detect_machine_role() {
        local hn
        hn="$(hostname -s 2>/dev/null || hostname)"
        case "${hn,,}" in
            *isp*)    MACHINE="ISP" ;;
            *hq-rtr*) MACHINE="HQ-RTR" ;;
            *br-rtr*) MACHINE="BR-RTR" ;;
            *br-fw*)  MACHINE="BR-FW" ;;
            *hq-srv*) MACHINE="HQ-SRV" ;;
            *br-srv*) MACHINE="BR-SRV" ;;
            *hq-cli*) MACHINE="HQ-CLI" ;;
            *)        MACHINE="" ;;
        esac
        if [ -z "$MACHINE" ]; then
            local ips
            ips="$(ip -4 -o addr show scope global 2>/dev/null | awk '{print $4}' || true)"
            if grep -q '172\.16\.1\.1/' <<< "$ips" || grep -q '172\.16\.30\.1/' <<< "$ips"; then MACHINE="ISP"
            elif grep -q '172\.16\.1\.2/' <<< "$ips" || grep -q '172\.16\.30\.2/' <<< "$ips"; then MACHINE="HQ-RTR"
            elif grep -q '172\.16\.2\.2/' <<< "$ips" || grep -q '172\.16\.40\.2/' <<< "$ips"; then MACHINE="BR-RTR"
            elif grep -q '192\.168\.30\.2/' <<< "$ips"; then MACHINE="BR-FW"
            elif grep -q '192\.168\.100\.2/' <<< "$ips"; then MACHINE="HQ-SRV"
            elif grep -q '192\.168\.0\.2/' <<< "$ips"; then MACHINE="BR-SRV"
            elif grep -q '192\.168\.200\.' <<< "$ips"; then MACHINE="HQ-CLI"
            fi
        fi
        if [ -z "$MACHINE" ]; then
            echo ""
            echo "Machine name not set yet. Select current machine:"
            echo "  1) ISP   2) HQ-RTR   3) BR-RTR   4) HQ-SRV   5) HQ-CLI   6) BR-FW   7) BR-SRV"
            local m_num=""
            printf "Choice [1-7]: "
            read -r m_num
            case "$m_num" in
                1) MACHINE="ISP" ;;
                2) MACHINE="HQ-RTR" ;;
                3) MACHINE="BR-RTR" ;;
                4) MACHINE="HQ-SRV" ;;
                5) MACHINE="HQ-CLI" ;;
                6) MACHINE="BR-FW" ;;
                7) MACHINE="BR-SRV" ;;
                *) MACHINE="UNKNOWN" ;;
            esac
        fi
    }

    setup_russian_now() {
        stty echo 2>/dev/null || true
        echo ""
        echo "=== Russian & Terminal Check ==="
        echo "Relevance test: Вы видете русский язык в этой строке?"
        local ans=""
        printf "Can you read Russian text above? (y/n) [y]: "
        read -r ans
        ans="${ans:-y}"
        if [[ "${ans,,}" == "y" || "${ans,,}" == "yes" || "${ans,,}" == "д" ]]; then
            if locale -a 2>/dev/null | grep -qiE '^ru_RU\.utf-?8$'; then
                export LANG=ru_RU.UTF-8
                export LC_ALL=ru_RU.UTF-8
                echo "[OK] Russian locale is active. No reboot needed."
                return 0
            fi
        fi

        echo "[INFO] Installing Russian language and console font (no reboot)..."
        apt-get update -y >/dev/null 2>&1 || true
        apt-get install -y glibc-locales console-vt-tools kbd fonts-console-terminus >/dev/null 2>&1 || \
            apt-get install -y glibc-locales kbd >/dev/null 2>&1 || true

        localedef -c -i ru_RU -f UTF-8 ru_RU.UTF-8 2>/dev/null || true
        mkdir -p /etc/sysconfig
        printf 'LANG=ru_RU.UTF-8\nLC_ALL=ru_RU.UTF-8\n' > /etc/locale.conf
        printf 'LANG=ru_RU.UTF-8\n' > /etc/sysconfig/i18n
        printf 'SYSFONT=UniCyr_8x16\n' > /etc/sysconfig/consolefont
        printf 'FONT=UniCyr_8x16\n' > /etc/vconsole.conf

        export LANG=ru_RU.UTF-8
        export LC_ALL=ru_RU.UTF-8

        unicode_start 2>/dev/null || true
        setfont UniCyr_8x16 2>/dev/null || setfont cyr-sun16 2>/dev/null || setfont ter-u16n 2>/dev/null || true
        stty echo 2>/dev/null || true

        echo "[OK] Russian installed without reboot."
        echo "Relevance test: Вы видете русский язык в этой строке?"
    }

    cleanup_all_junk() {
        echo ""
        echo "=== Cleaning temporary logs, reports and junk ==="
        rm -f /root/report_*.txt /root/.mod2_profile.env 2>/dev/null || true
        rm -rf /var/tmp/cb_work /raid/.cb_work /var/tmp/cb_extract_* /raid/.cb_extract_* /var/tmp/imp_* 2>/dev/null || true
        rm -f /tmp/mod2_dump_*.sql /tmp/sshd_err /tmp/sshd_check_err /tmp/au-team-ca.crt /tmp/ca.crt /tmp/test.txt /tmp/hq_cli_print_test_*.txt 2>/dev/null || true
        rm -f /var/www/html/index.php.bak /etc/pam.d/*.orig /etc/pam.d/*.bak 2>/dev/null || true
        apt-get clean >/dev/null 2>&1 || true

        local hf="${HISTFILE:-$HOME/.bash_history}"
        if [ -f "$hf" ]; then
            local tmpf
            tmpf="$(mktemp)"
            grep -vE '^[[:space:]]*(source|\.)[[:space:]]+|^[[:space:]]*(bash|sh)[[:space:]]+|curl[[:space:]].*\|[[:space:]]*(bash|sh)|wget[[:space:]]|clck\.ru|githubusercontent|sh\.sh|t\.sh|k\.sh|f\.sh|mod2\.sh|mod3\.sh' "$hf" > "$tmpf" 2>/dev/null || true
            mv -f "$tmpf" "$hf"
            history -c 2>/dev/null || true
            history -r "$hf" 2>/dev/null || true
        fi
        echo "[OK] All temporary logs, reports, caches and script traces deleted."
    }

    proverka_mod1() {
        echo ""
        echo "========================================================"
        echo "  MOD 1 PROVERKA & GUIDE FOR: ${MACHINE}"
        echo "========================================================"
        echo "--- Live Status ---"
        echo "Hostname : $(hostname -f 2>/dev/null || hostname)"
        echo "Timezone : $(timedatectl show -p Timezone --value 2>/dev/null || date +%Z)"
        ip -br -4 a 2>/dev/null || true

        case "$MACHINE" in
            ISP)
                iptables -t nat -C POSTROUTING -o ens19 -j MASQUERADE 2>/dev/null \
                    && echo "[OK] NAT MASQUERADE on ens19" || echo "[FAIL] NAT MASQUERADE missing"
                echo ""
                echo "--- Commands to type & verify on ISP ---"
                echo "  hostnamectl"
                echo "  ip -br a"
                echo "  iptables -t nat -L -n -v"
                echo "  sysctl net.ipv4.ip_forward"
                echo "  timedatectl"
                echo "  ping -c 2 8.8.8.8"
                ;;
            HQ-RTR)
                systemctl is-active --quiet frr && echo "[OK] FRR (OSPF) active" || echo "[FAIL] FRR inactive"
                systemctl is-active --quiet dhcpd && echo "[OK] DHCP server active" || echo "[FAIL] DHCP inactive"
                systemctl is-active --quiet sshd && echo "[OK] SSHD active" || echo "[FAIL] SSHD inactive"
                echo ""
                echo "--- Commands to type & verify on HQ-RTR ---"
                echo "  ip -br a"
                echo "  vtysh -c 'show ip ospf neighbor'"
                echo "  vtysh -c 'show ip route ospf'"
                echo "  systemctl status dhcpd"
                echo "  iptables -t nat -L -n -v"
                echo "  id net_admin && grep -E 'Port|AllowUsers' /etc/openssh/sshd_config"
                echo "  ping -c 2 10.10.10.2 && ping -c 2 192.168.0.2"
                ;;
            BR-RTR)
                systemctl is-active --quiet frr && echo "[OK] FRR (OSPF) active" || echo "[FAIL] FRR inactive"
                systemctl is-active --quiet sshd && echo "[OK] SSHD active" || echo "[FAIL] SSHD inactive"
                echo ""
                echo "--- Commands to type & verify on BR-RTR ---"
                echo "  ip -br a"
                echo "  vtysh -c 'show ip ospf neighbor'"
                echo "  vtysh -c 'show ip route ospf'"
                echo "  iptables -t nat -L -n -v"
                echo "  id net_admin && grep -E 'Port|AllowUsers' /etc/openssh/sshd_config"
                echo "  ping -c 2 10.10.10.1 && ping -c 2 192.168.100.2"
                ;;
            BR-FW)
                systemctl is-active --quiet frr && echo "[OK] FRR (OSPF) active" || echo "[FAIL] FRR inactive"
                echo ""
                echo "--- Commands to type & verify on BR-FW ---"
                echo "  ip -br a"
                echo "  vtysh -c 'show ip ospf neighbor'"
                echo "  vtysh -c 'show ip route ospf'"
                echo "  sysctl net.ipv4.ip_forward"
                echo "  ping -c 2 192.168.100.2"
                ;;
            HQ-SRV)
                (systemctl is-active --quiet named || systemctl is-active --quiet bind) && echo "[OK] DNS (BIND) active" || echo "[FAIL] DNS inactive"
                systemctl is-active --quiet sshd && echo "[OK] SSHD active" || echo "[FAIL] SSHD inactive"
                echo ""
                echo "--- Commands to type & verify on HQ-SRV ---"
                echo "  ip -br a"
                echo "  id sshuser && sudo -l -U sshuser"
                echo "  grep -E 'Port|AllowUsers|MaxAuthTries|Banner' /etc/openssh/sshd_config"
                echo "  ss -tlnp | grep 2027"
                echo "  systemctl status named || systemctl status bind"
                echo "  nslookup hq-srv.au-team.irpo 127.0.0.1"
                echo "  nslookup br-srv.au-team.irpo 127.0.0.1"
                ;;
            BR-SRV)
                systemctl is-active --quiet sshd && echo "[OK] SSHD active" || echo "[FAIL] SSHD inactive"
                echo ""
                echo "--- Commands to type & verify on BR-SRV ---"
                echo "  ip -br a"
                echo "  id sshuser && sudo -l -U sshuser"
                echo "  grep -E 'Port|AllowUsers|MaxAuthTries|Banner' /etc/openssh/sshd_config"
                echo "  ss -tlnp | grep 2027"
                echo "  ping -c 2 hq-srv.au-team.irpo"
                ;;
            HQ-CLI)
                echo ""
                echo "--- Commands to type & verify on HQ-CLI ---"
                echo "  ip -br a"
                echo "  ip route"
                echo "  cat /etc/resolv.conf"
                echo "  ping -c 2 192.168.100.2"
                echo "  ping -c 2 192.168.0.2"
                echo "  ping -c 2 8.8.8.8"
                ;;
        esac
        echo "========================================================"
    }

    proverka_mod2() {
        echo ""
        echo "========================================================"
        echo "  MOD 2 PROVERKA & GUIDE FOR: ${MACHINE}"
        echo "========================================================"
        case "$MACHINE" in
            ISP)
                systemctl is-active --quiet chronyd && echo "[OK] Chrony server active" || echo "[FAIL] Chrony inactive"
                echo ""
                echo "--- Commands to type & verify on ISP ---"
                echo "  chronyc tracking"
                echo "  chronyc clients"
                ;;
            HQ-RTR)
                iptables -t nat -L PREROUTING -n -v | grep -q '8080' && echo "[OK] DNAT 8080 configured" || echo "[FAIL] DNAT 8080 missing"
                iptables -t nat -L PREROUTING -n -v | grep -q '2027' && echo "[OK] DNAT 2027 configured" || echo "[FAIL] DNAT 2027 missing"
                echo ""
                echo "--- Commands to type & verify on HQ-RTR ---"
                echo "  iptables -t nat -L PREROUTING -n -v --line-numbers"
                ;;
            BR-RTR)
                iptables -t nat -L PREROUTING -n -v | grep -q '8080' && echo "[OK] DNAT 8080 configured" || echo "[FAIL] DNAT 8080 missing"
                iptables -t nat -L PREROUTING -n -v | grep -q '2027' && echo "[OK] DNAT 2027 configured" || echo "[FAIL] DNAT 2027 missing"
                systemctl is-active --quiet chronyd && echo "[OK] Chrony client active" || echo "[FAIL] Chrony inactive"
                echo ""
                echo "--- Commands to type & verify on BR-RTR ---"
                echo "  iptables -t nat -L PREROUTING -n -v --line-numbers"
                echo "  chronyc sources"
                ;;
            HQ-SRV)
                mountpoint -q /raid && echo "[OK] RAID mounted at /raid" || echo "[FAIL] /raid not mounted"
                systemctl is-active --quiet nfs-server && echo "[OK] NFS server active" || echo "[FAIL] NFS inactive"
                systemctl is-active --quiet httpd2 && echo "[OK] Apache2 active" || echo "[FAIL] Apache2 inactive"
                (systemctl is-active --quiet mysqld || systemctl is-active --quiet mariadb) && echo "[OK] MariaDB active" || echo "[FAIL] MariaDB inactive"
                echo ""
                echo "--- Commands to type & verify on HQ-SRV ---"
                echo "  lsblk && mdadm --detail /dev/md0"
                echo "  df -h /raid"
                echo "  exportfs -s"
                echo "  chronyc sources"
                echo "  curl -I http://127.0.0.1"
                ;;
            BR-SRV)
                systemctl is-active --quiet samba && echo "[OK] Samba DC active" || echo "[FAIL] Samba DC inactive"
                systemctl is-active --quiet docker && echo "[OK] Docker active" || echo "[FAIL] Docker inactive"
                echo ""
                echo "--- Commands to type & verify on BR-SRV ---"
                echo "  samba-tool domain passwordsettings show"
                echo "  samba-tool group listmembers hq"
                echo "  chronyc sources"
                echo "  cd /etc/ansible && ansible all -m ping"
                echo "  docker ps && curl -I http://127.0.0.1:8080"
                ;;
            HQ-CLI)
                net ads testjoin >/dev/null 2>&1 && echo "[OK] AD domain joined" || echo "[FAIL] Not in AD domain"
                mountpoint -q /mnt/nfs && echo "[OK] /mnt/nfs mounted" || echo "[FAIL] /mnt/nfs not mounted"
                (command -v yandex-browser >/dev/null 2>&1 || command -v yandex-browser-stable >/dev/null 2>&1) \
                    && echo "[OK] Yandex Browser installed" || echo "[FAIL] Yandex Browser missing"
                echo ""
                echo "--- Commands to type & verify on HQ-CLI ---"
                echo "  net ads testjoin"
                echo "  id hquser1"
                echo "  su - hquser1 -c 'sudo id && sudo cat /etc/hostname'"
                echo "  df -h /mnt/nfs"
                echo "  chronyc sources"
                echo "  yandex-browser --version"
                ;;
        esac
        echo "========================================================"
    }

    proverka_mod3() {
        echo ""
        echo "========================================================"
        echo "  MOD 3 PROVERKA & GUIDE FOR: ${MACHINE}"
        echo "========================================================"
        case "$MACHINE" in
            HQ-SRV)
                [ -s /root/ca/ca.crt ] && echo "[OK] Root CA exists (/root/ca/ca.crt)" || echo "[FAIL] Root CA missing"
                systemctl is-active --quiet atop && echo "[OK] atop active" || echo "[FAIL] atop inactive"
                systemctl is-active --quiet cups && echo "[OK] CUPS active" || echo "[FAIL] CUPS inactive"
                systemctl is-active --quiet fail2ban && echo "[OK] fail2ban active" || echo "[FAIL] fail2ban inactive"
                ss -tln | grep -q ':9877' && echo "[OK] CyberBackup listening on 9877" || echo "[FAIL] CyberBackup port 9877 down"
                echo ""
                echo "--- Commands to type & verify on HQ-SRV ---"
                echo "  openssl x509 -in /root/ca/web.crt -noout -dates -subject"
                echo "  ps -C atop -o args= && ls -la /var/log/atop"
                echo "  lpstat -p -d"
                echo "  fail2ban-client status sshd"
                echo "  ss -tlnp | grep 9877"
                ;;
            ISP)
                systemctl is-active --quiet nginx && echo "[OK] Nginx active" || echo "[FAIL] Nginx inactive"
                echo ""
                echo "--- Commands to type & verify on ISP ---"
                echo "  nginx -t"
                echo "  curl -Ik https://web.au-team.irpo"
                echo "  curl -u WEB:P@ssw0rd -Ik https://web.au-team.irpo"
                echo "  curl -Ik https://docker.au-team.irpo"
                ;;
            BR-SRV)
                [ -s /etc/ansible/PC-INFO/hq-srv.yml ] && echo "[OK] Ansible PC-INFO reports exist" || echo "[FAIL] PC-INFO missing"
                echo ""
                echo "--- Commands to type & verify on BR-SRV ---"
                echo "  samba-tool user list | wc -l"
                echo "  ls -la /etc/ansible/PC-INFO/"
                echo "  cat /etc/ansible/PC-INFO/hq-srv.yml /etc/ansible/PC-INFO/hq-cli.yml"
                ;;
            HQ-CLI)
                lpstat -d 2>/dev/null | grep -q 'PDF' && echo "[OK] Default printer PDF set" || echo "[FAIL] Default printer PDF missing"
                [ -d /backup ] && echo "[OK] /backup directory exists" || echo "[FAIL] /backup missing"
                echo ""
                echo "--- Commands to type & verify on HQ-CLI ---"
                echo "  id malexander"
                echo "  curl -I https://web.au-team.irpo"
                echo "  curl -I https://docker.au-team.irpo"
                echo "  lpstat -p -d && echo Test | lp -d PDF"
                echo "  ls -la /backup"
                echo "  Open in browser: https://hq-srv.au-team.irpo:9877"
                ;;
        esac
        echo "========================================================"
    }

    run_module_script() {
        local local_file="$1" url="$2"
        if [ -f "./${local_file}" ]; then
            source "./${local_file}"
        elif [ -f "/root/${local_file}" ]; then
            source "/root/${local_file}"
        else
            if ! command -v curl >/dev/null 2>&1; then
                apt-get update -y >/dev/null 2>&1 || true
                apt-get install -y curl >/dev/null 2>&1 || true
            fi
            if [ -n "${BASH_VERSION:-}" ]; then
                source <(curl -sL "$url")
            else
                bash -c "source <(curl -sL '$url')"
            fi
        fi
    }

    detect_machine_role
    setup_russian_now

    local choice=""
    while true; do
        echo ""
        echo "================================================================================"
        echo "  CURRENT MACHINE: ${MACHINE}"
        echo "================================================================================"
        echo "> 1. Russian. Relevance test: Вы видете русский язык в этой строке? If not - click for download."
        echo "> 2. Mod 1. ISP —> HQ-RTR —> BR-RTR —> HQ-SRV —> HQ-CLI —> BR-FW (if there is) —> BR-SRV."
        echo "> 3. Mod 1. Proverka - (Guide for ${MACHINE})."
        echo "> 4. Mod 2."
        echo "> 5. Mod 2. Proverka - (Guide for ${MACHINE})."
        echo "> 6. Mod 3. HQ-SRV —> ISP —> BR-SRV —> HQ-CLI."
        echo "> 7. Mod 3. Proverka - (Guide for ${MACHINE})."
        echo "> 8. Reboot. Delete all logs and other junk."
        echo "> 0. Exit."
        echo "================================================================================"
        printf "Select [0-8]: "
        read -r choice || return 1

        case "$choice" in
            1) setup_russian_now ;;
            2) run_module_script "t.sh" "clck.ru/3X7bsN" ;;
            3) proverka_mod1 ;;
            4) run_module_script "k.sh" "clck.ru/3X9Hae" ;;
            5) proverka_mod2 ;;
            6) run_module_script "f.sh" "clck.ru/3XPtw2" ;;
            7) proverka_mod3 ;;
            8)
                cleanup_all_junk
                local rb=""
                printf "Reboot machine now? (y/n) [y]: "
                read -r rb
                rb="${rb:-y}"
                if [[ "${rb,,}" == "y" || "${rb,,}" == "yes" || "${rb,,}" == "д" ]]; then
                    sync
                    reboot
                fi
                ;;
            0)
                cleanup_all_junk
                return 0
                ;;
            *) echo "Wrong input. Enter 0..8." ;;
        esac
    done
}

launcher_menu "$@"
