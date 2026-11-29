
#!/usr/bin/env bash

# ==========================================
# REYCODE PANEL MANAGER
# By ReyCodeDGTL
# ==========================================

PANEL_DIR="/var/www/pterodactyl"
PANEL_BACKUP_DIR="/var/backups/reycode-panel"

panel_exists() {
    [[ -f "$PANEL_DIR/artisan" && -f "$PANEL_DIR/.env" ]]
}

panel_detect() {
    echo
    echo "========== PANEL DETECTION =========="

    if panel_exists; then
        echo "[FOUND] Pterodactyl Panel ditemukan."
    elif [[ -d "$PANEL_DIR" ]]; then
        echo "[WARNING] Direktori Panel ditemukan, tetapi instalasi belum lengkap."
    else
        echo "[NOT FOUND] Pterodactyl Panel belum terpasang."
    fi

    echo
}

panel_services() {
    echo "========== SERVICE STATUS =========="

    for service in nginx apache2 mariadb mysql redis-server; do
        if systemctl list-unit-files "${service}.service" >/dev/null 2>&1; then
            if systemctl is-active --quiet "$service"; then
                echo "[RUNNING] $service"
            else
                echo "[STOPPED] $service"
            fi
        fi
    done

    echo
}

panel_diagnostics() {
    echo "========== PANEL DIAGNOSTICS =========="

    if ! panel_exists; then
        echo "[ERROR] File inti Panel tidak lengkap."
        return 1
    fi

    if [[ -d "$PANEL_DIR/vendor" ]]; then
        echo "[OK] Vendor dependencies ditemukan."
    else
        echo "[WARNING] Folder vendor tidak ditemukan."
    fi

    if [[ -f "$PANEL_DIR/.env" ]]; then
        echo "[OK] Environment file ditemukan."
    fi

    if [[ -f "$PANEL_DIR/storage/logs/laravel.log" ]]; then
        echo "[OK] Laravel log ditemukan."
    fi

    if [[ -f "$PANEL_DIR/artisan" ]]; then
        if php "$PANEL_DIR/artisan" --version 2>/dev/null; then
            echo "[OK] Laravel Artisan dapat dijalankan."
        else
            echo "[WARNING] Laravel Artisan gagal dijalankan."
        fi
    fi

    panel_services
}

panel_backup() {
    if [[ ! -d "$PANEL_DIR" ]]; then
        echo "[ERROR] Direktori Panel tidak ditemukan."
        return 1
    fi

    mkdir -p "$PANEL_BACKUP_DIR"

    local backup_file
    backup_file="$PANEL_BACKUP_DIR/panel-files-$(date +%Y%m%d-%H%M%S).tar.gz"

    echo "[INFO] Membuat backup file Panel..."

    if tar -czf "$backup_file" -C /var/www pterodactyl; then
        echo "[OK] Backup tersimpan:"
        echo "$backup_file"
    else
        echo "[ERROR] Backup gagal."
        rm -f "$backup_file"
        return 1
    fi
}

fresh_install() {
    echo
    echo "========== FRESH INSTALL =========="

    if panel_exists || [[ -d "$PANEL_DIR" ]]; then
        echo "[BLOCKED] Direktori Panel sudah ada."
        echo "Gunakan Repair atau Reinstall."
        return 1
    fi

    echo "Fresh Install akan memasang Panel dari awal."
    echo "Pastikan VPS menggunakan Ubuntu yang didukung."
    echo
    echo "[INFO] Pemeriksaan awal selesai."
    echo "[PENDING] Engine instalasi Panel belum diaktifkan."
    echo "Belum ada perubahan sistem yang dilakukan."
}

repair_install() {
    echo
    echo "========== REPAIR PANEL =========="

    if ! panel_exists; then
        echo "[ERROR] Instalasi Panel tidak lengkap."
        echo "Gunakan Fresh Install atau periksa instalasi sebelumnya."
        return 1
    fi

    panel_diagnostics

    echo
    echo "[INFO] Pemeriksaan selesai."
    echo "[PENDING] Repair otomatis akan ditambahkan setelah"
    echo "pemeriksaan versi dan dependensi Panel selesai."
}

reinstall_panel() {
    echo
    echo "========== REINSTALL PANEL =========="

    if ! panel_exists; then
        echo "[ERROR] Panel tidak ditemukan."
        return 1
    fi

    echo "[WARNING] Reinstall dapat memengaruhi konfigurasi Panel."
    echo "Database dan data server tidak akan dihapus oleh modul ini."
    echo

    read -r -p "Buat backup file Panel sekarang? [y/N]: " answer

    case "$answer" in
        y|Y)
            panel_backup || return 1
            ;;
        *)
            echo "[CANCELLED] Reinstall dibatalkan."
            return 0
            ;;
    esac

    echo
    echo "[PENDING] Engine Reinstall belum diaktifkan."
    echo "Backup telah disiapkan. Tidak ada file lama yang dihapus."
}
