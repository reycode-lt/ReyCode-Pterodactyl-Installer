
#!/usr/bin/env bash

# ReyCode Pterodactyl Installer
# Pinned upstream installer runner

REYCODE_INSTALLER_TAG="v1.4.0"
REYCODE_INSTALLER_URL="https://raw.githubusercontent.com/pterodactyl-installer/pterodactyl-installer/${REYCODE_INSTALLER_TAG}/install.sh"
REYCODE_INSTALLER_FILE="${TMPDIR:-/tmp}/reycode-pterodactyl-installer.sh"

REYCODE_INSTALLER_BLOB_SHA="7778209ef8deb990c580681a9c3afda94acdff1c"
REYCODE_INSTALLER_LIB_BLOB_SHA="7067308bc920f6c153711af895e1b5185f56856f"

installer_log() {
    printf '[%s] %s\n' "$1" "$2"
}

installer_requirements() {
    local cmd

    for cmd in curl sha1sum wc awk sed bash tr; do
        if ! command -v "$cmd" >/dev/null 2>&1; then
            installer_log ERROR "Perintah $cmd belum tersedia."
            return 1
        fi
    done

    if [[ "$EUID" -ne 0 ]]; then
        installer_log ERROR "Jalankan sebagai root."
        return 1
    fi

    if [[ ! -f /etc/os-release ]]; then
        installer_log ERROR "OS tidak dikenali."
        return 1
    fi

    . /etc/os-release

    if [[ "${ID:-}" != "ubuntu" ]]; then
        installer_log ERROR "Modul ini hanya mendukung Ubuntu."
        return 1
    fi
}

installer_git_blob_sha() {
    local file="$1"
    local size

    size="$(wc -c < "$file" | tr -d ' ')"

    {
        printf 'blob %s\0' "$size"
        cat "$file"
    } | sha1sum | awk '{print $1}'
}

installer_download() {
    installer_requirements || return 1

    umask 077

    local tmp="${REYCODE_INSTALLER_FILE}.tmp"
    local actual
    local lib_tmp="${REYCODE_INSTALLER_FILE}.lib"

    rm -f -- "$tmp" "$lib_tmp" "$REYCODE_INSTALLER_FILE"

    installer_log INFO "Mengunduh installer ${REYCODE_INSTALLER_TAG}..."

    curl --fail --location --silent --show-error \
        --proto '=https' --tlsv1.2 \
        "$REYCODE_INSTALLER_URL" -o "$tmp" || {
            installer_log ERROR "Unduhan installer gagal."
            rm -f -- "$tmp"
            return 1
        }

    actual="$(installer_git_blob_sha "$tmp")"

    if [[ "$actual" != "$REYCODE_INSTALLER_BLOB_SHA" ]]; then
        installer_log ERROR "Hash installer tidak cocok."
        rm -f -- "$tmp"
        return 1
    fi

    # Pastikan URL lib.sh sesuai dengan tag yang dikunci.
    if ! grep -Fq '"$GITHUB_BASE_URL"/master/lib/lib.sh' "$tmp"; then
        installer_log ERROR "Struktur installer upstream berubah."
        rm -f -- "$tmp"
        return 1
    fi

    sed \
        's|"$GITHUB_BASE_URL"/master/lib/lib.sh|"$GITHUB_BASE_URL"/"$GITHUB_SOURCE"/lib/lib.sh|' \
        "$tmp" > "$REYCODE_INSTALLER_FILE"

    rm -f -- "$tmp"

    curl --fail --location --silent --show-error \
        --proto '=https' --tlsv1.2 \
        "https://raw.githubusercontent.com/pterodactyl-installer/pterodactyl-installer/${REYCODE_INSTALLER_TAG}/lib/lib.sh" \
        -o "$lib_tmp" || {
            installer_log ERROR "Unduhan library gagal."
            rm -f -- "$lib_tmp" "$REYCODE_INSTALLER_FILE"
            return 1
        }

    actual="$(installer_git_blob_sha "$lib_tmp")"
    rm -f -- "$lib_tmp"

    if [[ "$actual" != "$REYCODE_INSTALLER_LIB_BLOB_SHA" ]]; then
        installer_log ERROR "Hash library tidak cocok."
        rm -f -- "$REYCODE_INSTALLER_FILE"
        return 1
    fi

    chmod 600 "$REYCODE_INSTALLER_FILE"

    if ! bash -n "$REYCODE_INSTALLER_FILE"; then
        installer_log ERROR "Syntax installer tidak valid."
        rm -f -- "$REYCODE_INSTALLER_FILE"
        return 1
    fi

    installer_log OK "Installer dan library berhasil diverifikasi."
}

installer_cleanup() {
    rm -f -- \
        "$REYCODE_INSTALLER_FILE" \
        "${REYCODE_INSTALLER_FILE}.tmp" \
        "${REYCODE_INSTALLER_FILE}.lib"
}

installer_run_panel_wings() {
    installer_download || return 1

    echo
    echo "Installer pihak ketiga, bukan installer resmi Pterodactyl."
    echo "Versi: $REYCODE_INSTALLER_TAG"
    echo
    echo "[2] Install Panel + Wings pada VPS yang sama."
    echo
    echo "Prompt instalasi masih perlu diisi dan diperiksa."
    echo

    local answer
    local result=0

    read -r -p "Buka installer sekarang? [y/N]: " answer

    case "$answer" in
        y|Y|yes|YES)
            if bash "$REYCODE_INSTALLER_FILE"; then
                result=0
            else
                result=$?
            fi
            ;;
        *)
            installer_log INFO "Instalasi dibatalkan."
            ;;
    esac

    installer_cleanup
    return "$result"
}
