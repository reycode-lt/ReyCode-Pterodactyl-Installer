
#!/usr/bin/env bash

# ==========================================================
# ReyCode Pterodactyl Installer
# Module: API Key Manager
# ==========================================================

PANEL_DIR="/var/www/pterodactyl"
API_BACKUP_DIR="/var/backups/reycode-panel"

# ----------------------------------------------------------
# Helpers
# ----------------------------------------------------------

apikey_panel_exists() {
    [[ -f "$PANEL_DIR/artisan" && -f "$PANEL_DIR/.env" ]]
}

apikey_check_php() {
    command -v php >/dev/null 2>&1
}

apikey_check_artisan() {
    (
        cd "$PANEL_DIR" || exit 1
        php artisan --version >/dev/null 2>&1
    )
}

# ----------------------------------------------------------
# Diagnostics
# ----------------------------------------------------------

apikey_diagnostics() {
    echo
    echo "========== API DIAGNOSTICS =========="

    if ! apikey_panel_exists; then
        echo "[!] Panel belum ditemukan."
        return 1
    fi

    echo "[✓] Panel ditemukan"

    if apikey_check_php; then
        echo "[✓] PHP tersedia"
        php -v | head -n 1
    else
        echo "[!] PHP tidak ditemukan"
    fi

    if apikey_check_artisan; then
        echo "[✓] Laravel Artisan dapat dijalankan"
    else
        echo "[!] Laravel Artisan bermasalah"
    fi

    echo "====================================="
}

# ----------------------------------------------------------
# Backup
# ----------------------------------------------------------

apikey_backup_env() {
    if [[ ! -f "$PANEL_DIR/.env" ]]; then
        echo "[!] File .env tidak ditemukan."
        return 1
    fi

    local timestamp
    timestamp="$(date +%Y%m%d-%H%M%S)"

    mkdir -p "$API_BACKUP_DIR"

    local backup_file="$API_BACKUP_DIR/env-$timestamp.backup"

    if cp -p "$PANEL_DIR/.env" "$backup_file"; then
        chmod 600 "$backup_file"
        echo "[✓] Backup .env berhasil."
        echo "[i] Lokasi: $backup_file"
    else
        echo "[!] Backup gagal."
        return 1
    fi
}

# ----------------------------------------------------------
# API Key Manager
# ----------------------------------------------------------

generate_api_keys() {
    echo
    echo "========== API KEY MANAGER =========="

    if ! apikey_panel_exists; then
        echo "[!] Pterodactyl Panel belum terpasang."
        return 1
    fi

    apikey_diagnostics || return 1

    echo
    echo "Jenis API Key:"
    echo "[1] Application API (ptla_)"
    echo "[2] Client API (ptlc_)"
    echo "[3] Backup konfigurasi Panel"
    echo "[0] Kembali"
    echo

    local choice
    read -r -p "Pilihan: " choice

    case "$choice" in
        1)
            echo
            echo "[i] Application API Key digunakan untuk"
            echo "    administrasi Panel melalui API."
            echo "[i] Buat melalui:"
            echo "    Panel Admin > Application API"
            echo
            echo "[!] Pembuatan otomatis melalui database/API"
            echo "    belum diaktifkan."
            ;;

        2)
            echo
            echo "[i] Client API Key digunakan untuk akses"
            echo "    API milik akun pengguna."
            echo "[i] Buat melalui:"
            echo "    Account > API Credentials"
            echo
            echo "[!] Pembuatan otomatis belum diaktifkan."
            ;;

        3)
            apikey_backup_env
            ;;

        0)
            return 0
            ;;

        *)
            echo "[!] Pilihan tidak valid."
            ;;
    esac
}

