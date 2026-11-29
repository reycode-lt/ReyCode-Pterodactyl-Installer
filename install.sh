
#!/usr/bin/env bash
set -Eeuo pipefail

APP_NAME="REYCODE PTERODACTYL INSTALLER"
VERSION="0.2.0"
BASE_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
MODULE_DIR="$BASE_DIR/modules"

RED='\033[0;31m'
GREEN='\033[0;32m'
CYAN='\033[0;36m'
YELLOW='\033[1;33m'
RESET='\033[0m'

info() { echo -e "${CYAN}[INFO]${RESET} $*"; }
success() { echo -e "${GREEN}[ OK ]${RESET} $*"; }
warning() { echo -e "${YELLOW}[WARN]${RESET} $*"; }
error() { echo -e "${RED}[ERROR]${RESET} $*" >&2; }

detect_environment() {
    if [[ -n "${TERMUX_VERSION:-}" ]] || [[ "${PREFIX:-}" == *com.termux* ]]; then
        echo "termux"
    elif [[ -f /etc/os-release ]]; then
        . /etc/os-release
        [[ "${ID:-}" == "ubuntu" ]] && echo "ubuntu" || echo "unsupported"
    else
        echo "unsupported"
    fi
}

banner() {
    clear 2>/dev/null || true
    echo -e "${CYAN}"
    echo "╔══════════════════════════════════════════╗"
    echo "║       REYCODE PTERODACTYL INSTALLER       ║"
    echo "║              By ReyCodeDGTL              ║"
    echo "╚══════════════════════════════════════════╝"
    echo -e "${RESET}"
    echo "Version: $VERSION"
    echo
}

menu() {
    echo "[1] Full Automatic Install"
    echo "[2] Fresh Install"
    echo "[3] Repair Installation"
    echo "[4] Reinstall Panel"
    echo "[5] Install / Repair Wings"
    echo "[6] Create Node & Allocation"
    echo "[7] Import Eggs"
    echo "[8] Generate API Keys"
    echo "[0] Exit"
    echo
}

run_module() {
    local file="$1"
    local function_name="$2"

    if [[ ! -f "$MODULE_DIR/$file" ]]; then
        error "Module $file belum tersedia: $MODULE_DIR/$file"
        return 1
    fi

    # shellcheck source=/dev/null
    source "$MODULE_DIR/$file"

    if ! declare -F "$function_name" >/dev/null; then
        error "Fungsi $function_name belum tersedia."
        return 1
    fi

    "$function_name"
}

run_menu() {
    while true; do
        banner
        menu

        read -r -p "Pilih menu: " choice
        echo

        case "$choice" in
            1) run_module auto.sh auto_install ;;
            2) run_module panel.sh fresh_install ;;
            3) run_module panel.sh repair_install ;;
            4) run_module panel.sh reinstall_panel ;;
            5) run_module wings.sh install_or_repair_wings ;;
            6) run_module node.sh create_node_and_allocations ;;
            7) run_module eggs.sh import_eggs ;;
            8) run_module apikey.sh generate_api_keys ;;
            0) exit 0 ;;
            *) warning "Pilihan tidak valid." ;;
        esac

        echo
        read -r -p "Tekan Enter untuk kembali..." _
    done
}

main() {
    case "$(detect_environment)" in
        ubuntu)
            if [[ "$EUID" -ne 0 ]]; then
                error "Jalankan sebagai root."
                exit 1
            fi
            success "Ubuntu VPS terdeteksi."
            run_menu
            ;;
        termux)
            success "Termux terdeteksi."
            warning "Termux akan digunakan sebagai pengendali SSH."
            error "Modul SSH belum tersedia."
            exit 1
            ;;
        *)
            error "Sistem operasi tidak didukung."
            exit 1
            ;;
    esac
}

main "$@"
