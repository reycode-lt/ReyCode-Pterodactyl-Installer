
#!/usr/bin/env bash
set -Eeuo pipefail

INSTALLER_URL="https://pterodactyl-installer.se"
INSTALLER_VERSION="v1.4.0"
INSTALLER_FILE="${TMPDIR:-/tmp}/reycode-pterodactyl-installer.sh"

installer_requirements() {
    for cmd in curl bash sha256sum; do
        if ! command -v "$cmd" >/dev/null 2>&1; then
            echo "[ERROR] Perintah $cmd belum tersedia."
            return 1
        fi
    done

    if [[ "$EUID" -ne 0 ]]; then
        echo "[ERROR] Jalankan installer sebagai root."
        return 1
    fi
}

installer_download() {
    installer_requirements || return 1

    echo "[INFO] Mengunduh installer Pterodactyl..."

    curl --fail --location --silent --show-error \
        --proto '=https' \
        --tlsv1.2 \
        "$INSTALLER_URL" \
        -o "$INSTALLER_FILE" || {
            echo "[ERROR] Gagal mengunduh installer."
            return 1
        }

    if [[ ! -s "$INSTALLER_FILE" ]]; then
        echo "[ERROR] File installer kosong."
        return 1
    fi

    chmod 600 "$INSTALLER_FILE"

    echo
    echo "[INFO] Versi yang ditargetkan: $INSTALLER_VERSION"
    echo "[INFO] SHA256 file:"
    sha256sum "$INSTALLER_FILE"
    echo
    echo "[WARN] SHA256 ditampilkan untuk pemeriksaan."
    echo "[WARN] Cocokkan dengan sumber resmi sebelum menjalankan."
}

installer_run_panel_wings() {
    installer_download || return 1

    echo
    echo "Installer pihak ketiga akan dibuka."
    echo "Pilih menu instalasi Panel + Wings jika tersedia."
    echo "Periksa setiap pilihan sebelum mengonfirmasi."
    echo

    read -r -p "Lanjutkan membuka installer? (y/N): " confirm

    case "$confirm" in
        y|Y)
            bash "$INSTALLER_FILE"
            ;;
        *)
            echo "[INFO] Dibatalkan."
            return 0
            ;;
    esac
}

installer_cleanup() {
    rm -f -- "$INSTALLER_FILE"
}

trap installer_cleanup EXIT
