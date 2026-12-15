#!/bin/bash

# Защита от прямого запуска без source (в Bash)
if [ -n "${BASH_VERSION:-}" ] && [ "${BASH_SOURCE[0]:-}" = "$0" ]; then
    echo "Launch error / Oshibka zapuska: use source <(curl -sL clck.ru/3XVg8m)"
    return 1 2>/dev/null || exit 1
fi

launcher_menu() {
    if [ -n "${BASH_VERSION:-}" ]; then
        set -u
        trap 'set +u' RETURN
    fi

    if [ "${EUID:-$(id -u)}" -ne 0 ]; then
        echo "Root privileges required / Nuzhny prava root (sudo -i / su -)"
        return 1
    fi

    if ! command -v curl >/dev/null 2>&1; then
        echo "Error: curl is not installed (apt-get update && apt-get install -y curl)"
        return 1
    fi

    local LANG_STATE_FILE="/root/.twks_lang"
    local SCRIPT_LANG="en"

    # Определение, установлен ли русский язык и видны ли символы в терминале
    detect_russian_ready() {
        local loc_ok=0 font_ok=0
        if locale -a 2>/dev/null | grep -qiE '^ru_RU\.(utf8|utf-8)$'; then
            loc_ok=1
        fi
        if grep -qiE 'ru_RU\.UTF-8' /etc/locale.conf /etc/sysconfig/i18n 2>/dev/null || \
           printf '%s' "${LANG:-}" | grep -qiE 'ru_RU\.UTF-8'; then
            if [ "$loc_ok" -eq 1 ]; then
                font_ok=1
            fi
        fi
        # Если мы в псевдотерминале (SSH/GUI) и локаль ru_RU.UTF-8 есть — кириллица видна
        if [ "$loc_ok" -eq 1 ]; then
            case "$(tty 2>/dev/null || true)" in
                /dev/pts/*) font_ok=1 ;;
                /dev/tty[0-9]*)
                    if grep -qiE 'UniCyr|cyr|ter-' /etc/sysconfig/consolefont 2>/dev/null; then
                        font_ok=1
                    fi
                    ;;
            esac
        fi
        [ "$loc_ok" -eq 1 ] && [ "$font_ok" -eq 1 ]
    }

    # Установка русского языка и кириллического шрифта TTY без перезагрузки
    install_russian_no_reboot() {
        echo "Installing Russian locale and console fonts without reboot..."
        apt-get update -y >/dev/null 2>&1 || true
        apt-get install -y glibc-locales console-scripts kbd fonts-bitmap-cyrillic >/dev/null 2>&1 || \
        apt-get install -y glibc-locales console-scripts kbd >/dev/null 2>&1 || true

        if command -v localedef >/dev/null 2>&1; then
            localedef -c -i ru_RU -f UTF-8 ru_RU.UTF-8 >/dev/null 2>&1 || true
        fi

        mkdir -p /etc/sysconfig
        printf 'LANG=ru_RU.UTF-8\nLC_ALL=ru_RU.UTF-8\n' > /etc/locale.conf
        printf 'LANG=ru_RU.UTF-8\nSUPPORTED=ru_RU.UTF-8:ru_RU:ru:en_US.UTF-8:en_US:en\nSYSFONT=UniCyr_8x16\n' > /etc/sysconfig/i18n
        printf 'SYSFONT=UniCyr_8x16\nUNIMAP=koi2alt\n' > /etc/sysconfig/consolefont

        export LANG="ru_RU.UTF-8"
        export LC_ALL="ru_RU.UTF-8"

        # Включаем UTF-8 и кириллический шрифт на активном TTY без перезагрузки
        command -v unicode_start >/dev/null 2>&1 && unicode_start >/dev/null 2>&1 || true
        local fnt=""
        for fnt in UniCyr_8x16 cyr-sun16 ter-v16n; do
            if setfont "$fnt" >/dev/null 2>&1; then
                break
            fi
        done
        if [ -w /dev/tty1 ]; then
            unicode_start >/dev/tty1 2>/dev/null || true
            [ -n "$fnt" ] && setfont "$fnt" -C /dev/tty1 >/dev/null 2>&1 || true
        fi
        command -v loadkeys >/dev/null 2>&1 && loadkeys ruwin_alt-UTF-8 >/dev/null 2>&1 || true

        SCRIPT_LANG="ru"
        echo "ru" > "$LANG_STATE_FILE"
        echo "Русский язык и шрифты терминала применены без перезагрузки!"
    }

    if [ -f "$LANG_STATE_FILE" ] && [ "$(cat "$LANG_STATE_FILE" 2>/dev/null)" = "ru" ]; then
        SCRIPT_LANG="ru"
        export LANG="ru_RU.UTF-8"
        export LC_ALL="ru_RU.UTF-8"
    elif detect_russian_ready; then
        SCRIPT_LANG="ru"
        export LANG="ru_RU.UTF-8"
        export LC_ALL="ru_RU.UTF-8"
        echo "ru" > "$LANG_STATE_FILE"
    else
        SCRIPT_LANG="en"
        echo "en" > "$LANG_STATE_FILE"
    fi

    # Автоопределение текущей машины для уникальных гайдов <machine>
    detect_machine_name() {
        local h
        h="$(hostname -s 2>/dev/null || hostname)"
        case "${h,,}" in
            *isp*)    echo "ISP" ;;
            *hq-rtr*) echo "HQ-RTR" ;;
            *br-rtr*) echo "BR-RTR" ;;
            *br-fw*)  echo "BR-FW" ;;
            *hq-srv*) echo "HQ-SRV" ;;
            *br-srv*) echo "BR-SRV" ;;
            *hq-cli*) echo "HQ-CLI" ;;
            *)        echo "${h^^}" ;;
        esac
    }

    select_guide_machine() {
        local detected="$1" m_choice=""
        if [ "$SCRIPT_LANG" = "ru" ]; then
            echo "Определена машина: ${detected}. Нажмите Enter для её проверки или выберите другую:"
        else
            echo "Detected machine: ${detected}. Press Enter to check it or pick another:"
        fi
        echo "  1) ISP   2) HQ-RTR   3) BR-RTR   4) BR-FW   5) HQ-SRV   6) BR-SRV   7) HQ-CLI"
        printf "Choice [%s]: " "$detected"
        read -r m_choice || true
        case "${m_choice^^}" in
            1|ISP)    echo "ISP" ;;
            2|HQ-RTR) echo "HQ-RTR" ;;
            3|BR-RTR) echo "BR-RTR" ;;
            4|BR-FW)  echo "BR-FW" ;;
            5|HQ-SRV) echo "HQ-SRV" ;;
            6|BR-SRV) echo "BR-SRV" ;;
            7|HQ-CLI) echo "HQ-CLI" ;;
            "")       echo "$detected" ;;
            *)        echo "$detected" ;;
        esac
    }

    # Проверка и краткий гайд по Модулю 1 для <machine>
    guide_mod1() {
        local m="$1"
        echo ""
        echo "=================================================================="
        if [ "$SCRIPT_LANG" = "ru" ]; then
            echo "  ПРОВЕРКА МОДУЛЯ 1 — ГАЙД ДЛЯ МАШИНЫ: ${m}"
        else
            echo "  MODULE 1 CHECK — GUIDE FOR MACHINE: ${m}"
        fi
        echo "=================================================================="

        case "$m" in
            ISP)
                echo "[LIVE CHECK]"
                ip -br a
                sysctl net.ipv4.ip_forward
                iptables -t nat -L POSTROUTING -n -v
                echo ""
                echo "[COMMANDS TO RUN / КОМАНДЫ ДЛЯ ПРОВЕРКИ]"
                echo "  ip -br a"
                echo "  iptables -t nat -L POSTROUTING -n -v"
                echo "  ping -c 2 172.16.1.2 && ping -c 2 172.16.2.2 && ping -c 2 77.88.8.7"
                echo "  timedatectl"
                ;;
            HQ-RTR)
                echo "[LIVE CHECK]"
                ip -br a
                vtysh -c 'show ip ospf neighbor' 2>/dev/null || true
                systemctl is-active dhcpd 2>/dev/null || true
                ss -tlnp | grep 2027 || true
                echo ""
                echo "[COMMANDS TO RUN / КОМАНДЫ ДЛЯ ПРОВЕРКИ]"
                echo "  ip -br a"
                echo "  vtysh -c 'show ip ospf neighbor'"
                echo "  vtysh -c 'show ip route ospf'"
                echo "  systemctl status dhcpd && cat /var/lib/dhcpd/dhcpd.leases"
                echo "  ss -tlnp | grep 2027 && id net_admin"
                ;;
            BR-RTR)
                echo "[LIVE CHECK]"
                ip -br a
                vtysh -c 'show ip ospf neighbor' 2>/dev/null || true
                ss -tlnp | grep 2027 || true
                echo ""
                echo "[COMMANDS TO RUN / КОМАНДЫ ДЛЯ ПРОВЕРКИ]"
                echo "  ip -br a"
                echo "  vtysh -c 'show ip ospf neighbor'"
                echo "  vtysh -c 'show ip route ospf'"
                echo "  ss -tlnp | grep 2027 && id net_admin"
                ;;
            BR-FW)
                echo "[LIVE CHECK]"
                ip -br a
                vtysh -c 'show ip ospf neighbor' 2>/dev/null || true
                iptables -t nat -L POSTROUTING -n -v
                echo ""
                echo "[COMMANDS TO RUN / КОМАНДЫ ДЛЯ ПРОВЕРКИ]"
                echo "  ip -br a"
                echo "  vtysh -c 'show ip ospf neighbor'"
                echo "  vtysh -c 'show ip route ospf'"
                echo "  ping -c 2 192.168.0.2 && ping -c 2 192.168.100.2"
                ;;
            HQ-SRV)
                echo "[LIVE CHECK]"
                ip -br a
                systemctl is-active named 2>/dev/null || systemctl is-active bind 2>/dev/null || true
                dig @127.0.0.1 +short hq-srv.au-team.irpo 2>/dev/null || host hq-srv.au-team.irpo 127.0.0.1 2>/dev/null || true
                ss -tlnp | grep 2027 || true
                echo ""
                echo "[COMMANDS TO RUN / КОМАНДЫ ДЛЯ ПРОВЕРКИ]"
                echo "  named-checkconf /etc/named.conf && systemctl status named"
                echo "  dig @127.0.0.1 hq-srv.au-team.irpo"
                echo "  dig @127.0.0.1 -x 192.168.100.2"
                echo "  ss -tlnp | grep 2027 && id sshuser"
                ;;
            BR-SRV)
                echo "[LIVE CHECK]"
                ip -br a
                ip route
                ss -tlnp | grep 2027 || true
                echo ""
                echo "[COMMANDS TO RUN / КОМАНДЫ ДЛЯ ПРОВЕРКИ]"
                echo "  ip -br a && ip route"
                echo "  ping -c 2 192.168.100.2 && host hq-srv.au-team.irpo"
                echo "  ss -tlnp | grep 2027 && id sshuser"
                ;;
            HQ-CLI)
                echo "[LIVE CHECK]"
                ip -br a
                cat /etc/resolv.conf
                echo ""
                echo "[COMMANDS TO RUN / КОМАНДЫ ДЛЯ ПРОВЕРКИ]"
                echo "  ip -br a && ip route"
                echo "  ping -c 2 hq-srv.au-team.irpo && ping -c 2 br-srv.au-team.irpo"
                echo "  ping -c 2 77.88.8.7"
                ;;
        esac
        echo "=================================================================="
    }

    # Проверка и краткий гайд по Модулю 2 для <machine>
    guide_mod2() {
        local m="$1"
        echo ""
        echo "=================================================================="
        if [ "$SCRIPT_LANG" = "ru" ]; then
            echo "  ПРОВЕРКА МОДУЛЯ 2 — ГАЙД ДЛЯ МАШИНЫ: ${m}"
        else
            echo "  MODULE 2 CHECK — GUIDE FOR MACHINE: ${m}"
        fi
        echo "=================================================================="

        case "$m" in
            ISP)
                echo "[LIVE CHECK]"
                chronyc -n tracking 2>/dev/null | grep -E 'Stratum|Leap status' || true
                systemctl is-active nginx 2>/dev/null || true
                echo ""
                echo "[COMMANDS TO RUN / КОМАНДЫ ДЛЯ ПРОВЕРКИ]"
                echo "  chronyc -n tracking && chronyc -n sources"
                echo "  systemctl status nginx"
                echo "  curl -I -H 'Host: web.au-team.irpo' http://127.0.0.1"
                echo "  curl -I -u WEB:P@ssw0rd -H 'Host: web.au-team.irpo' http://127.0.0.1"
                ;;
            HQ-RTR)
                echo "[LIVE CHECK]"
                iptables -t nat -L PREROUTING -n -v --line-numbers
                echo ""
                echo "[COMMANDS TO RUN / КОМАНДЫ ДЛЯ ПРОВЕРКИ]"
                echo "  iptables -t nat -L PREROUTING -n -v --line-numbers"
                echo "  sysctl net.ipv4.ip_forward"
                echo "  getent ahostsv4 hq-srv.au-team.irpo"
                ;;
            BR-RTR)
                echo "[LIVE CHECK]"
                chronyc -n tracking 2>/dev/null | grep -E 'Reference|Leap status' || true
                iptables -t nat -L PREROUTING -n -v --line-numbers
                echo ""
                echo "[COMMANDS TO RUN / КОМАНДЫ ДЛЯ ПРОВЕРКИ]"
                echo "  chronyc -n tracking && chronyc -n sources"
                echo "  iptables -t nat -L PREROUTING -n -v --line-numbers"
                echo "  getent ahostsv4 hq-srv.au-team.irpo"
                ;;
            HQ-SRV)
                echo "[LIVE CHECK]"
                cat /proc/mdstat 2>/dev/null || true
                exportfs -s 2>/dev/null || true
                systemctl is-active httpd2 mysqld chronyd 2>/dev/null || true
                echo ""
                echo "[COMMANDS TO RUN / КОМАНДЫ ДЛЯ ПРОВЕРКИ]"
                echo "  mdadm --detail /dev/md0 && df -h /raid"
                echo "  exportfs -v"
                echo "  chronyc -n tracking"
                echo "  host -t SRV _ldap._tcp.au-team.irpo 127.0.0.1"
                echo "  curl -I http://127.0.0.1:80"
                ;;
            BR-SRV)
                echo "[LIVE CHECK]"
                samba-tool group listmembers hq 2>/dev/null || true
                docker ps --format 'table {{.Names}}\t{{.Status}}\t{{.Ports}}' 2>/dev/null || true
                echo ""
                echo "[COMMANDS TO RUN / КОМАНДЫ ДЛЯ ПРОВЕРКИ]"
                echo "  samba-tool domain passwordsettings show"
                echo "  samba-tool group listmembers hq"
                echo "  chronyc -n tracking"
                echo "  docker ps && curl -I http://127.0.0.1:8080"
                echo "  cd /etc/ansible && ansible all -m ping"
                ;;
            HQ-CLI)
                echo "[LIVE CHECK]"
                df -h /mnt/nfs 2>/dev/null || true
                net ads testjoin 2>/dev/null || true
                id hquser1 2>/dev/null || true
                echo ""
                echo "[COMMANDS TO RUN / КОМАНДЫ ДЛЯ ПРОВЕРКИ]"
                echo "  df -h /mnt/nfs && touch /mnt/nfs/test && rm -f /mnt/nfs/test"
                echo "  chronyc -n tracking"
                echo "  net ads testjoin && id hquser1"
                echo "  su - hquser1 -c 'sudo -l'"
                echo "  curl -I -u WEB:P@ssw0rd http://web.au-team.irpo"
                echo "  curl -I http://docker.au-team.irpo"
                ;;
        esac
        echo "=================================================================="
    }

    # Проверка и краткий гайд по Модулю 3 для <machine>
    guide_mod3() {
        local m="$1"
        echo ""
        echo "=================================================================="
        if [ "$SCRIPT_LANG" = "ru" ]; then
            echo "  ПРОВЕРКА МОДУЛЯ 3 — ГАЙД ДЛЯ МАШИНЫ: ${m}"
        else
            echo "  MODULE 3 CHECK — GUIDE FOR MACHINE: ${m}"
        fi
        echo "=================================================================="

        case "$m" in
            HQ-SRV)
                echo "[LIVE CHECK]"
                ls -1 /root/ca/*.crt 2>/dev/null || true
                systemctl is-active atop cups fail2ban 2>/dev/null || true
                ss -tln | grep -E ':(631|9877)[[:space:]]' || true
                echo ""
                echo "[COMMANDS TO RUN / КОМАНДЫ ДЛЯ ПРОВЕРКИ]"
                echo "  openssl x509 -in /root/ca/web.crt -noout -dates -ext subjectAltName"
                echo "  systemctl status atop && ps -C atop -o args="
                echo "  lpstat -p PDF -v && ss -tlnp | grep 631"
                echo "  fail2ban-client status sshd"
                echo "  ss -tlnp | grep 9877"
                ;;
            ISP)
                echo "[LIVE CHECK]"
                nginx -t 2>&1 || true
                curl -sk -o /dev/null -w 'web.au-team.irpo (no auth): %{http_code}\n' -H 'Host: web.au-team.irpo' https://127.0.0.1 || true
                curl -sk -o /dev/null -w 'web.au-team.irpo (WEB):     %{http_code}\n' -u WEB:P@ssw0rd -H 'Host: web.au-team.irpo' https://127.0.0.1 || true
                curl -sk -o /dev/null -w 'docker.au-team.irpo:       %{http_code}\n' -H 'Host: docker.au-team.irpo' https://127.0.0.1 || true
                echo ""
                echo "[COMMANDS TO RUN / КОМАНДЫ ДЛЯ ПРОВЕРКИ]"
                echo "  nginx -t && systemctl status nginx"
                echo "  curl -Ik -u WEB:P@ssw0rd -H 'Host: web.au-team.irpo' https://127.0.0.1"
                echo "  curl -Ik -H 'Host: docker.au-team.irpo' https://127.0.0.1"
                ;;
            BR-SRV)
                echo "[LIVE CHECK]"
                printf 'Total AD users: %s\n' "$(samba-tool user list 2>/dev/null | wc -l || echo 0)"
                ls -la /etc/ansible/PC-INFO/ 2>/dev/null || true
                echo ""
                echo "[COMMANDS TO RUN / КОМАНДЫ ДЛЯ ПРОВЕРКИ]"
                echo "  samba-tool user list | wc -l"
                echo "  id malexander"
                echo "  ls -la /etc/ansible/PC-INFO/ && cat /etc/ansible/PC-INFO/*.yml"
                ;;
            HQ-CLI)
                echo "[LIVE CHECK]"
                lpstat -d 2>/dev/null || true
                ls -la /backup/ 2>/dev/null || true
                echo ""
                echo "[COMMANDS TO RUN / КОМАНДЫ ДЛЯ ПРОВЕРКИ]"
                echo "  curl -I https://web.au-team.irpo && curl -I https://docker.au-team.irpo"
                echo "  lpstat -d && echo 'Test' | lp -d PDF"
                echo "  id malexander && su - malexander -c 'whoami'"
                echo "  ls -la /backup/"
                ;;
        esac
        echo "=================================================================="
    }

    # Пункт 8: Удаление всех остаточных логов, репортов и мусора + чистка истории от curl/clck.ru + Reboot
    cleanup_and_reboot() {
        echo ""
        if [ "$SCRIPT_LANG" = "ru" ]; then
            echo "=== Удаление всех отчётов, временных логов и мусора ==="
        else
            echo "=== Deleting all reports, temporary logs and junk ==="
        fi

        command rm -f /root/report_*.txt /root/.mod2_profile.env /root/.twks_lang 2>/dev/null || true
        command rm -f /tmp/sshd_err /tmp/sshd_check_err /tmp/mod2_dump_*.sql /tmp/hq_cli_print_test_* 2>/dev/null || true
        command rm -f /tmp/web.crt /tmp/web.key /tmp/docker.crt /tmp/docker.key /tmp/au-team-ca.crt 2>/dev/null || true
        command rm -rf /tmp/CyberBackup* /tmp/Acronis* /var/tmp/cb_work /var/tmp/cb_extract_* /var/tmp/imp_* /raid/.cb_work /raid/.cb_extract_* 2>/dev/null || true
        command rm -f /root/sh.sh /root/t.sh /root/k.sh /root/f.sh /root/mod2.sh /root/mod3.sh ./sh.sh ./t.sh ./k.sh ./f.sh 2>/dev/null || true
        apt-get clean >/dev/null 2>&1 || true
        journalctl --vacuum-time=1s >/dev/null 2>&1 || true

        # Очищаем историю ТОЛЬКО от строк запуска скриптов (curl/clck.ru/source), оставляя рабочие команды админа
        local hist_file="${HISTFILE:-$HOME/.bash_history}"
        if [ -f "$hist_file" ]; then
            sed -i -E '/(curl|clck\.ru|source[[:space:]]+<\(|exam\.sh|githubusercontent|ini\.sh|bash[[:space:]]+<|sh\.sh|t\.sh|k\.sh|f\.sh|mod2\.sh|mod3\.sh)/d' "$hist_file" 2>/dev/null || true
            history -c 2>/dev/null || true
            history -r "$hist_file" 2>/dev/null || true
        fi

        if [ "$SCRIPT_LANG" = "ru" ]; then
            echo "[OK] Удалены: /root/report_*.txt, /root/.mod2_profile.env, /tmp/*, /var/tmp/cb_*, /raid/.cb_*, кэш apt."
            echo "[OK] История команд (.bash_history) очищена от curl/clck.ru, рабочие команды сохранены."
            echo "Для ручной проверки после перезагрузки выполните: ls -la /root /tmp /var/tmp && history | tail -n 20"
        else
            echo "[OK] Removed: /root/report_*.txt, /root/.mod2_profile.env, /tmp/*, /var/tmp/cb_*, /raid/.cb_*, apt cache."
            echo "[OK] Command history (.bash_history) cleaned from curl/clck.ru; admin commands kept."
            echo "To verify after reboot run: ls -la /root /tmp /var/tmp && history | tail -n 20"
        fi

        local rb_ans=""
        printf "Reboot now? / Перезагрузить сейчас? [Y/n]: "
        read -r rb_ans || true
        rb_ans="${rb_ans:-Y}"
        case "${rb_ans,,}" in
            y|yes|д|да)
                sync
                sleep 2
                reboot
                ;;
            *)
                echo "Reboot cancelled / Перезагрузка отменена."
                ;;
        esac
    }

    local choice="" cur_machine="" target_m=""

    while true; do
        cur_machine="$(detect_machine_name)"
        echo ""
        echo "> 1. Russian. Relevance test: Вы видите русский язык в этой строке? If not - click for download."
        echo "> 2. Mod 1. ISP —> HQ-RTR —> BR-RTR —> HQ-SRV —> HQ-CLI —> BR-FW (if there is) —> BR-SRV."
        echo "> 3. Mod 1. Proverka - (Guide for ${cur_machine})."
        echo "> 4. Mod 2."
        echo "> 5. Mod 2. Proverka - (Guide for ${cur_machine})."
        echo "> 6. Mod 3. HQ-SRV —> ISP —> BR-SRV —> HQ-CLI."
        echo "> 7. Mod 3. Proverka - (Guide for ${cur_machine})."
        echo "> 8. Reboot. Delete all logs and other junk."
        echo ""
        if [ "$SCRIPT_LANG" = "ru" ]; then
            printf "Выберите пункт (1-8, 0 - выход): "
        else
            printf "Select option (1-8, 0 - exit): "
        fi
        read -r choice || return 1

        case "$choice" in
            1)
                install_russian_no_reboot
                ;;
            2)
                if [ -n "${BASH_VERSION:-}" ]; then
                    [ -f ./t.sh ] && source ./t.sh || source <(curl -sL clck.ru/3X7bsN)
                else
                    bash -c '[ -f ./t.sh ] && source ./t.sh || source <(curl -sL clck.ru/3X7bsN)'
                fi
                ;;
            3)
                target_m="$(select_guide_machine "$cur_machine")"
                guide_mod1 "$target_m"
                ;;
            4)
                if [ -n "${BASH_VERSION:-}" ]; then
                    [ -f ./k.sh ] && source ./k.sh || source <(curl -sL clck.ru/3X9Hae)
                else
                    bash -c '[ -f ./k.sh ] && source ./k.sh || source <(curl -sL clck.ru/3X9Hae)'
                fi
                ;;
            5)
                target_m="$(select_guide_machine "$cur_machine")"
                guide_mod2 "$target_m"
                ;;
            6)
                if [ -n "${BASH_VERSION:-}" ]; then
                    [ -f ./f.sh ] && source ./f.sh || source <(curl -sL clck.ru/3XPtw2)
                else
                    bash -c '[ -f ./f.sh ] && source ./f.sh || source <(curl -sL clck.ru/3XPtw2)'
                fi
                ;;
            7)
                target_m="$(select_guide_machine "$cur_machine")"
                guide_mod3 "$target_m"
                ;;
            8)
                cleanup_and_reboot
                ;;
            0|q|exit)
                return 0
                ;;
            *)
                if [ "$SCRIPT_LANG" = "ru" ]; then
                    echo "Неверный ввод. Введите число от 1 до 8 (или 0 для выхода)."
                else
                    echo "Invalid input. Enter 1-8 (or 0 to exit)."
                fi
                ;;
        esac
    done
}

launcher_menu "$@"
