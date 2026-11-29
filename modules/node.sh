
#!/usr/bin/env bash

# ==========================================================
# ReyCode Pterodactyl Installer
# Module: Node & Allocation
# ==========================================================

PANEL_DIR="/var/www/pterodactyl"

DEFAULT_LOCATION="Singapore"
DEFAULT_NODE_NAME="Node By ReyCode Installer"
DEFAULT_NODE_DESC="Node By ReyCode Installer"
DEFAULT_PORT_RANGE="2000-2100"

# ----------------------------------------------------------
# Helpers
# ----------------------------------------------------------

node_panel_exists() {
    [[ -f "$PANEL_DIR/artisan" && -f "$PANEL_DIR/.env" ]]
}

node_valid_name() {
    [[ "$1" =~ ^[a-zA-Z0-9._-]{2,50}$ ]]
}

node_valid_number() {
    [[ "$1" =~ ^[0-9]+$ ]] && (( "$1" > 0 ))
}

node_valid_ports() {
    local range="$1"
    local start end

    [[ "$range" =~ ^([0-9]{1,5})-([0-9]{1,5})$ ]] || return 1

    start="${BASH_REMATCH[1]}"
    end="${BASH_REMATCH[2]}"

    (( start >= 1 && end <= 65535 && start <= end ))
}

# ----------------------------------------------------------
# Main
# ----------------------------------------------------------

create_node_and_allocations() {
    echo
    echo "========== NODE & ALLOCATION =========="

    if ! node_panel_exists; then
        echo "[!] Pterodactyl Panel belum ditemukan."
        echo "[i] Install Panel terlebih dahulu."
        return 1
    fi

    echo "[✓] Pterodactyl Panel ditemukan."
    echo

    local location node_name node_desc
    local ram disk ports

    read -r -p "Nama Location [$DEFAULT_LOCATION]: " location
    location="${location:-$DEFAULT_LOCATION}"

    read -r -p "Nama Node [$DEFAULT_NODE_NAME]: " node_name
    node_name="${node_name:-$DEFAULT_NODE_NAME}"

    read -r -p "Deskripsi Node [$DEFAULT_NODE_DESC]: " node_desc
    node_desc="${node_desc:-$DEFAULT_NODE_DESC}"

    read -r -p "RAM Node (MB): " ram
    read -r -p "Disk Node (MB): " disk

    read -r -p "Rentang Allocation [$DEFAULT_PORT_RANGE]: " ports
    ports="${ports:-$DEFAULT_PORT_RANGE}"

    echo

    if [[ ! "$location" =~ ^[a-zA-Z0-9._ -]{2,50}$ ]]; then
        echo "[!] Nama Location tidak valid."
        return 1
    fi

    if ! node_valid_name "$node_name"; then
        echo "[!] Nama Node tidak valid."
        return 1
    fi

    if ! node_valid_number "$ram"; then
        echo "[!] RAM harus berupa angka lebih dari 0."
        return 1
    fi

    if ! node_valid_number "$disk"; then
        echo "[!] Disk harus berupa angka lebih dari 0."
        return 1
    fi

    if ! node_valid_ports "$ports"; then
        echo "[!] Rentang Allocation tidak valid."
        return 1
    fi

    echo "========== RINGKASAN =========="
    echo "Location : $location"
    echo "Node     : $node_name"
    echo "Deskripsi: $node_desc"
    echo "RAM      : $ram MB"
    echo "Disk     : $disk MB"
    echo "Ports    : $ports"
    echo "==============================="
    echo

    echo "[!] Integrasi Application API belum diaktifkan."
    echo "[i] Belum ada Location, Node, atau Allocation dibuat."
    echo "[i] Data sudah lolos validasi dasar."
    echo "[i] Integrasi API akan ditambahkan pada tahap berikutnya."
}
