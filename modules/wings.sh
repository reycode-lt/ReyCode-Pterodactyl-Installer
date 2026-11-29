
#!/usr/bin/env bash

# ==========================================================
# ReyCode Pterodactyl Installer
# Module: Wings
# ==========================================================

WINGS_CONFIG="/etc/pterodactyl/config.yml"
WINGS_BINARY="/usr/local/bin/wings"
WINGS_BACKUP_DIR="/var/backups/reycode-wings"

# ----------------------------------------------------------
# Utility
# ----------------------------------------------------------

wings_exists() {
    [[ -x "$WINGS_BINARY" ]]
}

wings_config_exists() {
    [[ -f "$WINGS_CONFIG" ]]
}

wings_service_exists() {
    systemctl list-unit-files wings.service >/dev/null 2>&1
}

wings_service_status() {
    if systemctl is-active --quiet wings; then
        echo "Aktif"
    else
        echo "Tidak aktif"
    fi
}

wings_detect() {
    echo
    echo "========== DETEKSI WINGS =========="

    if wings_exists; then
        echo "[✓] Binary Wings ditemukan"
    else
        echo "[!] Binary Wings belum ditemukan"
    fi

    if wings_config_exists; then
        echo "[✓] Konfigurasi ditemukan"
    else
        echo "[!] Konfigurasi belum ditemukan"
    fi

    if wings_service_exists; then
        echo "[✓] Service Wings terdaftar"
        echo "[i] Status: $(wings_service_status)"
    else
        echo "[!] Service Wings belum terdaftar"
    fi

    echo "==================================="
    echo
}

# ----------------------------------------------------------
# Diagnostics
# ----------------------------------------------------------

wings_diagnostics() {
    echo
    echo "========== DIAGNOSTIK WINGS =========="

    if command -v wings >/dev/null 2>&1; then
        echo "[✓] Wings tersedia di PATH"
        wings --version 2>&1 || true
    elif wings_exists; then
        echo "[✓] Binary ditemukan: $WINGS_BINARY"
        "$WINGS_BINARY" --version 2>&1 || true
    else
        echo "[!] Wings belum terpasang"
    fi

    if wings_config_exists; then
        echo "[✓] config.yml ditemukan"

        if command -v yq >/dev/null 2>&1; then
            if yq '.' "$WINGS_CONFIG" >/dev/null 2>&1; then
                echo "[✓] Format YAML dapat dibaca"
            else
                echo "[!] Format YAML perlu diperiksa"
            fi
        else
            echo "[i] yq tidak tersedia, validasi YAML dilewati"
        fi
    else
        echo "[!] config.yml tidak ditemukan"
    fi

    if wings_service_exists; then
        systemctl status wings --no-pager -l 2>&1 | head -n 20 || true
    else
        echo "[!] Service systemd Wings tidak ditemukan"
    fi

    echo "======================================"
    echo
}

# ----------------------------------------------------------
# Backup
# ----------------------------------------------------------

wings_backup() {
    if [[ ! -f "$WINGS_CONFIG" ]]; then
        echo "[!] Tidak ada konfigurasi untuk di-backup."
        return 1
    fi

    local timestamp
    timestamp="$(date +%Y%m%d-%H%M%S)"

    mkdir -p "$WINGS_BACKUP_DIR"

    local backup_file="$WINGS_BACKUP_DIR/wings-config-$timestamp.yml"

    if cp -p "$WINGS_CONFIG" "$backup_file"; then
        chmod 600 "$backup_file"
        echo "[✓] Backup berhasil:"
        echo "$backup_file"
    else
        echo "[!] Backup gagal."
        return 1
    fi
}

# ----------------------------------------------------------
# Install / Repair
# ----------------------------------------------------------

install_or_repair_wings() {
    echo
    echo "========== WINGS INSTALLER =========="

    wings_detect

    echo "Pemeriksaan awal..."
    wings_diagnostics

    echo
    echo "Pilih tindakan:"
    echo "[1] Install Wings (persiapan)"
    echo "[2] Repair Wings (diagnostik)"
    echo "[3] Backup konfigurasi"
    echo "[4] Lihat status service"
    echo "[0] Kembali"
    echo

    read -r -p "Pilihan: " choice

    case "$choice" in
        1)
            if wings_exists && wings_config_exists; then
                echo "[!] Wings dan konfigurasi sudah ditemukan."
                echo "[i] Gunakan opsi Repair jika ada masalah."
                return 0
            fi

            echo
            echo "[!] Mesin instalasi Wings belum diaktifkan."
            echo "[i] Belum ada perubahan pada sistem."
            echo "[i] Instalasi akan ditambahkan setelah pemeriksaan"
            echo "    kompatibilitas versi Panel dan Wings."
            ;;

        2)
            if ! wings_exists && ! wings_config_exists; then
                echo "[!] Wings belum ditemukan."
                echo "[i] Gunakan opsi Install."
                return 0
            fi

            if wings_config_exists; then
                read -r -p "Backup konfigurasi sebelum perbaikan? [y/N]: " answer

                case "$answer" in
                    y|Y|yes|YES)
                        wings_backup || return 1
                        ;;
                    *)
                        echo "[i] Backup dilewati."
                        ;;
                esac
            fi

            echo
            echo "[i] Diagnostik selesai."
            echo "[i] Belum ada perubahan konfigurasi."
            echo "[i] Mesin repair akan ditambahkan berikutnya."
            ;;

        3)
            wings_backup
            ;;

        4)
            if wings_service_exists; then
                systemctl status wings --no-pager -l
            else
                echo "[!] Service Wings belum ditemukan."
            fi
            ;;

        0)
            return 0
            ;;

        *)
            echo "[!] Pilihan tidak valid."
            ;;
    esac
}
