#!/bin/bash
# launcher.sh — Меню модулей 1-3 для ALT Linux
# Запуск: source <(curl -sL <URL>)   ИЛИ   bash launcher.sh

# =========================================================================
# ПРОВЕРКА ROOT
# =========================================================================
if [ "${EUID:-$(id -u)}" -ne 0 ]; then
    echo "Error: root privileges required. Run: sudo -i"
    return 1 2>/dev/null || exit 1
fi

# =========================================================================
# BOOTSTRAP: ТИХАЯ ПОПЫТКА УСТАНОВКИ РУССКОЙ ЛОКАЛИ
# (до показа русского меню; если не получится — форсируем UTF-8,
#  чтобы кириллица всё равно отобразилась в UTF-8-терминале)
# =========================================================================
if ! locale -a 2>/dev/null | grep -qi '^ru_RU'; then
    apt-get update -y >/dev/null 2>&1 || true
    apt-get install -y glibc-locales >/dev/null 2>&1 || \
        apt-get install -y glibc-locales-i18n >/dev/null 2>&1 || true
    if [ -f /usr/share/i18n/SUPPORTED ] && \
       grep -q 'ru_RU\.UTF-8' /usr/share/i18n/SUPPORTED 2>/dev/null; then
        localedef -c -i ru_RU -f UTF-8 ru_RU.UTF-8 >/dev/null 2>&1 || true
    fi
    if command -v locale-gen >/dev/null 2>&1; then
        locale-gen ru_RU.UTF-8 >/dev/null 2>&1 || true
    fi
    if command -v control >/dev/null 2>&1; then
        control locale ru_RU.UTF-8 >/dev/null 2>&1 || true
    fi
fi

if locale -a 2>/dev/null | grep -qi '^ru_RU'; then
    export LANG=ru_RU.UTF-8
    export LC_ALL=ru_RU.UTF-8
else
    export LANG=C.UTF-8
    export LC_ALL=C.UTF-8
fi

# =========================================================================
# УСТАНОВКА РУССКОГО ЯЗЫКА (вызывается из пункта 1)
# =========================================================================
install_russian_locale() {
    echo ""
    echo "[*] Установка русского языка..."
    apt-get update -y
    apt-get install -y glibc-locales 2>/dev/null || \
        apt-get install -y glibc-locales-i18n 2>/dev/null || true

    if [ -f /usr/share/i18n/SUPPORTED ] && \
       grep -q 'ru_RU\.UTF-8' /usr/share/i18n/SUPPORTED; then
        localedef -c -i ru_RU -f UTF-8 ru_RU.UTF-8 2>/dev/null || true
    fi
    if command -v locale-gen >/dev/null 2>&1; then
        locale-gen ru_RU.UTF-8 2>/dev/null || true
    fi
    if command -v control >/dev/null 2>&1; then
        control locale ru_RU.UTF-8 2>/dev/null || true
    fi

    export LANG=ru_RU.UTF-8
    export LC_ALL=ru_RU.UTF-8

    # Персистентность локали
    if [ -f /etc/sysconfig/i18n ]; then
        sed -i '/^LANG=/d;/^LC_ALL=/d;/^SUPPORTED=/d' /etc/sysconfig/i18n
        {
            echo 'LANG=ru_RU.UTF-8'
            echo 'LC_ALL=ru_RU.UTF-8'
            echo 'SUPPORTED=ru_RU.UTF-8'
        } >> /etc/sysconfig/i18n
    else
        mkdir -p /etc/sysconfig
        printf 'LANG=ru_RU.UTF-8\nLC_ALL=ru_RU.UTF-8\nSUPPORTED=ru_RU.UTF-8\n' > /etc/sysconfig/i18n
    fi

    # Шрифт консоли
    if [ -f /etc/sysconfig/consolefont ]; then
        sed -i '/^SYSFONT=/d;/^SYSFONTACM=/d' /etc/sysconfig/consolefont
        echo 'SYSFONT=UniCyr_8x16' >> /etc/sysconfig/consolefont
        echo 'SYSFONTACM=utf-8' >> /etc/sysconfig/consolefont
    else
        mkdir -p /etc/sysconfig
        printf 'SYSFONT=UniCyr_8x16\nSYSFONTACM=utf-8\n' > /etc/sysconfig/consolefont
    fi

    command -v setfont >/dev/null 2>&1 && setfont UniCyr_8x16 2>/dev/null || true
    command -v localectl >/dev/null 2>&1 && localectl set-locale LANG=ru_RU.UTF-8 2>/dev/null || true
    command -v localectl >/dev/null 2>&1 && localectl set-keymap ru 2>/dev/null || true

    if locale -a 2>/dev/null | grep -qi '^ru_RU'; then
        echo "[+] Русский язык установлен: LANG=ru_RU.UTF-8"
    else
        echo "[!] Не удалось установить русскую локаль. Проверьте apt-репозитории."
    fi
}

# =========================================================================
# ПУНКТ 1: ТЕСТ РУССКОГО ЯЗЫКА
# =========================================================================
russian_test() {
    echo ""
    echo "════════════════════════════════════════════════════════════"
    echo "  ТЕСТ РУССКОГО ЯЗЫКА / RUSSIAN RELEVANCE TEST"
    echo "════════════════════════════════════════════════════════════"
    echo ""
    echo "  Тестовая строка / Test line:"
    echo "    >>> Вы видите русский язык в этой строке? <<<"
    echo "    >>> Do you see Russian in this line? <<<"
    echo ""
    echo "  Если вы видите нормальную кириллицу (не ????? и не ÐÐ°Ð·):"
    echo "      → нажмите Enter для возврата в меню."
    echo ""
    echo "  Если вы видите кракозябры / If you see garbled text:"
    echo "      → нажмите 'l' (L) для установки русского языка."
    echo ""
    printf "> "
    read -r ans
    case "$ans" in
        l|L)
            install_russian_locale
            echo ""
            echo "  Проверьте снова:"
            echo "    >>> Вы видите русский язык в этой строке? <<<"
            echo ""
            printf "Нажмите Enter для возврата... "
            read -r _
            ;;
        *)
            echo ""
            echo "  OK — русский отображается корректно."
            ;;
    esac
}

# =========================================================================
# ПУНКТ 9: ТАБЛИЦА МОСТОВ PROXMOX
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
# ПУНКТ 3: ГАЙД ПО ПРОВЕРКЕ МОДУЛЯ 1
# =========================================================================
show_check_mod1() {
    local m
    echo ""
    echo "═══ ПРОВЕРКА МОДУЛЯ 1 ═══"
    echo "Выберите машину:"
    echo "  1. ISP"
    echo "  2. HQ-RTR"
    echo "  3. BR-RTR"
    echo "  4. HQ-SRV"
    echo "  5. HQ-CLI"
    echo "  6. BR-SRV"
    echo "  7. BR-FW"
    echo "  0. Назад"
    printf "> "
    read -r m
    case "$m" in
        1) cat <<'EOF'

── Проверка ISP (Модуль 1) ──
  ip a                          # ens19/20/21 — IP-адреса
  ip r                          # default через vmbr0
  ping <HQ_RTR_EXT_IP>          # доступность HQ-RTR
  ping <BR_RTR_EXT_IP>          # доступность BR-RTR
  sysctl net.ipv4.ip_forward    # = 1
  systemctl is-active frr       # active
  vtysh -c "show ip route"      # маршруты FRR (если используется)
  iptables -t nat -L -n -v      # правила NAT
EOF
            ;;
        2) cat <<'EOF'

── Проверка HQ-RTR (Модуль 1) ──
  ip a                          # ens19 (внешний), ens20 (LAN)
  ip r                          # default через ISP
  ping <ISP_IP>                 # доступность ISP
  ping <HQ_SRV_IP>              # доступность HQ-SRV (LAN)
  ping <HQ_CLI_IP>              # доступность HQ-CLI (LAN)
  cat /etc/net/ifaces/ens19/resolv.conf   # DNS → HQ-SRV
  iptables -t nat -L PREROUTING -n -v     # DNAT правила
  iptables -t nat -L POSTROUTING -n -v    # MASQUERADE
  sysctl net.ipv4.ip_forward              # = 1
  systemctl is-active frr dhcpd
EOF
            ;;
        3) cat <<'EOF'

── Проверка BR-RTR (Модуль 1) ──
  ip a                          # ens19 (внешний), ens20 (LAN)
  ip r                          # default через ISP
  ping <ISP_IP>                 # доступность ISP
  ping <BR_SRV_IP>              # доступность BR-SRV (LAN)
  cat /etc/net/ifaces/ens19/resolv.conf   # DNS → HQ-SRV
  iptables -t nat -L PREROUTING -n -v     # DNAT правила
  iptables -t nat -L POSTROUTING -n -v    # MASQUERADE
  sysctl net.ipv4.ip_forward              # = 1
  systemctl is-active frr dhcpd
EOF
            ;;
        4) cat <<'EOF'

── Проверка HQ-SRV (Модуль 1) ──
  ip a                          # ens19 — IP в LAN HQ-SRV
  ip r                          # default через HQ-RTR
  ping <HQ_RTR_IP>              # доступность шлюза
  ping <ISP_IP>                 # доступность ISP
  cat /etc/resolv.conf          # DNS → 127.0.0.1 (BIND)
  systemctl is-active bind
  host -t A <DOMAIN> 127.0.0.1
  host -t SRV _ldap._tcp.<DOMAIN> 127.0.0.1
EOF
            ;;
        5) cat <<'EOF'

── Проверка HQ-CLI (Модуль 1) ──
  ip a                          # ens19 — IP в LAN HQ-CLI
  ip r                          # default через HQ-RTR
  ping <HQ_RTR_IP>              # доступность шлюза
  ping <HQ_SRV_IP>              # доступность HQ-SRV
  ping <ISP_IP>                 # доступность ISP
  cat /etc/resolv.conf          # DNS → HQ-SRV
  ping web.<DOMAIN>             # (после развёртывания веба)
EOF
            ;;
        6) cat <<'EOF'

── Проверка BR-SRV (Модуль 1) ──
  ip a                          # ens19 — IP в LAN BR-SRV
  ip r                          # default через BR-RTR
  ping <BR_RTR_IP>              # доступность шлюза
  ping <ISP_IP>                 # доступность ISP
  cat /etc/resolv.conf          # DNS → HQ-SRV
EOF
            ;;
        7) cat <<'EOF'

── Проверка BR-FW (Модуль 1) ──
  ip a                          # ens19 (к BR-RTR), ens20 (к BR-SRV)
  ip r                          # default через BR-RTR
  ping <BR_RTR_IP>              # доступность BR-RTR
  ping <BR_SRV_IP>              # доступность BR-SRV
  iptables -L -n -v             # правила фильтрации
  sysctl net.ipv4.ip_forward    # = 1 (если маршрутизирует)
EOF
            ;;
        0) return ;;
        *) echo "Неверный выбор." ;;
    esac
    echo ""
    printf "Нажмите Enter для возврата... "
    read -r _
}

# =========================================================================
# ПУНКТ 5: ГАЙД ПО ПРОВЕРКЕ МОДУЛЯ 2
# =========================================================================
show_check_mod2() {
    local m
    echo ""
    echo "═══ ПРОВЕРКА МОДУЛЯ 2 ═══"
    echo "Выберите машину:"
    echo "  1. ISP"
    echo "  2. HQ-RTR"
    echo "  3. BR-RTR"
    echo "  4. HQ-SRV"
    echo "  5. BR-SRV"
    echo "  6. HQ-CLI"
    echo "  0. Назад"
    printf "> "
    read -r m
    case "$m" in
        1) cat <<'EOF'

── Проверка ISP (Модуль 2) ──
  chronyc -n tracking             # Leap status = Normal, Stratum = 5
  chronyc -n sources              # источник (или local stratum)
  systemctl is-active nginx
  ss -tln | grep ':80 '           # Nginx слушает 80
  cat /etc/nginx/sites-available.d/proxy.conf
  cat /etc/nginx/.htpasswd        # файл Basic Auth
  curl -I -H "Host: web.<DOMAIN>" http://127.0.0.1/
                                    # ожидаем 401 (без пароля)
  curl -I -u WEB:P@ssw0rd -H "Host: web.<DOMAIN>" http://127.0.0.1/
                                    # ожидаем 200/301/302
  curl -I -H "Host: docker.<DOMAIN>" http://127.0.0.1/
                                    # ожидаем 200/301/302
EOF
            ;;
        2) cat <<'EOF'

── Проверка HQ-RTR (Модуль 2) ──
  cat /etc/net/ifaces/ens19/resolv.conf    # DNS → HQ-SRV + 77.88.8.7
  getent ahostsv4 hq-srv.<DOMAIN>           # должен резолвиться
  iptables -t nat -L PREROUTING -n -v       # DNAT: 8080→HQ-SRV:80, 2027→HQ-SRV:2027
  iptables -t nat -L POSTROUTING -n -v      # MASQUERADE
  sysctl net.ipv4.ip_forward                # = 1
  chronyc -n tracking                       # если настроен
EOF
            ;;
        3) cat <<'EOF'

── Проверка BR-RTR (Модуль 2) ──
  chronyc -n tracking                       # синхронизирован с ISP
  chronyc -n sources                        # видит ISP
  cat /etc/net/ifaces/ens19/resolv.conf     # DNS → HQ-SRV
  getent ahostsv4 hq-srv.<DOMAIN>           # должен резолвиться
  iptables -t nat -L PREROUTING -n -v       # DNAT: 8080→BR-SRV:8080, 2027→BR-SRV:2027
  iptables -t nat -L POSTROUTING -n -v      # MASQUERADE
  sysctl net.ipv4.ip_forward                # = 1
EOF
            ;;
        4) cat <<'EOF'

── Проверка HQ-SRV (Модуль 2) ──
  # DNS
  host -t SRV _ldap._tcp.<DOMAIN> 127.0.0.1
  host -t SRV _kerberos._tcp.<DOMAIN> 127.0.0.1
  host -t TXT _kerberos.<DOMAIN> 127.0.0.1
  systemctl is-active bind

  # RAID
  mdadm --detail /dev/md0
  cat /proc/mdstat
  df -h /raid
  mount | grep /raid

  # NFS
  exportfs -s
  showmount -e 127.0.0.1
  systemctl is-active nfs-server

  # Chrony
  chronyc -n tracking

  # Web
  systemctl is-active httpd2 mariadb
  curl http://127.0.0.1:<WEB_PORT>/
  mysql -u <WEB_DB_USER> -p<PASS> -e "SHOW DATABASES;"
EOF
            ;;
        5) cat <<'EOF'

── Проверка BR-SRV (Модуль 2) ──
  # Samba DC
  samba-tool domain level show
  samba-tool domain passwordsettings show
  samba-tool group listmembers hq
  samba-tool user list | grep hquser

  # DNS
  host -t A hq-srv.<DOMAIN> 127.0.0.1
  systemctl is-active samba

  # Chrony
  chronyc -n tracking

  # Docker
  systemctl is-active docker
  docker ps
  docker compose -f /root/testapp/compose.yaml ps
  curl http://127.0.0.1:<DOCKER_PORT>/

  # Ansible
  cd /etc/ansible
  ansible all -m ping
  ansible all -m command -a 'hostname'
  cat /etc/ansible/hosts
EOF
            ;;
        6) cat <<'EOF'

── Проверка HQ-CLI (Модуль 2) ──
  # DNS
  cat /etc/resolv.conf
  getent ahostsv4 br-srv.<DOMAIN>

  # Chrony
  chronyc -n tracking

  # NFS
  mount | grep nfs
  showmount -e <HQ_SRV_IP>
  ls /mnt/nfs

  # Браузер
  rpm -q yandex-browser-stable || rpm -q yandex-browser

  # Домен
  systemctl is-active sssd winbind
  id hquser1
  su - hquser1 -c 'whoami'
  wbinfo -u 2>/dev/null | head

  # Sudo
  su - hquser1
  sudo cat /etc/hostname
  sudo -l
EOF
            ;;
        0) return ;;
        *) echo "Неверный выбор." ;;
    esac
    echo ""
    printf "Нажмите Enter для возврата... "
    read -r _
}

# =========================================================================
# ПУНКТ 7: ГАЙД ПО ПРОВЕРКЕ МОДУЛЯ 3
# =========================================================================
show_check_mod3() {
    local m
    echo ""
    echo "═══ ПРОВЕРКА МОДУЛЯ 3 ═══"
    echo "Выберите машину:"
    echo "  1. HQ-SRV"
    echo "  2. ISP"
    echo "  3. BR-SRV"
    echo "  4. HQ-CLI"
    echo "  0. Назад"
    printf "> "
    read -r m
    case "$m" in
        1) cat <<'EOF'

── Проверка HQ-SRV (Модуль 3) ──
  systemctl is-active cups        # CUPS
  ss -tln | grep ':631 '          # CUPS слушает 631
  systemctl is-active cyberbackup 2>/dev/null || true
  ss -tln | grep ':9877 '         # CyberBackup
  curl -kI https://127.0.0.1:9877/
  curl http://127.0.0.1:<WEB_PORT>/
  host -t A hq-srv.<DOMAIN> 127.0.0.1
EOF
            ;;
        2) cat <<'EOF'

── Проверка ISP (Модуль 3) ──
  # Проксирование сервисов Модуля 3
  cat /etc/nginx/sites-available.d/proxy.conf | grep -E 'server_name|proxy_pass'
  curl -kI https://cups.<DOMAIN>/ 2>/dev/null || true
  curl -kI https://backup.<DOMAIN>/ 2>/dev/null || true
  chronyc -n tracking
EOF
            ;;
        3) cat <<'EOF'

── Проверка BR-SRV (Модуль 3) ──
  samba-tool domain level show
  docker ps
  cd /etc/ansible && ansible all -m ping
  chronyc -n tracking
EOF
            ;;
        4) cat <<'EOF'

── Проверка HQ-CLI (Модуль 3) ──
  id hquser1
  sudo -l -U hquser1
  lpstat -h <HQ_SRV_IP>:631 -p 2>/dev/null || lpstat -r
  yandex-browser-stable --version 2>/dev/null || yandex-browser --version 2>/dev/null
  curl -kI https://<HQ_SRV_IP>:9877/
  curl -I http://web.<DOMAIN>/ -u WEB:P@ssw0rd 2>/dev/null || true
EOF
            ;;
        0) return ;;
        *) echo "Неверный выбор." ;;
    esac
    echo ""
    printf "Нажмите Enter для возврата... "
    read -r _
}

# =========================================================================
# ПУНКТ 8: ОЧИСТКА МУСОРА И ПЕРЕЗАГРУЗКА
# =========================================================================
cleanup_and_reboot() {
    echo ""
    echo "════════════════════════════════════════════════════════════"
    echo "  ОЧИСТКА ВРЕМЕННЫХ ФАЙЛОВ И ПЕРЕЗАГРУЗКА"
    echo "════════════════════════════════════════════════════════════"
    echo ""

    echo "[*] Очистка /tmp..."
    rm -rf /tmp/mod1_* /tmp/mod2_* /tmp/mod3_* 2>/dev/null
    rm -rf /tmp/sshd_check_err /tmp/ansible_* 2>/dev/null
    rm -rf /tmp/tmp.* 2>/dev/null

    echo "[*] Очистка Ansible retry-файлов..."
    find /etc/ansible -name "*.retry" -delete 2>/dev/null
    find /root -maxdepth 3 -name "*.retry" -delete 2>/dev/null

    echo "[*] Очистка истории команд..."
    history -c 2>/dev/null || true
    [ -f ~/.bash_history ] && cat /dev/null > ~/.bash_history

    echo "[*] Очистка отчётов и памяток..."
    rm -f /root/*.log /root/*.txt /root/HQ-CLI-MEMO.txt 2>/dev/null
    rm -f /root/*report*.txt /root/*report*.log 2>/dev/null

    echo "[*] Очистка старых ansible-логов..."
    rm -rf /root/.ansible/tmp/* 2>/dev/null
    rm -rf /var/log/ansible* 2>/dev/null

    echo ""
    echo "[+] Очистка завершена."
    echo ""
    echo "════════════════════════════════════════════════════════════"
    echo "  ЧТО ПРОВЕРИТЬ ПЕРЕД СДАЧЕЙ"
    echo "════════════════════════════════════════════════════════════"
    cat <<'EOF'

1. ПРОВЕРИТЬ РАБОТУ:
   systemctl --failed              # упавшие сервисы
   journalctl -p err -b            # ошибки с момента загрузки
   dmesg | grep -iE 'error|fail'   # ошибки ядра

2. УДАЛИТЬ ОСТАТКИ (если что-то осталось):
   ls /tmp/*                        # временные файлы
   ls /root/*.log /root/*.txt       # логи/отчёты
   ls /root/HQ-CLI-MEMO.txt         # памятка (если была)
   ls /etc/ansible/*.retry          # retry-файлы Ansible

3. НЕ УДАЛЯТЬ (нужно для повторного запуска):
   /root/.mod2_profile.env         # профиль конфигурации
   /etc/ansible/hosts              # инвентарь Ansible
   /etc/ansible/ansible.cfg        # конфиг Ansible
   /root/.ssh/ansible*             # ключ Ansible

4. ОЧИСТИТЬ ВРУЧНУЮ (опционально):
   history -c && > ~/.bash_history            # история bash
   journalctl --vacuum-time=1d                # старые journal-логи
   rm -rf ~/.cache/*                          # кэш (осторожно!)

5. ЕСЛИ НУЖНО СОХРАНИТЬ КОНФИГ:
   tar czf /root/backup_$(date +%F).tar.gz \
       /etc/ansible /etc/nginx /etc/samba \
       /etc/net /etc/chrony.conf \
       /etc/sssd/sssd.conf /etc/krb5.conf 2>/dev/null || true

EOF
    echo "════════════════════════════════════════════════════════════"
    echo ""
    printf "Перезагрузить сейчас? [y/N]: "
    read -r ans
    case "$ans" in
        y|Y|yes|д|да)
            echo "Перезагрузка..."
            sleep 1
            reboot
            ;;
        *)
            echo "Отменено. Перезагрузитесь вручную: reboot"
            ;;
    esac
}

# =========================================================================
# УСТАНОВКА ЗАВИСИМОСТЕЙ ПЕРЕД ЗАПУСКОМ МОДУЛЯ
# =========================================================================
install_deps_for_module() {
    local module_num="$1"
    echo ""
    echo "[*] Установка зависимостей для Модуля ${module_num}..."
    apt-get update -y >/dev/null 2>&1 || true

    case "$module_num" in
        1)
            apt-get install -y iproute2 iptables bind bind-utils dhcp-server \
                frr openssh-server sudo systemd-timesyncd iputils procps \
                openvswitch curl
            ;;
        2)
            apt-get install -y sshpass chrony nginx openssl iptables mdadm \
                nfs-server nfs-utils nfs-clients rpcbind apache2 \
                apache2-mod_php8.3 php8.3-mysqlnd-mysqli mariadb-server \
                task-samba-dc ansible docker-engine docker-compose-v2 \
                task-auth-ad-sssd

            if [ "$(hostname -s 2>/dev/null || hostname)" = "hq-cli" ]; then
                apt-get install -y yandex-browser-stable 2>/dev/null || \
                    apt-get install -y yandex-browser 2>/dev/null || true
            fi
            ;;
        3)
            apt-get install -y task-samba-dc task-auth-ad-sssd samba-winbind \
                samba-winbind-clients mdadm e2fsprogs nfs-server nfs-utils \
                nfs-clients rpcbind chrony ansible openssh-clients sshpass \
                docker-engine docker-compose-v2 apache2 mariadb-server \
                apache2-mod_php8.3 php8.3-mysqlnd-mysqli yandex-browser-stable \
                2>/dev/null || apt-get install -y yandex-browser 2>/dev/null || true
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
        printf '\n'
        cat <<'EOF'
╔══════════════════════════════════════════════════════════════════════╗
║                       ГЛАВНОЕ МЕНЮ (МОДУЛИ 1-3)                      ║
╠══════════════════════════════════════════════════════════════════════╣
║  1. Russian. Relevance test:                                         ║
║     «Вы видите русский язык в этой строке?»                          ║
║     If not — click 1 for download.                                   ║
║                                                                      ║
║  2. Mod 1. ISP → HQ-RTR → BR-RTR → HQ-SRV → HQ-CLI → BR-FW → BR-SRV  ║
║  3. Mod 1. Проверка — Guide for <machine>                            ║
║                                                                      ║
║  4. Mod 2. ISP → HQ-RTR → BR-RTR → HQ-SRV → BR-SRV → HQ-CLI          ║
║  5. Mod 2. Проверка — Guide for <machine>                            ║
║                                                                      ║
║  6. Mod 3. HQ-SRV → ISP → BR-SRV → HQ-CLI                            ║
║  7. Mod 3. Проверка — Guide for <machine>                            ║
║                                                                      ║
║  8. Reboot. Delete all logs and junk.                                ║
║  9. Proxmox bridge table.                                            ║
║  0. Exit.                                                            ║
╚══════════════════════════════════════════════════════════════════════╝
EOF
        printf "Выбор: "
        read -r choice || return 1

        case "$choice" in
            1) russian_test ;;
            2) install_deps_for_module 1
               source <(curl -sL clck.ru/3X7bsN) ;;
            3) show_check_mod1 ;;
            4) install_deps_for_module 2
               source <(curl -sL clck.ru/3X9Hae) ;;
            5) show_check_mod2 ;;
            6) install_deps_for_module 3
               source <(curl -sL clck.ru/3XPtw2) ;;
            7) show_check_mod3 ;;
            8) cleanup_and_reboot ;;
            9) show_bridge_table ;;
            0) return 0 ;;
            *) echo "Неверный ввод. Введите 1-9 или 0." ;;
        esac
    done
}

launcher_menu "$@"
