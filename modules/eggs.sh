
#!/usr/bin/env bash
set -Eeuo pipefail

# ReyCode Pterodactyl Installer - Automatic Egg Importer

PANEL_DIR="${PANEL_DIR:-/var/www/pterodactyl}"
BASE_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
EGG_DIR="${EGG_DIR:-$BASE_DIR/eggpanel}"
NEST_NAME="${REYCODE_EGG_NEST:-ReyCodeBot Stack}"
NEST_DESCRIPTION="${REYCODE_EGG_NEST_DESCRIPTION:-Egg collection imported by ReyCode Pterodactyl Installer}"

say()  { printf '[INFO] %s\n' "$*"; }
ok()   { printf '[ OK ] %s\n' "$*"; }
warn() { printf '[WARN] %s\n' "$*"; }
fail() { printf '[ERROR] %s\n' "$*" >&2; }

eggs_require_root() {
    [[ "$EUID" -eq 0 ]] || {
        fail "Jalankan sebagai root."
        return 1
    }
}

eggs_require_panel() {
    [[ -f "$PANEL_DIR/artisan" &&
       -f "$PANEL_DIR/bootstrap/app.php" &&
       -f "$PANEL_DIR/.env" ]] || {
        fail "Instalasi Panel tidak lengkap di $PANEL_DIR."
        return 1
    }

    command -v php >/dev/null 2>&1 || {
        fail "PHP tidak ditemukan."
        return 1
    }
}

eggs_collect_files() {
    [[ -d "$EGG_DIR" ]] || return 1
    find "$EGG_DIR" -type f -name '*.json' -print0 | sort -z
}

eggs_validate_files() {
    local -a files=()
    local file

    mapfile -d '' -t files < <(eggs_collect_files)

    ((${#files[@]} > 0)) || {
        fail "Tidak ada file *.json di $EGG_DIR."
        return 1
    }

    say "Memvalidasi ${#files[@]} file Egg..."

    for file in "${files[@]}"; do
        if ! php -r '
            $p = $argv[1];

            if (!is_file($p) || filesize($p) > 1024000) {
                fwrite(STDERR, "File tidak ada atau melebihi 1 MB\n");
                exit(1);
            }

            try {
                $d = json_decode(
                    file_get_contents($p),
                    true,
                    512,
                    JSON_THROW_ON_ERROR
                );
            } catch (Throwable $e) {
                fwrite(STDERR, "JSON tidak valid: " . $e->getMessage() . "\n");
                exit(1);
            }

            if (!is_array($d) ||
                !in_array($d["meta"]["version"] ?? "", ["PTDL_v1", "PTDL_v2"], true)) {
                fwrite(STDERR, "Format Egg bukan PTDL_v1/PTDL_v2\n");
                exit(1);
            }

            foreach (["name", "author", "startup"] as $k) {
                if (!is_string($d[$k] ?? null) || trim($d[$k]) === "") {
                    fwrite(STDERR, "Field $k kosong/tidak valid\n");
                    exit(1);
                }
            }

            if (!filter_var($d["author"], FILTER_VALIDATE_EMAIL)) {
                fwrite(STDERR, "Field author harus berupa email valid\n");
                exit(1);
            }

            if (!is_array($d["scripts"]["installation"] ?? null) ||
                !is_array($d["config"] ?? null) ||
                !is_array($d["variables"] ?? null)) {
                fwrite(STDERR, "Bagian scripts/config/variables tidak valid\n");
                exit(1);
            }

            $images = $d["docker_images"] ??
                $d["images"] ??
                (isset($d["image"]) ? [$d["image"]] : []);

            if (!is_array($images) || count($images) === 0) {
                fwrite(STDERR, "Docker image tidak ditemukan\n");
                exit(1);
            }

            echo $d["name"] . "\n";
        ' "$file" >/dev/null; then
            fail "Validasi gagal: ${file#"$EGG_DIR"/}"
            return 1
        fi

        ok "${file#"$EGG_DIR"/}"
    done
}

eggs_import_all() {
    eggs_require_root || return 1
    eggs_require_panel || return 1

    [[ -d "$EGG_DIR" ]] || {
        fail "Folder Egg tidak ditemukan: $EGG_DIR"
        return 1
    }

    eggs_validate_files || return 1

    local helper
    helper="$(mktemp /tmp/reycode-eggs-import.XXXXXX.php)"
    chmod 0600 "$helper"

    trap 'rm -f "$helper"' RETURN

    cat > "$helper" <<'PHP'
<?php

use Illuminate\Http\UploadedFile;
use Illuminate\Contracts\Console\Kernel as ConsoleKernel;
use Pterodactyl\Models\Nest;
use Pterodactyl\Models\Egg;
use Pterodactyl\Services\Nests\NestCreationService;
use Pterodactyl\Services\Eggs\Sharing\EggImporterService;

$panel = $argv[1] ?? '';
$eggDir = $argv[2] ?? '';
$nestName = $argv[3] ?? '';
$nestDescription = $argv[4] ?? '';

try {
    chdir($panel);

    $app = require $panel . '/bootstrap/app.php';
    $kernel = $app->make(ConsoleKernel::class);
    $kernel->bootstrap();

    if (!class_exists(EggImporterService::class) ||
        !class_exists(NestCreationService::class)) {
        throw new RuntimeException(
            'Versi Panel ini tidak menyediakan service import Egg yang didukung.'
        );
    }

    $files = [];

    $iterator = new RecursiveIteratorIterator(
        new RecursiveDirectoryIterator(
            $eggDir,
            FilesystemIterator::SKIP_DOTS
        )
    );

    foreach ($iterator as $entry) {
        if ($entry->isFile() &&
            strtolower($entry->getExtension()) === 'json') {
            $files[] = $entry->getPathname();
        }
    }

    sort($files, SORT_STRING);

    if (!$files) {
        throw new RuntimeException('Tidak ada file JSON Egg untuk diimpor.');
    }

    // Cari Nest tujuan.
    $nest = Nest::query()
        ->where('name', $nestName)
        ->first();

    // Buat Nest jika belum tersedia.
    if (!$nest) {
        $author = config('pterodactyl.service.author');

        if (!is_string($author) ||
            !filter_var($author, FILTER_VALIDATE_EMAIL)) {
            throw new RuntimeException(
                'Email author Panel tidak valid. Periksa pterodactyl.service.author.'
            );
        }

        $nest = app(NestCreationService::class)->handle([
            'name' => $nestName,
            'description' => $nestDescription,
        ], $author);

        echo "NEST_CREATED\t{$nest->id}\t{$nest->name}" . PHP_EOL;
    } else {
        echo "NEST_EXISTS\t{$nest->id}\t{$nest->name}" . PHP_EOL;
    }

    $importer = app(EggImporterService::class);

    $success = 0;
    $skipped = 0;
    $failed = 0;

    foreach ($files as $path) {
        $label = substr(
            $path,
            strlen(rtrim($eggDir, DIRECTORY_SEPARATOR)) + 1
        );

        try {
            $data = json_decode(
                file_get_contents($path),
                true,
                512,
                JSON_THROW_ON_ERROR
            );

            $eggName = trim((string) ($data['name'] ?? ''));

            if ($eggName === '') {
                throw new RuntimeException('Nama Egg kosong.');
            }

            // Jangan membuat Egg duplikat dalam Nest yang sama.
            $existing = Egg::query()
                ->where('nest_id', $nest->id)
                ->where('name', $eggName)
                ->first();

            if ($existing) {
                echo "SKIPPED\t{$label}\tEgg sudah ada (ID {$existing->id})." . PHP_EOL;
                $skipped++;
                continue;
            }

            $upload = new UploadedFile(
                $path,
                basename($path),
                'application/json',
                UPLOAD_ERR_OK,
                true
            );

            // Import menggunakan service bawaan Panel.
            $egg = $importer->handle($upload, (int) $nest->id);

            echo "IMPORTED\t{$label}\t{$egg->name}\tID {$egg->id}" . PHP_EOL;
            $success++;

        } catch (Throwable $e) {
            $message = str_replace(
                ["\r", "\n", "\t"],
                ' ',
                $e->getMessage()
            );

            echo "FAILED\t{$label}\t{$message}" . PHP_EOL;
            $failed++;
        }
    }

    echo "SUMMARY\t{$success}\t{$skipped}\t{$failed}\t{$nest->id}" . PHP_EOL;

    exit($failed > 0 ? 2 : 0);

} catch (Throwable $e) {
    $message = str_replace(
        ["\r", "\n", "\t"],
        ' ',
        $e->getMessage()
    );

    fwrite(STDERR, "FATAL\t{$message}" . PHP_EOL);
    exit(1);
}
PHP

    say "Mengimpor Egg dari $EGG_DIR ke Nest '$NEST_NAME'..."

    local status=0

    php "$helper" \
        "$PANEL_DIR" \
        "$EGG_DIR" \
        "$NEST_NAME" \
        "$NEST_DESCRIPTION" || status=$?

    if ((status == 0)); then
        ok "Semua Egg berhasil diproses."
    elif ((status == 2)); then
        warn "Import selesai, tetapi ada Egg yang gagal."
    else
        fail "Proses import gagal. Periksa pesan FATAL."
    fi

    return "$status"
}

import_eggs() {
    local choice confirm

    while true; do
        echo
        echo "========== REYCODE EGG IMPORTER =========="
        echo "Panel : $PANEL_DIR"
        echo "Folder: $EGG_DIR"
        echo "Nest  : $NEST_NAME"
        echo
        echo "[1] Import semua Egg dari eggpanel/*.json"
        echo "[2] Validasi semua Egg saja"
        echo "[0] Kembali"

        read -r -p "Pilihan: " choice

        case "$choice" in
            1)
                echo
                warn "Egg yang sudah ada akan dilewati, bukan ditimpa."

                read -r -p "Lanjutkan import? [y/N]: " confirm

                case "$confirm" in
                    y|Y|yes|YES) eggs_import_all ;;
                    *) say "Dibatalkan." ;;
                esac
                ;;

            2)
                eggs_require_panel && eggs_validate_files
                ;;

            0)
                return 0
                ;;

            *)
                warn "Pilihan tidak valid."
                ;;
        esac
    done
}

# Compatibility alias for install.sh dispatcher.
eggs_run() {
    import_eggs "$@"
}
