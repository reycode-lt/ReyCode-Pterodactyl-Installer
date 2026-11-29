

#!/usr/bin/env bash

# ==========================================================
# ReyCode Pterodactyl Installer
# AUTO INSTALL ENGINE
# ==========================================================

PANEL_DIR="/var/www/pterodactyl"
EGG_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/eggpanel"

DEFAULT_EMAIL="admin@reycode.web.id"
DEFAULT_LOCATION="Singapore"
DEFAULT_NODE_NAME="Node By ReyCodeBot"
DEFAULT_NEST_NAME="ReyCodeBot Stack"
DEFAULT_PORTS="2000-2100"

AUTO_PANEL_INSTALLER="https://pterodactyl-installer.se"

# ----------------------------------------------------------
# Helpers
# ----------------------------------------------------------

auto_module() {
    local file="$1"
    local function="$2"

    local base
    base="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

    if [[ ! -f "$base/$file" ]]; then
        echo "[!] Modul tidak ditemukan: $file"
        return 1
    fi

    source "$base/$file"

    if ! declare -F "$function" >/dev/null; then
        echo "[!] Fungsi tidak ditemukan: $function"
        return 1
    fi

    "$function"
}

auto_require_root() {
    if [[ "$EUID" -ne 0 ]]; then
        echo "[!] Installer harus dijalankan sebagai root."
        return 1
    fi
}

auto_validate_domain() {
    local domain="$1"

    [[ "$domain" =~ ^([a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?\.)+[a-zA-Z]{2,63}$ ]]
}

auto_validate_number() {
    [[ "$1" =~ ^[0-9]+$ ]] && (( 10#$1 > 0 ))
}

auto_generate_password() {
    printf 'admin%s' "$(openssl rand -hex 3)"
}

# ----------------------------------------------------------
# VPS Location
# ----------------------------------------------------------

auto_detect_location() {
    local country=""

    if command -v curl >/dev/null 2>&1; then
        country="$(
            curl -fsSL --max-time 5 \
                "https://ipapi.co/country_name/" 2>/dev/null || true
        )"
    fi

    if [[ "$country" =~ ^[a-zA-Z[:space:]-]{2,40}$ ]]; then
        printf '%s' "$country"
    else
        printf '%s' "$DEFAULT_LOCATION"
    fi
}

# ----------------------------------------------------------
# Input
# ----------------------------------------------------------

auto_collect_config() {
    echo
    echo "========== REYCODE AUTO INSTALL =========="
    echo

    read -r -p "Domain Panel: " DOMAIN_PANEL
    read -r -p "Domain Node: " DOMAIN_NODE

    if ! auto_validate_domain "$DOMAIN_PANEL"; then
        echo "[!] Domain Panel tidak valid."
        return 1
    fi

    if ! auto_validate_domain "$DOMAIN_NODE"; then
        echo "[!] Domain Node tidak valid."
        return 1
    fi

    read -r -p "Email admin [$DEFAULT_EMAIL]: " ADMIN_EMAIL
    ADMIN_EMAIL="${ADMIN_EMAIL:-$DEFAULT_EMAIL}"

    if [[ ! "$ADMIN_EMAIL" =~ ^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$ ]]; then
        echo "[!] Email tidak valid."
        return 1
    fi

    read -r -p "RAM Node (MB): " NODE_RAM
    read -r -p "Disk Node (MB): " NODE_DISK

    if ! auto_validate_number "$NODE_RAM" ||
       ! auto_validate_number "$NODE_DISK"; then
        echo "[!] RAM dan Disk harus berupa angka positif."
        return 1
    fi

    NODE_LOCATION="$(auto_detect_location)"
    NODE_NAME="$DEFAULT_NODE_NAME"
    NEST_NAME="$DEFAULT_NEST_NAME"
    ALLOCATION_PORTS="$DEFAULT_PORTS"

    ADMIN_PASSWORD="$(auto_generate_password)"

    echo
    echo "========== KONFIGURASI =========="
    echo "Panel       : $DOMAIN_PANEL"
    echo "Node        : $DOMAIN_NODE"
    echo "Email       : $ADMIN_EMAIL"
    echo "Location    : $NODE_LOCATION"
    echo "RAM         : $NODE_RAM MB"
    echo "Disk        : $NODE_DISK MB"
    echo "Allocation  : $ALLOCATION_PORTS"
    echo "Admin       : admin"
    echo "Password    : dibuat otomatis"
    echo "================================"
    echo
}

# ----------------------------------------------------------
# Installer Preparation
# ----------------------------------------------------------

auto_check_system() {
    if [[ ! -f /etc/os-release ]]; then
        echo "[!] Sistem operasi tidak dikenali."
        return 1
    fi

    source /etc/os-release

    if [[ "${ID:-}" != "ubuntu" ]]; then
        echo "[!] Installer ini membutuhkan Ubuntu."
        return 1
    fi

    if ! command -v curl >/dev/null 2>&1; then
        echo "[!] curl belum tersedia."
        return 1
    fi

    if ! command -v openssl >/dev/null 2>&1; then
        echo "[!] openssl belum tersedia."
        return 1
    fi

    echo "[✓] Ubuntu terdeteksi: ${VERSION_ID:-unknown}"
}

# ----------------------------------------------------------
# Installer Entry
# ----------------------------------------------------------

auto_install_panel_wings() {
    echo
    echo "========== PANEL & WINGS =========="

    echo "[i] Mesin instalasi eksternal:"
    echo "$AUTO_PANEL_INSTALLER"

    echo
    echo "[!] Mesin instalasi otomatis belum diaktifkan."
    echo "[i] Installer perlu diverifikasi dan kompatibilitas"
    echo "    prompt-nya harus diuji sebelum dijalankan."
    echo "[i] Tidak ada perubahan sistem pada tahap ini."
}

# ----------------------------------------------------------
# Main
# ----------------------------------------------------------

auto_install() {
    auto_require_root || return 1
    auto_check_system || return 1
    auto_collect_config || return 1

    echo
    read -r -p "Mulai instalasi otomatis? [y/N]: " confirm

    case "$confirm" in
        y|Y|yes|YES) ;;
        *)
            unset ADMIN_PASSWORD
            echo "[i] Instalasi dibatalkan."
            return 0
            ;;
    esac

    auto_install_panel_wings

    echo
    echo "[i] Engine provisioning berikutnya akan menjalankan:"
    echo "    - Admin account"
    echo "    - Location dan Node"
    echo "    - Allocation"
    echo "    - Nest dan Egg"
    echo "    - Application API"
    echo "    - Client API"
    echo "    - Wings configuration"

    unset ADMIN_PASSWORD
}
