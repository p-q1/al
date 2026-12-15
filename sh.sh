#!/bin/bash

if [ -n "${BASH_VERSION:-}" ] && [ "${BASH_SOURCE[0]:-}" = "$0" ]; then
    echo "Ошибка запуска: используйте source <(curl -sL ...)"
    return 1 2>/dev/null || exit 1
fi

# ---------- TUI-таблица мостов Proxmox ----------
show_bridge_table() {
    printf '\n\033[1;36m╔══════════════════════════════════════════════════════════════════════════════════════════════╗\033[0m\n'
    printf '\033[1;36m║                          ТАБЛИЦА МОСТОВ PROXMOX (ПРОВЕРЬТЕ ПЕРЕД РАБОТОЙ!)                    ║\033[0m\n'
    printf '\033[1;36m╠════╦═══════════════════════╦══════════════════════╦══════════════════════════════════════════╣\033[0m\n'
    printf '\033[1;36m║ №  ║ Мост (Proxmox)        ║ Подсеть              ║ Кого подключаем (net0, net1 и т.д.)      ║\033[0m\n'
    printf '\033[1;36m╠════╬═══════════════════════╬══════════════════════╬══════════════════════════════════════════╣\033[0m\n'
    printf '\033[0m║ 1  ║ vmbr0 (NAT/Bridge)    ║ Ваша сеть            ║ ISP (net0)                               ║\033[0m\n'
    printf '\033[0m║ 2  ║ vmbr1                 ║ 172.16.30.0/28       ║ ISP (net1), HQ-RTR (net0)                ║\033[0m\n'
    printf '\033[0m║ 3  ║ vmbr2                 ║ 172.16.40.0/28       ║ ISP (net2), BR-RTR (net0)                ║\033[0m\n'
    printf '\033[0m║ 4  ║ vmbr3                 ║ 192.168.100.0/27     ║ HQ-RTR (net1 - ens20), HQ-SRV (net0)     ║\033[0m\n'
    printf '\033[0m║ 5  ║ vmbr4                 ║ 192.168.200.0/28     ║ HQ-RTR (net2 - ens21), HQ-CLI (net0)     ║\033[0m\n'
    printf '\033[0m║ 6  ║ vmbr5                 ║ 192.168.30.0/30      ║ BR-RTR (net1 - ens20), BR-FW (net0)      ║\033[0m\n'
    printf '\033[0m║ 7  ║ vmbr6                 ║ 192.168.0.0/28       ║ BR-FW (net1 - ens20), BR-SRV (net0)      ║\033[0m\n'
    printf '\033[1;36m╚════╩═══════════════════════╩══════════════════════╩══════════════════════════════════════════╝\033[0m\n'
    echo ""
}

# ---------- Краткий гайд по тестированию ----------
show_testing_guide() {
    printf '\n\033[1;33m╔══════════════════════════════════════════════════════════════════════════════════════════════╗\033[0m\n'
    printf '\033[1;33m║                    КРАТКИЙ ГАЙД ПО ТЕСТИРОВАНИЮ (ПО ЗАДАНИЯМ)                                ║\033[0m\n'
    printf '\033[1;33m╠══════════════════════════════════════════════════════════════════════════════════════════════╣\033[0m\n'
    echo -e "\033[1mЗадание 1 (Сеть и маршрутизация):\033[0m"
    echo "  • На ISP: ip a (ens19/20/21), ping 172.16.1.2, ping 172.16.2.2"
    echo "  • На HQ-RTR: ip r, ping 172.16.1.1, ping 192.168.100.2"
    echo "  • На BR-RTR: ip r, ping 172.16.2.1, ping 192.168.0.2"
    echo -e "\033[1mЗадание 2 (RAID + NFS на HQ-SRV):\033[0m"
    echo "  • На HQ-SRV: mdadm --detail /dev/md0, df -h /raid, exportfs -s"
    echo "  • На HQ-CLI: showmount -e hq-srv.au-team.irpo, mount | grep nfs"
    echo -e "\033[1mЗадание 3 (Samba DC + пользователи):\033[0m"
    echo "  • На BR-SRV: samba-tool domain level show, samba-tool group listmembers hq"
    echo "  • На HQ-CLI: wbinfo -u (или getent passwd hquser1), id hquser1"
    echo -e "\033[1mЗадание 4 (Chrony):\033[0m"
    echo "  • На всех: chronyc -n sources, chronyc -n tracking (Leap status = Normal)"
    echo -e "\033[1mЗадание 5 (SSH и Ansible):\033[0m"
    echo "  • На HQ-SRV: ansible all -m ping (из /etc/ansible)"
    echo -e "\033[1mЗадание 6 (Docker):\033[0m"
    echo "  • На BR-SRV: docker ps, curl http://localhost:8080"
    echo -e "\033[1mЗадание 7 (Веб-приложение):\033[0m"
    echo "  • На HQ-SRV: curl http://127.0.0.1:80"
    echo "  • С ISP: curl -u WEB:P@ssw0rd http://web.au-team.irpo"
    echo -e "\033[1;33m╚══════════════════════════════════════════════════════════════════════════════════════════════╝\033[0m\n"
}

# ---------- Установка зависимостей для каждого модуля ----------
install_deps_for_module() {
    local module_num="$1"
    apt-get update -y >/dev/null 2>&1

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

            # Для HQ-CLI дополнительно yandex-browser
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
}

# ---------- Основное меню ----------
launcher_menu() {
    if [ -n "${BASH_VERSION:-}" ]; then
        set -u
        trap 'set +u' RETURN
    fi

    if [ "${EUID:-$(id -u)}" -ne 0 ]; then
        echo "Нужны права root (sudo -i)"
        return 1
    fi

    if ! command -v curl >/dev/null 2>&1; then
        echo "Ошибка: curl не установлен (apt-get update && apt-get install -y curl)"
        return 1
    fi

    local choice=""

    while true; do
        echo ""
        echo "╔══════════════════════════════════════════════╗"
        echo "║        ГЛАВНОЕ МЕНЮ (МОДУЛИ 1-3)            ║"
        echo "╠══════════════════════════════════════════════╣"
        echo "║  1 - Модуль 1 (Сеть, маршрутизация)         ║"
        echo "║  2 - Модуль 2 (AD, RAID, NFS, Web, Docker)  ║"
        echo "║  3 - Модуль 3 (Интеграция и сервисы)        ║"
        echo "╠══════════════════════════════════════════════╣"
        echo "║  8 - Показать таблицу мостов Proxmox        ║"
        echo "║  9 - Гайд по тестированию                   ║"
        echo "║  0 - Выход                                  ║"
        echo "╚══════════════════════════════════════════════╝"
        printf "Выберите действие: "
        read -r choice || return 1

        case "$choice" in
            1|2|3) break ;;
            8) show_bridge_table; continue ;;
            9) show_testing_guide; continue ;;
            0) return 0 ;;
            *) echo "Неверный ввод. Введите 1, 2, 3, 8, 9 или 0." ;;
        esac
    done

    # Устанавливаем зависимости перед запуском выбранного модуля
    install_deps_for_module "$choice"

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
