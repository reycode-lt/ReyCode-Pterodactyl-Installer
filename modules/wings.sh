
#!/usr/bin/env bash
# ReyCode Pterodactyl Installer
# Wings configuration from Panel Application API

WINGS_CONFIG="/etc/pterodactyl/config.yml"
WINGS_BINARY="/usr/local/bin/wings"
WINGS_BACKUP_DIR="/var/backups/reycode-wings"

wings_log() {
    printf '[%s] %s\n' "$1" "$2"
}

wings_detect() {
    echo
    echo "========== DETEKSI WINGS =========="

    if [[ -x "$WINGS_BINARY" ]]; then
        wings_log OK "Binary Wings ditemukan."
        "$WINGS_BINARY" --version 2>&1 || true
    else
        wings_log ERROR "Binary Wings belum ditemukan."
    fi

    if [[ -f "$WINGS_CONFIG" ]]; then
        wings_log OK "config.yml ditemukan."
    else
        wings_log WARN "config.yml belum ditemukan."
    fi

    if systemctl cat wings.service >/dev/null 2>&1; then
        wings_log OK "Service Wings terdaftar."
        systemctl is-active wings || true
    else
        wings_log WARN "Service Wings belum terdaftar."
    fi
}

wings_backup() {
    [[ -f "$WINGS_CONFIG" ]] || {
        wings_log WARN "Tidak ada konfigurasi untuk di-backup."
        return 1
    }

    local timestamp backup_file
    timestamp="$(date +%Y%m%d-%H%M%S)"

    install -d -m 700 "$WINGS_BACKUP_DIR"
    backup_file="$WINGS_BACKUP_DIR/config-$timestamp.yml"

    cp -p "$WINGS_CONFIG" "$backup_file" || return 1
    chmod 600 "$backup_file"

    wings_log OK "Backup: $backup_file"
}

wings_configure_from_panel() (
    set -Eeuo pipefail
    umask 077

    if [[ "$EUID" -ne 0 ]]; then
        wings_log ERROR "Jalankan sebagai root."
        exit 1
    fi

    for cmd in curl jq systemctl; do
        command -v "$cmd" >/dev/null 2>&1 || {
            wings_log ERROR "Perintah $cmd belum tersedia."
            exit 1
        }
    done

    if [[ ! -x "$WINGS_BINARY" ]]; then
        wings_log ERROR "Binary Wings belum terpasang."
        wings_log INFO "Pasang Wings terlebih dahulu melalui installer Panel/Wings."
        exit 1
    fi

    if ! systemctl cat wings.service >/dev/null 2>&1; then
        wings_log ERROR "Service wings.service belum ditemukan."
        exit 1
    fi

    local panel_url api_key node_id confirm
    local tmpdir backup_file had_old_config=false
    local http_code timestamp

    echo
    echo "========== KONFIGURASI WINGS =========="

    read -r -p "Panel URL (https://panel.domain.com): " panel_url
    panel_url="${panel_url%/}"

    if [[ ! "$panel_url" =~ ^https://[a-zA-Z0-9.-]+(:[0-9]{1,5})?$ ]]; then
        wings_log ERROR "Panel URL tidak valid. Gunakan HTTPS."
        exit 1
    fi

    read -r -p "Node ID: " node_id

    if [[ ! "$node_id" =~ ^[0-9]{1,10}$ ]]; then
        wings_log ERROR "Node ID harus berupa angka."
        exit 1
    fi

    read -r -s -p "Application API Key: " api_key
    echo

    if [[ ! "$api_key" =~ ^ptla_[A-Za-z0-9]+$ ]]; then
        wings_log ERROR "Format API key tidak valid."
        unset api_key
        exit 1
    fi

    echo
    echo "Panel  : $panel_url"
    echo "Node ID: $node_id"
    echo "Config : $WINGS_CONFIG"
    echo

    read -r -p "Ambil konfigurasi dari Panel? [y/N]: " confirm

    case "$confirm" in
        y|Y|yes|YES) ;;
        *)
            unset api_key
            wings_log INFO "Dibatalkan."
            exit 0
            ;;
    esac

    tmpdir="$(mktemp -d)"
    chmod 700 "$tmpdir"
    trap 'rm -rf -- "$tmpdir"' EXIT

    local header_file="$tmpdir/headers"
    local response_file="$tmpdir/response.json"
    local new_config="$tmpdir/config.yml"

    printf 'Authorization: Bearer %s\nAccept: application/vnd.pterodactyl.v1+json\nContent-Type: application/json\n' \
        "$api_key" > "$header_file"

    chmod 600 "$header_file"
    unset api_key

    wings_log INFO "Mengambil konfigurasi Node..."

    http_code="$(
        curl --silent --show-error \
            --connect-timeout 10 \
            --max-time 60 \
            --retry 2 \
            -H "@$header_file" \
            "$panel_url/api/application/nodes/$node_id/configuration" \
            -o "$response_file" \
            -w '%{http_code}'
    )" || {
        wings_log ERROR "Koneksi ke Panel gagal."
        exit 1
    }

    if [[ "$http_code" != "200" ]]; then
        wings_log ERROR "Panel mengembalikan HTTP $http_code."
        jq -r '.errors[]?.detail // .message // empty' "$response_file" 2>/dev/null || true
        exit 1
    fi

    # Pastikan respons berisi konfigurasi Wings yang diperlukan.
    if ! jq -e '
        type == "object"
        and (.uuid | type == "string" and length > 0)
        and (.token_id | type == "string" and length > 0)
        and (.token | type == "string" and length > 0)
        and (.api | type == "object")
        and (.system | type == "object")
        and (.remote | type == "string" and length > 0)
    ' "$response_file" >/dev/null; then
        wings_log ERROR "Respons API bukan konfigurasi Wings yang valid."
        exit 1
    fi

    # JSON merupakan format yang kompatibel dengan YAML.
    jq -S '.' "$response_file" > "$new_config"
    chmod 600 "$new_config"

    if [[ ! -s "$new_config" ]]; then
        wings_log ERROR "File konfigurasi kosong."
        exit 1
    fi

    install -d -m 755 /etc/pterodactyl

    if [[ -f "$WINGS_CONFIG" ]]; then
        had_old_config=true
        timestamp="$(date +%Y%m%d-%H%M%S)"

        install -d -m 700 "$WINGS_BACKUP_DIR"
        backup_file="$WINGS_BACKUP_DIR/config-$timestamp.yml"

        cp -p "$WINGS_CONFIG" "$backup_file"
        chmod 600 "$backup_file"

        wings_log OK "Konfigurasi lama dicadangkan."
    fi

    echo
    wings_log WARN "Konfigurasi Wings akan diperbarui."
    read -r -p "Pasang konfigurasi dan jalankan Wings? [y/N]: " confirm

    case "$confirm" in
        y|Y|yes|YES) ;;
        *)
            wings_log INFO "Dibatalkan. Konfigurasi lama tidak diubah."
            exit 0
            ;;
    esac

    # Atomic replacement.
    local staged_config="/etc/pterodactyl/.config.yml.reycode.tmp"
    install -m 600 "$new_config" "$staged_config"
    mv -f "$staged_config" "$WINGS_CONFIG"

    wings_log INFO "Mengaktifkan service Wings..."

    if systemctl enable --now wings.service; then
        wings_log OK "Wings berhasil dijalankan."
        systemctl --no-pager --full status wings.service || true
        echo
        wings_log OK "Konfigurasi berhasil diterapkan."
        [[ -n "$backup_file" ]] && echo "Backup: $backup_file"
        exit 0
    fi

    wings_log ERROR "Wings gagal dijalankan. Mengembalikan konfigurasi sebelumnya."

    if [[ "$had_old_config" == true ]]; then
        cp -p "$backup_file" "$WINGS_CONFIG"
    else
        rm -f "$WINGS_CONFIG"
    fi

    systemctl restart wings.service || true

    wings_log ERROR "Perubahan konfigurasi dibatalkan."
    wings_log INFO "Periksa log: journalctl -u wings -n 100 --no-pager"
    exit 1
)

install_or_repair_wings() {
    echo
    echo "========== WINGS MANAGER =========="
    echo "[1] Konfigurasi Wings dari Panel API"
    echo "[2] Backup konfigurasi"
    echo "[3] Diagnostik Wings"
    echo "[4] Lihat status service"
    echo "[0] Kembali"
    echo

    local choice
    read -r -p "Pilihan: " choice

    case "$choice" in
        1) wings_configure_from_panel ;;
        2) wings_backup ;;
        3) wings_detect ;;
        4) systemctl status wings --no-pager -l ;;
        0) return 0 ;;
        *) wings_log ERROR "Pilihan tidak valid." ;;
    esac
}
