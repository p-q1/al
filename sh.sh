#!/bin/bash
# sh.sh — Main menu for stand management (ALT Linux)
# Run: source <(curl -sL clck.ru/3XVg8m)  or  bash sh.sh
# Modules are configured by external scripts via links.

# =========================================================================
# Module script links
# =========================================================================
readonly MOD1_URL="clck.ru/3X7bsN"
readonly MOD2_URL="clck.ru/3X9Hae"
readonly MOD3_URL="clck.ru/3XPtw2"

# =========================================================================
# Logging (no colors)
# =========================================================================
LOG_CTX="MAIN"
set_ctx() { LOG_CTX="$1"; }
log()  { printf '[%s] [%s] %s\n' "$(date '+%H:%M:%S')" "$LOG_CTX" "$*"; }
info() { printf '[%s] [%s] %s\n' "$(date '+%H:%M:%S')" "$LOG_CTX" "$*"; }
hint() { printf '  -> Hint: %s\n' "$*"; }
warn() { printf '[%s] [%s] [WARN] %s\n' "$(date '+%H:%M:%S')" "$LOG_CTX" "$*"; }
err()  { printf '[%s] [%s] [ERR] %s\n' "$(date '+%H:%M:%S')" "$LOG_CTX" "$*"; }

ask() { local v=""; read -r -p "$1 [$2]: " v; echo "${v:-$2}"; }
ask_yn() {
    local v=""
    while true; do
        read -r -p "$1 [$2]: " v; v="${v:-$2}"
        case "${v,,}" in
            y|yes) echo "y"; return 0 ;;
            n|no) echo "n"; return 0 ;;
            *) echo "Enter 'y' (yes) or 'n' (no)." >&2 ;;
        esac
    done
}

# =========================================================================
# Download and run external module script
# =========================================================================
run_external_module() {
    local url="$1" mod_name="$2"
    set_ctx "MOD:${mod_name}"

    info "Downloading Module ${mod_name} script..."
    local tmp_script
    tmp_script="$(mktemp "/tmp/mod${mod_name}_XXXXXX.sh")"

    if ! curl -fsSL "$url" -o "$tmp_script"; then
        err "Failed to download script from: $url"
        rm -f "$tmp_script"
        return 1
    fi

    if [ ! -s "$tmp_script" ]; then
        err "Downloaded script is empty: $url"
        rm -f "$tmp_script"
        return 1
    fi

    info "Module ${mod_name} script downloaded ($(wc -l < "$tmp_script") lines). Running..."
    # Run in current shell so the script can use functions/variables
    # shellcheck disable=SC1090
    if source "$tmp_script"; then
        log "Module ${mod_name} finished."
    else
        err "Module ${mod_name} script exited with error."
    fi

    rm -f "$tmp_script"
    return 0
}

# =========================================================================
# Cleanup and reboot
# =========================================================================
cleanup_and_reboot() {
    set_ctx "CLEANUP"
    info "Cleaning command history, logs and temp files..."
    rm -f /root/.bash_history /home/*/.bash_history 2>/dev/null || true
    history -c 2>/dev/null || true
    rm -rf /tmp/* /var/tmp/* 2>/dev/null || true
    journalctl --vacuum-time=1s >/dev/null 2>&1 || true
    rm -f /root/.mod2_profile.env 2>/dev/null || true

    if [ "$(ask_yn "Reboot now? (y/n)" "y")" = "y" ]; then
        reboot
    else
        log "Cleanup done without reboot."
    fi
}

# =========================================================================
# Proxmox bridge table
# =========================================================================
show_proxmox_bridges() {
    set_ctx "PROXMOX"
    echo "================================================================"
    echo " Interface / bridge table (Proxmox / ALT Linux)"
    echo "================================================================"
    if command -v brctl >/dev/null 2>&1; then
        brctl show 2>/dev/null || true
    fi
    ip -br link 2>/dev/null || ip -br a
    echo "----------------------------------------------------------------"
    ip -br -4 a 2>/dev/null || true
    echo "----------------------------------------------------------------"
    ip route 2>/dev/null || true
}

# =========================================================================
# Main menu
# =========================================================================
main_menu() {
    while true; do
        clear 2>/dev/null || true
        cat <<'MENU'

 1. Mod 1
 2. Mod 2
 3. Mod 3
 4. Reboot. Delete all logs and junk.
 5. Proxmox bridge table.
 0. Exit.
MENU
        local choice
        read -r -p "Choice: " choice || break
        case "$choice" in
            1)
                run_external_module "$MOD1_URL" "1"
                read -r -p "Press Enter to continue..." _
                ;;
            2)
                run_external_module "$MOD2_URL" "2"
                read -r -p "Press Enter to continue..." _
                ;;
            3)
                run_external_module "$MOD3_URL" "3"
                read -r -p "Press Enter to continue..." _
                ;;
            4)
                cleanup_and_reboot
                ;;
            5)
                show_proxmox_bridges
                read -r -p "Press Enter to continue..." _
                ;;
            0)
                echo "Exit."
                break
                ;;
            *)
                echo "Invalid choice: $choice"
                sleep 1
                ;;
        esac
    done
}

main_menu "$@"
