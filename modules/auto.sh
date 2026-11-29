
#!/usr/bin/env bash
# ReyCode Pterodactyl Installer - Full install orchestrator

PANEL_DIR="/var/www/pterodactyl"
MODULE_DIR="${MODULE_DIR:-$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)}"

auto_log() {
    printf '[%s] %s\n' "$1" "$2"
}

auto_require_root() {
    [[ "$EUID" -eq 0 ]] || {
        auto_log ERROR "Jalankan sebagai root."
        return 1
    }

    [[ -f /etc/os-release ]] || return 1
    . /etc/os-release

    [[ "${ID:-}" == "ubuntu" ]] || {
        auto_log ERROR "Full Install hanya mendukung Ubuntu."
        return 1
    }

    command -v systemctl >/dev/null 2>&1 || return 1
}

auto_check_fresh_state() {
    if [[ -e "$PANEL_DIR" ]]; then
        auto_log ERROR "Panel sudah ada. Full Install dibatalkan."
        auto_log INFO "Data lama tidak akan ditimpa."
        return 1
    fi

    if systemctl list-unit-files wings.service --no-legend 2>/dev/null |
        grep -q '^wings\.service'; then
        auto_log ERROR "Service Wings sudah terdaftar."
        return 1
    fi
}

auto_install() {
    auto_require_root || return 1
    auto_check_fresh_state || return 1

    local installer_module="$MODULE_DIR/installer.sh"

    [[ -f "$installer_module" ]] || {
        auto_log ERROR "Modul installer tidak ditemukan."
        return 1
    }

    # shellcheck source=/dev/null
    source "$installer_module"

    declare -F installer_run_panel_wings >/dev/null 2>&1 || {
        auto_log ERROR "Fungsi installer tidak tersedia."
        return 1
    }

    echo
    echo "========== REYCODE FULL INSTALL =========="
    echo "Target: Panel + Wings pada VPS yang sama"
    echo "OS    : Ubuntu"
    echo
    echo "Installer ini menggunakan proyek pihak ketiga."
    echo "Versi upstream dikunci dan diverifikasi hash."
    echo
    echo "Pilih opsi 2 pada menu upstream:"
    echo "Install Panel + Wings."
    echo
    echo "Proses masih interaktif. Periksa setiap prompt"
    echo "domain, email, database, dan SSL."
    echo

    local confirm
    read -r -p "Lanjutkan instalasi? [y/N]: " confirm

    case "$confirm" in
        y|Y|yes|YES) ;;
        *)
            auto_log INFO "Instalasi dibatalkan."
            return 0
            ;;
    esac

    if ! installer_run_panel_wings; then
        auto_log ERROR "Installer Panel/Wings gagal atau dihentikan."
        return 1
    fi

    echo
    auto_log INFO "Memeriksa hasil instalasi..."

    if [[ ! -f "$PANEL_DIR/artisan" || ! -f "$PANEL_DIR/.env" ]]; then
        auto_log ERROR "Panel belum terdeteksi lengkap."
        return 1
    fi

    if ! systemctl is-active --quiet wings; then
        auto_log ERROR "Wings belum aktif."
        echo "Periksa: journalctl -u wings -n 100 --no-pager"
        return 1
    fi

    auto_log OK "Panel terdeteksi dan Wings aktif."
    auto_log INFO "Location, Node, Allocation, Egg, dan API keys belum dibuat."
    auto_log INFO "Provisioning API menjadi tahap berikutnya."
}
