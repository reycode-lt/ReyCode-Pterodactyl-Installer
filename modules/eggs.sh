
#!/usr/bin/env bash

# ==========================================================
# ReyCode Pterodactyl Installer
# Module: Egg Importer
# ==========================================================

PANEL_DIR="/var/www/pterodactyl"
EGG_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/eggpanel"

# ----------------------------------------------------------
# Helpers
# ----------------------------------------------------------

eggs_panel_exists() {
    [[ -f "$PANEL_DIR/artisan" && -f "$PANEL_DIR/.env" ]]
}

eggs_list_files() {
    if [[ ! -d "$EGG_DIR" ]]; then
        echo "[!] Folder eggpanel tidak ditemukan."
        return 1
    fi

    find "$EGG_DIR" -maxdepth 1 -type f -name '*.json' -print | sort
}

eggs_validate_json() {
    local file="$1"

    if command -v python3 >/dev/null 2>&1; then
        python3 -c '
import json, sys
with open(sys.argv[1], encoding="utf-8") as f:
    data = json.load(f)
if not isinstance(data, dict):
    raise SystemExit(1)
if "name" not in data or "startup" not in data:
    raise SystemExit(1)
' "$file"
        return $?
    fi

    echo "[!] Python 3 diperlukan untuk validasi JSON."
    return 1
}

# ----------------------------------------------------------
# Import
# ----------------------------------------------------------

import_eggs() {
    echo
    echo "========== EGG IMPORTER =========="

    if ! eggs_panel_exists; then
        echo "[!] Pterodactyl Panel belum ditemukan."
        return 1
    fi

    if [[ ! -d "$EGG_DIR" ]]; then
        echo "[!] Folder eggpanel belum dibuat."
        echo "[i] Buat folder eggpanel di root repository."
        return 1
    fi

    local files=()
    while IFS= read -r file; do
        files+=("$file")
    done < <(eggs_list_files)

    if (( ${#files[@]} == 0 )); then
        echo "[!] Tidak ada file Egg JSON."
        return 0
    fi

    echo "Daftar Egg:"
    local i=1
    local file

    for file in "${files[@]}"; do
        echo "[$i] $(basename "$file")"
        ((i += 1))
    done

    echo
    echo "[i] Pemeriksaan format JSON..."

    local invalid=0

    for file in "${files[@]}"; do
        if eggs_validate_json "$file"; then
            echo "[✓] $(basename "$file")"
        else
            echo "[!] JSON tidak valid atau format Egg tidak lengkap:"
            echo "    $(basename "$file")"
            invalid=1
        fi
    done

    if (( invalid != 0 )); then
        echo
        echo "[!] Import dibatalkan karena ada file yang tidak valid."
        return 1
    fi

    echo
    echo "[!] Integrasi Application API belum diaktifkan."
    echo "[i] Belum ada Egg yang diimpor ke Panel."
    echo "[i] Semua file berhasil melewati validasi dasar."
}
