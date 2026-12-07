#!/bin/bash
# Меню удалённого запуска модулей 1-3

launcher_menu() {
    local choice=""

    # Проверка наличия curl
    if ! command -v curl >/dev/null 2>&1; then
        echo "Ошибка: curl не установлен (apt-get update && apt-get install -y curl)"
        return 1
    fi

    while true; do
        echo ""
        echo "1 - Модуль 1"
        echo "2 - Модуль 2"
        echo "3 - Модуль 3"
        echo "0 - Выход"
        echo ""
        read -r -p "Выберите модуль: " choice

        case "$choice" in
            1) source <(curl -sL clck.ru/3X7bsN); break ;;
            2) source <(curl -sL clck.ru/3X9Hae); break ;;
            3) source <(curl -sL clck.ru/3XPtw2); break ;;
            0) return 0 ;;
            *) echo "Неверный ввод. Введите 1, 2, 3 или 0." ;;
        esac
    done
}

launcher_menu "$@"
