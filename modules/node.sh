
#!/usr/bin/env bash
# ReyCode Pterodactyl Installer
# Module: Location, Node & Allocation (Pterodactyl 1.x)

PANEL_DIR="/var/www/pterodactyl"
DEFAULT_NODE_NAME="Node By ReyCodeBot"
DEFAULT_PORT_RANGE="2000-2100"

node_log() {
    printf '[%s] %s\n' "$1" "$2"
}

node_valid_domain() {
    [[ "$1" =~ ^([a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?\.)+[a-zA-Z]{2,63}$ ]]
}

node_valid_number() {
    [[ "$1" =~ ^[0-9]{1,10}$ ]] && (( 10#$1 > 0 ))
}

node_valid_ports() {
    local start end count

    [[ "$1" =~ ^([0-9]{1,5})-([0-9]{1,5})$ ]] || return 1

    start=$((10#${BASH_REMATCH[1]}))
    end=$((10#${BASH_REMATCH[2]}))

    (( start >= 1025 && end <= 65535 && start <= end )) || return 1

    count=$((end - start + 1))
    (( count <= 1000 ))
}

node_api_request() {
    local method="$1"
    local endpoint="$2"
    local body_file="${3:-}"
    local -a args=()

    [[ -n "$body_file" ]] && args+=(--data-binary "@$body_file")

    NODE_HTTP_CODE="$(
        curl --silent --show-error \
            --connect-timeout 10 \
            --max-time 60 \
            -X "$method" \
            "${NODE_API_BASE}${endpoint}" \
            -H "@${NODE_HEADER_FILE}" \
            "${args[@]}" \
            -o "$NODE_RESPONSE_FILE" \
            -w '%{http_code}'
    )" || {
        node_log ERROR "Koneksi ke Panel gagal."
        return 1
    }
}

node_api_error() {
    local message

    message="$(jq -r '
        if .errors then
            [.errors[] | (.detail // .code // "API error")] | join("; ")
        else
            (.message // "Respons API tidak dikenali")
        end
    ' "$NODE_RESPONSE_FILE" 2>/dev/null || echo "Respons API tidak valid")"

    node_log ERROR "$message"
}

create_node_and_allocations() {
    echo
    echo "========== NODE & ALLOCATION =========="

    if [[ ! -f "$PANEL_DIR/artisan" || ! -f "$PANEL_DIR/.env" ]]; then
        node_log ERROR "Pterodactyl Panel belum ditemukan."
        return 1
    fi

    for cmd in curl jq python3; do
        command -v "$cmd" >/dev/null 2>&1 || {
            node_log ERROR "Perintah $cmd belum tersedia."
            return 1
        }
    done

    if [[ "$EUID" -ne 0 ]]; then
        node_log ERROR "Jalankan sebagai root."
        return 1
    fi

    local panel_url api_key
    local location_short location_long
    local node_name node_desc node_fqdn node_ip
    local ram disk ports behind_proxy
    local node_id location_id
    local scheme="https"

    read -r -p "Panel URL (contoh https://panel.domain.com): " panel_url
    panel_url="${panel_url%/}"

    if [[ ! "$panel_url" =~ ^https://[a-zA-Z0-9.-]+(:[0-9]{1,5})?$ ]]; then
        node_log ERROR "Panel URL harus HTTPS dan menggunakan hostname valid."
        return 1
    fi

    read -r -s -p "Application API Key: " api_key
    echo

    if [[ ! "$api_key" =~ ^ptla_[A-Za-z0-9]+$ ]]; then
        node_log ERROR "Format Application API key tidak valid."
        unset api_key
        return 1
    fi

    echo
    read -r -p "Kode Location (contoh sg1): " location_short
    read -r -p "Deskripsi Location: " location_long

    read -r -p "Nama Node [$DEFAULT_NODE_NAME]: " node_name
    node_name="${node_name:-$DEFAULT_NODE_NAME}"

    read -r -p "Deskripsi Node: " node_desc
    read -r -p "Domain Node: " node_fqdn
    read -r -p "IP Allocation Node: " node_ip

    read -r -p "RAM Node (MB): " ram
    read -r -p "Disk Node (MB): " disk

    read -r -p "Rentang Allocation [$DEFAULT_PORT_RANGE]: " ports
    ports="${ports:-$DEFAULT_PORT_RANGE}"

    read -r -p "Behind Proxy? [y/N]: " behind_proxy

    case "$behind_proxy" in
        y|Y|yes|YES) behind_proxy=true ;;
        *) behind_proxy=false ;;
    esac

    if [[ ! "$location_short" =~ ^[a-zA-Z0-9._-]{1,60}$ ]]; then
        node_log ERROR "Kode Location tidak valid."
        unset api_key
        return 1
    fi

    if [[ -z "$location_long" || ${#location_long} -gt 191 ]]; then
        node_log ERROR "Deskripsi Location tidak valid."
        unset api_key
        return 1
    fi

    if [[ ! "$node_name" =~ ^[a-zA-Z0-9_.\ -]{1,100}$ ]]; then
        node_log ERROR "Nama Node tidak valid."
        unset api_key
        return 1
    fi

    if ! node_valid_domain "$node_fqdn"; then
        node_log ERROR "Domain Node tidak valid."
        unset api_key
        return 1
    fi

    if ! node_valid_number "$ram" || ! node_valid_number "$disk"; then
        node_log ERROR "RAM dan Disk harus angka positif."
        unset api_key
        return 1
    fi

    if ! node_valid_ports "$ports"; then
        node_log ERROR "Port harus 1025-65535 dan maksimal 1000 port."
        unset api_key
        return 1
    fi

    if ! python3 -c 'import ipaddress,sys; ipaddress.ip_address(sys.argv[1])' "$node_ip" 2>/dev/null; then
        node_log ERROR "IP Allocation tidak valid."
        unset api_key
        return 1
    fi

    echo
    echo "========== KONFIRMASI =========="
    echo "Panel    : $panel_url"
    echo "Location : $location_short"
    echo "Node     : $node_name"
    echo "FQDN     : $node_fqdn"
    echo "IP       : $node_ip"
    echo "RAM      : $ram MB"
    echo "Disk     : $disk MB"
    echo "Ports    : $ports"
    echo "SSL      : HTTPS"
    echo "==============================="
    echo

    local confirm
    read -r -p "Buat Location, Node, dan Allocation? [y/N]: " confirm

    case "$confirm" in
        y|Y|yes|YES) ;;
        *)
            unset api_key
            node_log INFO "Dibatalkan."
            return 0
            ;;
    esac

    local tmpdir
    tmpdir="$(mktemp -d)" || {
        unset api_key
        return 1
    }
    chmod 700 "$tmpdir"

    NODE_API_BASE="${panel_url}/api/application"
    NODE_HEADER_FILE="$tmpdir/headers"
    NODE_RESPONSE_FILE="$tmpdir/response.json"

    printf 'Authorization: Bearer %s\nAccept: application/json\nContent-Type: application/json\n' \
        "$api_key" > "$NODE_HEADER_FILE"
    chmod 600 "$NODE_HEADER_FILE"
    unset api_key

    # Verify API access and find an existing Location.
    node_log INFO "Memeriksa Application API..."

    if ! node_api_request GET "/locations?per_page=100"; then
        rm -rf "$tmpdir"
        return 1
    fi

    if [[ "$NODE_HTTP_CODE" != "200" ]]; then
        node_api_error
        rm -rf "$tmpdir"
        return 1
    fi

    location_id="$(jq -r --arg short "$location_short" '
        [.data[]? | select(.attributes.short == $short) | .attributes.id][0] // empty
    ' "$NODE_RESPONSE_FILE")"

    # Create Location only when it does not exist.
    if [[ -z "$location_id" ]]; then
        jq -n \
            --arg short "$location_short" \
            --arg long "$location_long" \
            '{short:$short,long:$long}' > "$tmpdir/location.json"

        node_log INFO "Membuat Location..."

        if ! node_api_request POST "/locations" "$tmpdir/location.json"; then
            rm -rf "$tmpdir"
            return 1
        fi

        if [[ "$NODE_HTTP_CODE" != "200" && "$NODE_HTTP_CODE" != "201" ]]; then
            node_api_error
            rm -rf "$tmpdir"
            return 1
        fi

        location_id="$(jq -r '.attributes.id // empty' "$NODE_RESPONSE_FILE")"
    else
        node_log INFO "Location sudah ada, menggunakan ID $location_id."
    fi

    if [[ ! "$location_id" =~ ^[0-9]+$ ]]; then
        node_log ERROR "ID Location tidak ditemukan."
        rm -rf "$tmpdir"
        return 1
    fi

    # Prevent duplicate Node creation.
    if ! node_api_request GET "/nodes?per_page=100"; then
        rm -rf "$tmpdir"
        return 1
    fi

    if [[ "$NODE_HTTP_CODE" != "200" ]]; then
        node_api_error
        rm -rf "$tmpdir"
        return 1
    fi

    local duplicate
    duplicate="$(jq -r --arg name "$node_name" --arg fqdn "$node_fqdn" '
        [.data[]? | select(
            .attributes.name == $name or .attributes.fqdn == $fqdn
        ) | .attributes.id][0] // empty
    ' "$NODE_RESPONSE_FILE")"

    if [[ -n "$duplicate" ]]; then
        node_log ERROR "Node dengan nama/domain tersebut sudah ada (ID $duplicate)."
        rm -rf "$tmpdir"
        return 1
    fi

    # Create Node.
    jq -n \
        --arg name "$node_name" \
        --arg description "$node_desc" \
        --arg fqdn "$node_fqdn" \
        --arg scheme "$scheme" \
        --argjson location_id "$location_id" \
        --argjson memory "$ram" \
        --argjson disk "$disk" \
        --argjson behind_proxy "$behind_proxy" \
        '{
            name:$name,
            description:$description,
            location_id:$location_id,
            fqdn:$fqdn,
            scheme:$scheme,
            behind_proxy:$behind_proxy,
            memory:$memory,
            memory_overallocate:0,
            disk:$disk,
            disk_overallocate:0,
            daemon_listen:8080,
            daemon_sftp:2022,
            daemon_base:"/var/lib/pterodactyl/volumes",
            upload_size:100
        }' > "$tmpdir/node.json"

    node_log INFO "Membuat Node..."

    if ! node_api_request POST "/nodes" "$tmpdir/node.json"; then
        rm -rf "$tmpdir"
        return 1
    fi

    if [[ "$NODE_HTTP_CODE" != "200" && "$NODE_HTTP_CODE" != "201" ]]; then
        node_api_error
        rm -rf "$tmpdir"
        return 1
    fi

    node_id="$(jq -r '.attributes.id // empty' "$NODE_RESPONSE_FILE")"

    if [[ ! "$node_id" =~ ^[0-9]+$ ]]; then
        node_log ERROR "Node dibuat tetapi ID tidak dapat dibaca."
        rm -rf "$tmpdir"
        return 1
    fi

    # Create allocation.
    jq -n \
        --arg ip "$node_ip" \
        --arg ports "$ports" \
        '{ip:$ip,ports:[$ports]}' > "$tmpdir/allocation.json"

    node_log INFO "Menambahkan Allocation..."

    if ! node_api_request POST "/nodes/${node_id}/allocations" "$tmpdir/allocation.json"; then
        node_log ERROR "Node sudah dibuat, tetapi Allocation belum dikonfirmasi."
        rm -rf "$tmpdir"
        return 1
    fi

    if [[ "$NODE_HTTP_CODE" != "204" && "$NODE_HTTP_CODE" != "200" ]]; then
        node_api_error
        node_log ERROR "Node sudah dibuat. Allocation perlu diperiksa di Panel."
        rm -rf "$tmpdir"
        return 1
    fi

    rm -rf "$tmpdir"

    echo
    node_log OK "Location, Node, dan Allocation berhasil dibuat."
    echo "Location ID : $location_id"
    echo "Node ID     : $node_id"
    echo "Node Domain : $node_fqdn"
    echo "Allocation  : $node_ip ($ports)"
    echo
    node_log INFO "Konfigurasi Wings belum otomatis diterapkan."
    node_log INFO "Tahap berikutnya adalah mengambil konfigurasi Node dan mengaktifkan Wings."
}
