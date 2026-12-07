#!/bin/bash

# Защита от прямого запуска без source (в Bash, аналогично скрипту Модуля 1)
if [ -n "${BASH_VERSION:-}" ] && [ "${BASH_SOURCE[0]:-}" = "$0" ]; then
    echo "Ошибка запуска: используйте source <(curl -sL ...)"
    return 1 2>/dev/null || exit 1
fi

launcher_menu() {
    if [ -n "${BASH_VERSION:-}" ]; then
        set -u
        trap 'set +u' RETURN
    fi

    # Проверка прав root сразу при старте
    if [ "${EUID:-$(id -u)}" -ne 0 ]; then
        echo "Нужны права root (sudo -i)"
        return 1
    fi

    # Проверка наличия curl
    if ! command -v curl >/dev/null 2>&1; then
        echo "Ошибка: curl не установлен (apt-get update && apt-get install -y curl)"
        return 1
    fi

    local choice=""

    while true; do
        echo ""
        echo "1 - Модуль 1"
        echo "2 - Модуль 2"
        echo "3 - Модуль 3"
        echo "0 - Выход"
        echo ""
        # Переносимый ввод без read -p (работает одинаково в Bash и Zsh)
        printf "Выберите модуль: "
        read -r choice || return 1

        case "$choice" in
            1|2|3) break ;;
            0) return 0 ;;
            *) echo "Неверный ввод. Введите 1, 2, 3 или 0." ;;
        esac
    done

    # В Bash запускаем напрямую через source; из Zsh пробрасываем в Bash, т.к. модули написаны под Bash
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
