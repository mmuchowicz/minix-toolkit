#!/usr/bin/env bash

set -u

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"

MINIX_PROFILE="${MINIX_PROFILE:-minix203}"
if [[ "${1-}" == '--profile' ]]; then
    if (( $# < 2 )); then
        printf 'BŁĄD: Po --profile podaj minix203 lub minix3\n' >&2
        exit 2
    fi
    MINIX_PROFILE="$2"
    shift 2
elif [[ "${1-}" == --profile=* ]]; then
    MINIX_PROFILE="${1#--profile=}"
    shift
fi

MINIX_MOUNT_TARGETS=()

case "$MINIX_PROFILE" in
    minix2|minix203)
        MINIX_PROFILE=minix203
        MINIX_PROFILE_CONFIG_FILE="$SCRIPT_DIR/config/minix.conf"
        QEMU_CMD="${QEMU_CMD:-qemu-system-i386}"
        QEMU_EXTRA_ARGS=(-display curses)
        ZIP_CMD="${ZIP_CMD:-zip}"
        CLION_CMD="${CLION_CMD:-clion}"
        CLION_WSL_DISTRO="${CLION_WSL_DISTRO:-}"
        MINIX_DATE_FORMAT="${MINIX_DATE_FORMAT:-+%Y_%m_%d_%H_%M_%S}"
        MINIX_CUR_NAME="${MINIX_CUR_NAME:-minix203.img.cur}"
        MINIX_SOURCE_IMAGE_NAME="${MINIX_SOURCE_IMAGE_NAME:-minix203.img.ori}"
        MINIX_SOURCE_URL="${MINIX_SOURCE_URL:-http://www.ia.pw.edu.pl/~tkruk/edu/soi.b/lab/minix/minix203.img}"
        MINIX_SOURCE_COMPRESSION="${MINIX_SOURCE_COMPRESSION:-}"
        MINIX_SOURCE_IMAGE_SIZE_BYTES="${MINIX_SOURCE_IMAGE_SIZE_BYTES:-0}"
        MINIX_SOURCE_SHA256="${MINIX_SOURCE_SHA256:-}"
        MINIX_QEMU_DRIVE_OPTIONS="${MINIX_QEMU_DRIVE_OPTIONS:-format=raw}"
        MINIX_USR_LOCAL_DIR="${MINIX_USR_LOCAL_DIR:-minix_usr}"
        MINIX_FILESYSTEM_TYPE="${MINIX_FILESYSTEM_TYPE:-minix}"
        MINIX_PARTITION_OFFSET="${MINIX_PARTITION_OFFSET:-1483776}"
        MINIX_DATA_DIR="${MINIX_DATA_DIR:-$SCRIPT_DIR}"
        MINIX_BACKUP_DIR="${MINIX_BACKUP_DIR:-backups}"
        MINIX_IMAGE_PREFIX=minix203
        ;;
    minix3|minix3-x86)
        MINIX_PROFILE=minix3-x86
        MINIX_PROFILE_CONFIG_FILE="$SCRIPT_DIR/config/minix3-x86.conf"
        QEMU_CMD="${QEMU_CMD:-qemu-system-i386}"
        QEMU_EXTRA_ARGS=(-display curses)
        ZIP_CMD="${ZIP_CMD:-zip}"
        CLION_CMD="${CLION_CMD:-clion}"
        CLION_WSL_DISTRO="${CLION_WSL_DISTRO:-}"
        MINIX_DATE_FORMAT="${MINIX_DATE_FORMAT:-+%Y_%m_%d_%H_%M_%S}"
        MINIX_CUR_NAME="${MINIX_CUR_NAME:-minix3-x86.img.cur}"
        MINIX_SOURCE_IMAGE_NAME="${MINIX_SOURCE_IMAGE_NAME:-minix3-x86.img.ori}"
        MINIX_SOURCE_URL="${MINIX_SOURCE_URL:-https://github.com/mmuchowicz/minix-toolkit/releases/latest/download/minix3-x86.img.bz2}"
        MINIX_SOURCE_COMPRESSION="${MINIX_SOURCE_COMPRESSION:-bzip2}"
        MINIX_SOURCE_IMAGE_SIZE_BYTES="${MINIX_SOURCE_IMAGE_SIZE_BYTES:-2147483648}"
        MINIX_SOURCE_SHA256="${MINIX_SOURCE_SHA256:-}"
        MINIX_QEMU_DRIVE_OPTIONS="${MINIX_QEMU_DRIVE_OPTIONS:-format=raw}"
        QEMU_EXTRA_ARGS=(-m 256M -display curses)
        MINIX_USR_LOCAL_DIR="${MINIX_USR_LOCAL_DIR:-minix3-x86/root}"
        MINIX_FILESYSTEM_TYPE="${MINIX_FILESYSTEM_TYPE:-}"
        MINIX_PARTITION_OFFSET="${MINIX_PARTITION_OFFSET:-}"
        MINIX_DATA_DIR="${MINIX_DATA_DIR:-$SCRIPT_DIR/data/minix3-x86}"
        MINIX_BACKUP_DIR="${MINIX_BACKUP_DIR:-backups}"
        MINIX_MOUNT_TARGETS=()
        MINIX_IMAGE_PREFIX=minix3-x86
        ;;
    *)
        printf 'BŁĄD: Nieznany profil "%s". Dostępne profile: minix203, minix3\n' "$MINIX_PROFILE" >&2
        exit 2
        ;;
esac

MINIX_COMMON_CONFIG_FILE="${MINIX_COMMON_CONFIG_FILE:-$SCRIPT_DIR/config/minix.conf}"
if [[ "$MINIX_COMMON_CONFIG_FILE" != /* ]]; then
    MINIX_COMMON_CONFIG_FILE="$SCRIPT_DIR/$MINIX_COMMON_CONFIG_FILE"
fi
MINIX_CONFIG_FILE="${MINIX_CONFIG_FILE:-$MINIX_PROFILE_CONFIG_FILE}"
if [[ "$MINIX_CONFIG_FILE" != /* ]]; then
    MINIX_CONFIG_FILE="$SCRIPT_DIR/$MINIX_CONFIG_FILE"
fi

if [[ -f "$MINIX_COMMON_CONFIG_FILE" ]]; then
    # shellcheck source=/dev/null
    if ! source "$MINIX_COMMON_CONFIG_FILE"; then
        printf 'Nie udało się wczytać wspólnej konfiguracji: %s\n' "$MINIX_COMMON_CONFIG_FILE" >&2
        exit 1
    fi
fi
if [[ "$MINIX_CONFIG_FILE" != "$MINIX_COMMON_CONFIG_FILE" && -f "$MINIX_CONFIG_FILE" ]]; then
    # shellcheck source=/dev/null
    if ! source "$MINIX_CONFIG_FILE"; then
        printf 'Nie udało się wczytać konfiguracji profilu: %s\n' "$MINIX_CONFIG_FILE" >&2
        exit 1
    fi
fi

if [[ "$MINIX_DATA_DIR" != /* ]]; then
    MINIX_DATA_DIR="$SCRIPT_DIR/$MINIX_DATA_DIR"
fi
MINIX_AUTO_BACKUP_DIR="${MINIX_AUTO_BACKUP_DIR:-$MINIX_BACKUP_DIR/auto}"

print_help() {
    cat <<'HELP'
Dostępne polecenia

Użycie:
  ./minix.sh [--profile minix203|minix3] [polecenie]
  ./minix.sh                    Uruchom menu
  ./minix.sh menu               Uruchom menu
  ./minix.sh help               Wyświetl dostępne polecenia
  ./minix.sh status             Pokaż stan środowiska i obrazów
  ./minix.sh start              Uruchom minixa w QEMU
  ./minix.sh backup [NAZWA]     Utwórz kopię; bez nazwy zapytaj interaktywnie
  ./minix.sh backup --auto      Utwórz kopię automatyczną
  ./minix.sh reset              Przywróć czysty obraz źródłowy (po potwierdzeniu)
  ./minix.sh restore [PLIK]     Przywróć kopię; bez pliku pokaż listę
  ./minix.sh export             Wyeksportuj zmienione pliki do archiwum
  ./minix.sh copy-image [CEL]   Skopiuj aktualny obraz na wskazany nośnik/ścieżkę

Uwagi:
  - Brak selektora profilu zachowuje MINIX 2.0.3
  - Profil minix3 używa gotowego obrazu MINIX 3 x86; minix3-x86 jest aliasem
  - Profile przechowują obrazy, mountpointy i kopie w oddzielnych katalogach
  - Operacje na obrazach wymagają praw administratora
HELP
}

die() {
    printf 'BŁĄD: %s\n' "$*" >&2
    return 1
}

require_root() {
    if (( EUID != 0 )); then
        die 'Ta operacja wymaga praw administratora. Uruchom skrypt przez sudo'
        return 1
    fi
}

require_command() {
    local command_name="$1"
    if ! command -v "$command_name" >/dev/null 2>&1; then
        die "Nie odnaleziono polecenia '$command_name'. Zainstaluj je i spróbuj ponownie"
        return 1
    fi
}

prepare_data_directory() {
    mkdir -p -- "$MINIX_DATA_DIR" || {
        die "Nie można utworzyć katalogu danych: $MINIX_DATA_DIR"
        return 1
    }
    cd -- "$MINIX_DATA_DIR" || {
        die "Nie można przejść do katalogu danych: $MINIX_DATA_DIR"
        return 1
    }
    mkdir -p -- "$MINIX_USR_LOCAL_DIR" || {
        die "Nie można utworzyć punktu montowania: $MINIX_USR_LOCAL_DIR"
        return 1
    }
}

ensure_qemu() {
    require_command "$QEMU_CMD"
}

validate_image_size() {
    local image="$1" expected_size="$2" description="$3" actual_size
    if [[ "$expected_size" == 0 ]]; then
        return 0
    fi
    if [[ ! "$expected_size" =~ ^[0-9]+$ ]]; then
        die "Nieprawidłowy oczekiwany rozmiar dla $description: $expected_size"
        return 1
    fi
    actual_size="$(wc -c < "$image")" || return 1
    actual_size="${actual_size//[[:space:]]/}"
    if [[ "$actual_size" != "$expected_size" ]]; then
        die "$description '$image' ma $actual_size bajtów, oczekiwano $expected_size"
        return 1
    fi
}

validate_source_image_size() {
    validate_image_size "$1" "$MINIX_SOURCE_IMAGE_SIZE_BYTES" 'Obraz źródłowy'
}

validate_image_sha256() {
    local image="$1" expected_sha256="$2" description="$3" actual_sha256
    local normalized_actual normalized_expected
    [[ -z "$expected_sha256" ]] && return 0
    if [[ ! "$expected_sha256" =~ ^[[:xdigit:]]{64}$ ]]; then
        die "Nieprawidłowa suma SHA-256 dla $description"
        return 1
    fi
    if command -v sha256sum >/dev/null 2>&1; then
        actual_sha256="$(sha256sum "$image" | awk '{print $1}')" || return 1
    elif command -v shasum >/dev/null 2>&1; then
        actual_sha256="$(shasum -a 256 "$image" | awk '{print $1}')" || return 1
    else
        die "Brak sha256sum/shasum do weryfikacji $description"
        return 1
    fi
    normalized_actual="$(printf '%s' "$actual_sha256" | tr '[:upper:]' '[:lower:]')"
    normalized_expected="$(printf '%s' "$expected_sha256" | tr '[:upper:]' '[:lower:]')"
    if [[ "$normalized_actual" != "$normalized_expected" ]]; then
        die "Suma SHA-256 $description nie jest zgodna (otrzymano $actual_sha256)"
        return 1
    fi
}

download_image_to() {
    local image_name="$1" image_url="$2" compression="$3" expected_size="$4"
    local expected_sha256="$5" description="$6"
    local temporary temporary_archive

    if [[ -f "$image_name" ]]; then
        validate_image_size "$image_name" "$expected_size" "$description" \
            && validate_image_sha256 "$image_name" "$expected_sha256" "$description"
        return $?
    fi
    if [[ -z "$image_url" ]]; then
        die "Brak $description '$image_name'; skopiuj plik do katalogu $MINIX_DATA_DIR"
        return 1
    fi
    require_command wget || return 1
    if [[ "$compression" != '' && "$compression" != bzip2 ]]; then
        die "Nieobsługiwany format kompresji $description: $compression"
        return 1
    fi
    if [[ "$compression" == bzip2 ]]; then
        require_command bzip2 || return 1
    fi
    echo "Brak $description ($image_name), pobieram"
    while true; do
        temporary="$(mktemp "${image_name}.part.XXXXXX")" || {
            die "Nie można utworzyć pliku tymczasowego obok $image_name"
            return 1
        }
        temporary_archive=''
        if [[ "$compression" == bzip2 ]]; then
            temporary_archive="$(mktemp "${image_name}.archive.part.XXXXXX")" || {
                rm -f -- "$temporary"
                return 1
            }
            if ! wget -O "$temporary_archive" "$image_url" \
                || ! bzip2 -t "$temporary_archive"; then
                rm -f -- "$temporary_archive" "$temporary"
                echo "Nie udało się pobrać lub sprawdzić $description"
                read -r -p 'Naciśnij Enter, aby spróbować ponownie, lub Ctrl+C, aby przerwać' || return 1
                continue
            fi
            if ! bzip2 -dc "$temporary_archive" > "$temporary" || [[ ! -s "$temporary" ]]; then
                rm -f -- "$temporary_archive" "$temporary"
                echo "Nie udało się rozpakować $description"
                read -r -p 'Naciśnij Enter, aby spróbować ponownie, lub Ctrl+C, aby przerwać' || return 1
                continue
            fi
            rm -f -- "$temporary_archive"
        elif ! wget -O "$temporary" "$image_url" || [[ ! -s "$temporary" ]]; then
            rm -f -- "$temporary"
            echo "Nie udało się pobrać $description"
            read -r -p 'Naciśnij Enter, aby spróbować ponownie, lub Ctrl+C, aby przerwać' || return 1
            continue
        fi

        if ! validate_image_size "$temporary" "$expected_size" "$description" \
            || ! validate_image_sha256 "$temporary" "$expected_sha256" "$description"; then
            rm -f -- "$temporary" "$temporary_archive"
            return 1
        fi
        mv -- "$temporary" "$image_name" || {
            rm -f -- "$temporary"
            die "Nie można zapisać $description: $image_name"
            return 1
        }
        return 0
    done
}

ensure_source_image() {
    download_image_to "$MINIX_SOURCE_IMAGE_NAME" "$MINIX_SOURCE_URL" \
        "$MINIX_SOURCE_COMPRESSION" "$MINIX_SOURCE_IMAGE_SIZE_BYTES" \
        "$MINIX_SOURCE_SHA256" 'obraz źródłowy'
}

ensure_working_image() {
    ensure_source_image || return 1
    if [[ ! -f "$MINIX_CUR_NAME" ]]; then
        local temporary
        temporary="$(mktemp "${MINIX_CUR_NAME}.part.XXXXXX")" || return 1
        if ! cp -v -- "$MINIX_SOURCE_IMAGE_NAME" "$temporary"; then
            rm -f -- "$temporary"
            return 1
        fi
        mv -- "$temporary" "$MINIX_CUR_NAME" || { rm -f -- "$temporary"; return 1; }
    fi
}

prepare_image_environment() {
    require_root || return 1
    prepare_data_directory || return 1
    ensure_working_image || return 1
}

load_mount_targets() {
    local entry path filesystem source extra offset
    local -a entries=()
    MOUNT_TARGET_PATHS=()
    MOUNT_TARGET_TYPES=()
    MOUNT_TARGET_SOURCES=()

    if [[ -n "${MINIX_MOUNT_TARGETS[0]-}" ]]; then
        entries=("${MINIX_MOUNT_TARGETS[@]}")
    elif [[ -n "$MINIX_FILESYSTEM_TYPE" && -n "$MINIX_PARTITION_OFFSET" ]]; then
        entries=("$MINIX_USR_LOCAL_DIR|$MINIX_FILESYSTEM_TYPE|offset:$MINIX_PARTITION_OFFSET")
    else
        return 0
    fi

    for entry in "${entries[@]}"; do
        path=''
        filesystem=''
        source=''
        extra=''
        IFS='|' read -r path filesystem source extra <<< "$entry"
        if [[ -z "$path" || -z "$filesystem" || -z "$source" || -n "$extra" ]]; then
            die "Nieprawidłowy mount target '$entry'; oczekiwano ścieżka|typ_FS|offset:BAJTY lub device:URZĄDZENIE"
            return 1
        fi
        case "$source" in
            offset:*)
                offset="${source#offset:}"
                if [[ ! "$offset" =~ ^[0-9]+$ ]]; then
                    die "Nieprawidłowy offset mount targetu '$entry'"
                    return 1
                fi
                ;;
            device:*)
                if [[ -z "${source#device:}" ]]; then
                    die "Brak urządzenia w mount targetcie '$entry'"
                    return 1
                fi
                ;;
            *)
                die "Nieznane źródło mount targetu '$entry'; użyj offset:BAJTY albo device:URZĄDZENIE"
                return 1
                ;;
        esac
        MOUNT_TARGET_PATHS+=("$path")
        MOUNT_TARGET_TYPES+=("$filesystem")
        MOUNT_TARGET_SOURCES+=("$source")
    done
}

mountpoint_for_target() {
    local target="${MOUNT_TARGET_PATHS[$1]}"
    if [[ "$target" == /* ]]; then
        printf '%s\n' "$target"
    else
        printf '%s/%s\n' "$MINIX_DATA_DIR" "$target"
    fi
}

image_mountpoint() {
    if load_mount_targets && [[ -n "${MOUNT_TARGET_PATHS[0]-}" ]]; then
        mountpoint_for_target 0
    elif [[ "$MINIX_USR_LOCAL_DIR" == /* ]]; then
        printf '%s\n' "$MINIX_USR_LOCAL_DIR"
    else
        printf '%s/%s\n' "$MINIX_DATA_DIR" "$MINIX_USR_LOCAL_DIR"
    fi
}

image_is_mounted() {
    local index mountpoint
    load_mount_targets || return 1
    [[ -n "${MOUNT_TARGET_PATHS[0]-}" ]] || return 1
    for (( index = 0; index < ${#MOUNT_TARGET_PATHS[@]}; index++ )); do
        mountpoint="$(mountpoint_for_target "$index")"
        if mountpoint -q -- "$mountpoint"; then
            return 0
        fi
    done
    return 1
}

run_minix() {
    "$QEMU_CMD" "${QEMU_EXTRA_ARGS[@]}" -drive "$MINIX_QEMU_DRIVE_OPTIONS,file=$MINIX_CUR_NAME"
}

image_create_named_backup() {
    local backup_name
    backup_name="${1-}"

    mkdir -p -- "$MINIX_BACKUP_DIR" || return 1
    [[ -f "$MINIX_CUR_NAME" ]] || {
        die "Brak obrazu roboczego: $MINIX_CUR_NAME"
        return 1
    }
    if (( $# == 0 )); then
        read -r -p 'Wpisz nazwę kopii (nie podawaj nazwy, jeżeli chcesz, aby kopia miała automatycznie przydzielaną nazwę): ' backup_name
    fi

    if [[ -z "$backup_name" || "$backup_name" == '--auto' ]]; then
        image_create_backup
        return $?
    fi
    if [[ "$backup_name" == */* || "$backup_name" == '.' || "$backup_name" == '..' ]]; then
        die 'Nieprawidłowa nazwa kopii. Podaj samą nazwę pliku, bez katalogów'
        return 1
    fi
    if [[ -e "$MINIX_BACKUP_DIR/$backup_name" ]]; then
        die "Kopia o nazwie '$backup_name' już istnieje"
        return 1
    fi

    cp -v -- "$MINIX_CUR_NAME" "$MINIX_BACKUP_DIR/$backup_name" || return 1
    echo "-> Utworzono kopię: $MINIX_BACKUP_DIR/$backup_name"
}

image_create_backup() {
    local backup_timestamp backup_filename backup_count oldest_backup collision_suffix=1

    mkdir -p -- "$MINIX_AUTO_BACKUP_DIR" || return 1
    [[ -f "$MINIX_CUR_NAME" ]] || {
        die "Brak obrazu roboczego: $MINIX_CUR_NAME"
        return 1
    }
    backup_timestamp="$(date "$MINIX_DATE_FORMAT")" || return 1
    backup_filename="$MINIX_AUTO_BACKUP_DIR/${MINIX_CUR_NAME}_${backup_timestamp}"
    while [[ -e "$backup_filename" ]]; do
        backup_filename="$MINIX_AUTO_BACKUP_DIR/${MINIX_CUR_NAME}_${backup_timestamp}_${collision_suffix}"
        collision_suffix=$((collision_suffix + 1))
    done
    cp -v -- "$MINIX_CUR_NAME" "$backup_filename" || return 1

    backup_count="$(find "$MINIX_AUTO_BACKUP_DIR" -maxdepth 1 -type f | wc -l)"
    if (( backup_count > 5 )); then
        oldest_backup="$(find "$MINIX_AUTO_BACKUP_DIR" -maxdepth 1 -type f -printf '%f\n' | sort | head -n 1)"
        if [[ -n "$oldest_backup" ]]; then
            echo "-> Usunięto starą kopię zapasową: $MINIX_AUTO_BACKUP_DIR/$oldest_backup"
            rm -f -- "$MINIX_AUTO_BACKUP_DIR/$oldest_backup" || return 1
        fi
    fi
}

mount_image() {
    local index mountpoint failed_mountpoint filesystem source offset mount_status rollback_mountpoint
    local -a mounted_here=()
    require_root || return 1
    load_mount_targets || return 1
    if [[ -z "${MOUNT_TARGET_PATHS[0]-}" ]]; then
        die "Profil $MINIX_PROFILE nie ma skonfigurowanych mount targetów; nie zgaduję układu obrazu"
        return 1
    fi

    for (( index = 0; index < ${#MOUNT_TARGET_PATHS[@]}; index++ )); do
        mountpoint="$(mountpoint_for_target "$index")"
        mkdir -p -- "$mountpoint" || return 1
        if mountpoint -q -- "$mountpoint"; then
            continue
        fi

        filesystem="${MOUNT_TARGET_TYPES[$index]}"
        source="${MOUNT_TARGET_SOURCES[$index]}"
        case "$source" in
            offset:*)
                offset="${source#offset:}"
                mount -t "$filesystem" -o "loop,offset=$offset" \
                    "$MINIX_CUR_NAME" "$mountpoint"
                mount_status=$?
                ;;
            device:*)
                mount -t "$filesystem" "${source#device:}" "$mountpoint"
                mount_status=$?
                ;;
        esac
        if (( mount_status != 0 )); then
            failed_mountpoint="$mountpoint"
            if [[ -n "${mounted_here[0]-}" ]]; then
                for rollback_mountpoint in "${mounted_here[@]}"; do
                    umount -- "$rollback_mountpoint" || true
                done
            fi
            die "Nie udało się zamontować $failed_mountpoint (FS $filesystem, $source); sprawdź konfigurację obrazu i obsługę FS"
            return 1
        fi
        mounted_here+=("$mountpoint")
    done

    for (( index = 0; index < ${#MOUNT_TARGET_PATHS[@]}; index++ )); do
        printf -- '-> MINIX zamontowany: %s (%s)\n' \
            "$(mountpoint_for_target "$index")" "${MOUNT_TARGET_TYPES[$index]}"
    done
}

umount_image() {
    local index mountpoint
    require_root || return 1
    load_mount_targets || return 1
    [[ -n "${MOUNT_TARGET_PATHS[0]-}" ]] || return 0
    for (( index = ${#MOUNT_TARGET_PATHS[@]} - 1; index >= 0; index-- )); do
        mountpoint="$(mountpoint_for_target "$index")"
        while mountpoint -q -- "$mountpoint"; do
            if umount -- "$mountpoint"; then
                break
            fi
            echo "Nie udało się odmontować $mountpoint"
            report_mount_users "$mountpoint"
            read -r -p 'Po zwolnieniu procesów naciśnij Enter, aby spróbować ponownie: ' || return 1
        done
        printf -- '-> MINIX odmontowany: %s\n' "$mountpoint"
    done
}

report_mount_users() {
    local mountpoint="$1"

    printf '\nProcesy korzystające z punktu montowania %s:\n' "$mountpoint"
    if command -v fuser >/dev/null 2>&1; then
        fuser -vm "$mountpoint" 2>&1 || true
    else
        echo 'Nie znaleziono fuser, więc lista PID-ów jest niedostępna'
        echo 'W innym terminalu WSL zainstaluj narzędzie poleceniem: sudo apt-get install psmisc'
    fi

    cat <<'HELP'
Jak zwolnić montowanie:
  1. Dla PID-u z powyższej listy sprawdź proces poleceniem: ps -fp PID
  2. W terminalach znajdujących się w minix_usr przejdź poza ten katalog (np. cd ~)
  3. Zamknij inne programy, pliki lub karty z minix_usr
  4. Jeśli QEMU nadal działa, zakończ je przed kolejną operacją na obrazie.
     Przy ekranie curses: Ctrl+A, następnie X
HELP
    printf '  5. Jeśli lista procesów jest pusta, sprawdź podmontowania: findmnt -R %q\n' "$mountpoint"
    cat <<'HELP'
  6. Naciśnij Enter, aby ponowić odmontowanie

Nie używaj umount -l/-f ani kill -9: mogą ukryć problem lub naruszyć spójność obrazu
HELP
}

ensure_image_mounted() {
    load_mount_targets || return 1
    if [[ -z "${MOUNT_TARGET_PATHS[0]-}" ]]; then
        return 0
    fi
    mount_image
}

mount_image_if_configured() {
    ensure_image_mounted
}

action_start() {
    prepare_image_environment || return 1
    ensure_qemu || return 1
    umount_image || return 1
    image_create_backup || return 1

    echo '-> QEMU rozpoczyna pracę'
    local qemu_status=0
    run_minix || qemu_status=$?
    echo '-> QEMU kończy pracę'

    mount_image_if_configured || return 1
    return "$qemu_status"
}

action_backup() {
    local backup_name="${1-}"
    prepare_image_environment || return 1
    umount_image || return 1

    if [[ "$backup_name" == '--auto' ]]; then
        image_create_backup
    elif (( $# > 0 )); then
        image_create_named_backup "$backup_name"
    else
        image_create_named_backup
    fi
    local backup_status=$?

    mount_image_if_configured || return 1
    return "$backup_status"
}

action_reset() {
    local answer="${1-}"
    prepare_image_environment || return 1
    ensure_image_mounted || return 1

    if [[ -z "$answer" ]]; then
        read -r -p 'Czy na pewno zastąpić obraz roboczy czystym obrazem? [T/n]: ' answer
    fi
    if [[ -n "$answer" && ! "$answer" =~ ^[TtYy]$ ]]; then
        echo '-> Anulowano'
        return 0
    fi

    umount_image || return 1
    image_create_backup || return 1
    cp -v -- "$MINIX_SOURCE_IMAGE_NAME" "$MINIX_CUR_NAME" || return 1
    mount_image_if_configured || return 1
    echo '-> Przywrócono czysty obraz minixa'
}

resolve_backup_path() {
    local backup_name="$1"

    if [[ -f "$backup_name" ]]; then
        printf '%s\n' "$backup_name"
    elif [[ -f "$MINIX_BACKUP_DIR/$backup_name" ]]; then
        printf '%s\n' "$MINIX_BACKUP_DIR/$backup_name"
    elif [[ -f "$MINIX_AUTO_BACKUP_DIR/$backup_name" ]]; then
        printf '%s\n' "$MINIX_AUTO_BACKUP_DIR/$backup_name"
    else
        return 1
    fi
}

action_restore() {
    local selected_backup="${1-}"
    local resolved_backup
    local -a available_backups=()

    prepare_image_environment || return 1
    ensure_image_mounted || return 1
    if [[ -n "$selected_backup" ]]; then
        resolved_backup="$(resolve_backup_path "$selected_backup")" || {
            die "Nie znaleziono kopii: $selected_backup"
            return 1
        }
    else
        mapfile -t available_backups < <(
            find "$MINIX_BACKUP_DIR" "$MINIX_AUTO_BACKUP_DIR" -maxdepth 1 -type f -print 2>/dev/null | sort
        )
        if (( ${#available_backups[@]} == 0 )); then
            die 'Brak kopii zapasowych do przywrócenia'
            return 1
        fi
        echo 'Dostępne kopie:'
        select resolved_backup in "${available_backups[@]}" 'Anuluj'; do
            if [[ "$resolved_backup" == 'Anuluj' || -z "$resolved_backup" ]]; then
                echo '-> Anulowano'
                return 0
            fi
            break
        done
    fi

    umount_image || return 1
    image_create_backup || return 1
    cp -v -- "$resolved_backup" "$MINIX_CUR_NAME" || return 1
    mount_image_if_configured || return 1
    echo "-> Przywrócono kopię: $resolved_backup"
}

action_export() {
    local index temp_mount_dir current_mountpoint filesystem source offset
    local archive_prefix relative_file zip_name export_status=0 cleanup_status=0
    local -a temp_mount_dirs=() export_files=()

    prepare_image_environment || return 1
    require_command "$ZIP_CMD" || return 1
    load_mount_targets || return 1
    if [[ -z "${MOUNT_TARGET_PATHS[0]-}" ]]; then
        die "Profil $MINIX_PROFILE nie ma skonfigurowanych mount targetów do eksportu"
        return 1
    fi
    ensure_image_mounted || return 1

    for (( index = 0; index < ${#MOUNT_TARGET_PATHS[@]}; index++ )); do
        current_mountpoint="$(mountpoint_for_target "$index")"
        filesystem="${MOUNT_TARGET_TYPES[$index]}"
        source="${MOUNT_TARGET_SOURCES[$index]}"
        if [[ "$source" == offset:* ]]; then
            offset="${source#offset:}"
        else
            die "Eksport wymaga offsetu obrazu dla mount targetu '${MOUNT_TARGET_PATHS[$index]}'"
            export_status=1
            break
        fi

        temp_mount_dir="$(mktemp -d)" || { export_status=1; break; }
        temp_mount_dirs+=("$temp_mount_dir")
        if ! mount -t "$filesystem" -o "loop,ro,offset=$offset" \
            "$MINIX_SOURCE_IMAGE_NAME" "$temp_mount_dir"; then
            die "Nie udało się zamontować woluminu źródłowego: ${MOUNT_TARGET_PATHS[$index]}"
            export_status=1
            break
        fi

        archive_prefix="${MOUNT_TARGET_PATHS[$index]}"
        if [[ "$archive_prefix" == "$MINIX_DATA_DIR/"* ]]; then
            archive_prefix="${archive_prefix#"$MINIX_DATA_DIR/"}"
        elif [[ "$archive_prefix" == /* ]]; then
            archive_prefix="$(basename -- "$archive_prefix")"
        fi
        while IFS= read -r -d '' relative_file; do
            relative_file="${relative_file#./}"
            case "/$relative_file" in
                */adm/*|*.o|*.pid|*/src/tools/*) continue ;;
            esac
            if [[ -f "$temp_mount_dir/$relative_file" ]] \
                && cmp -s -- "$current_mountpoint/$relative_file" "$temp_mount_dir/$relative_file"; then
                continue
            fi
            export_files+=("$archive_prefix/$relative_file")
        done < <(cd -- "$current_mountpoint" && find . -type f -print0)
    done

    if (( export_status == 0 )) && [[ -n "${export_files[0]-}" ]]; then
        zip_name="minix_diff_$(date "$MINIX_DATE_FORMAT").zip"
        if printf '%s\n' "${export_files[@]}" | "$ZIP_CMD" "$zip_name" -@; then
            echo "-> Utworzono archiwum: $zip_name"
        else
            export_status=$?
        fi
    elif (( export_status == 0 )); then
        echo '-> Brak różnic'
    fi

    cleanup_status=0
    if [[ -n "${temp_mount_dirs[0]-}" ]]; then
        for (( index = ${#temp_mount_dirs[@]} - 1; index >= 0; index-- )); do
            temp_mount_dir="${temp_mount_dirs[$index]}"
            if mountpoint -q -- "$temp_mount_dir" && ! umount -- "$temp_mount_dir"; then
                die "Nie udało się odmontować katalogu tymczasowego: $temp_mount_dir"
                cleanup_status=1
            fi
            rmdir -- "$temp_mount_dir" || cleanup_status=1
        done
    fi
    (( cleanup_status == 0 )) || return 1
    return "$export_status"
}

action_copy_image() {
    local destination="${1-}"
    local -a available_drives=()
    local selected_drive target_name

    prepare_image_environment || return 1
    [[ -f "$MINIX_CUR_NAME" ]] || {
        die "Brak obrazu roboczego: $MINIX_CUR_NAME"
        return 1
    }
    if [[ -n "$destination" ]]; then
        if [[ -d "$destination" ]]; then
            destination="$destination/$MINIX_IMAGE_PREFIX.img.final"
        fi
        copy_consistent_image "$destination"
        return $?
    fi

    mapfile -t available_drives < <(mount | awk '$3 ~ /^\/media\// {print $3}')
    if (( ${#available_drives[@]} == 0 )); then
        die 'Nie znaleziono zamontowanych nośników w /media. Możesz podać ścieżkę docelową: copy-image /ścieżka/plik.img'
        return 1
    fi
    echo 'Wybierz nośnik docelowy:'
    select selected_drive in "${available_drives[@]}" 'Anuluj'; do
        if [[ "$selected_drive" == 'Anuluj' || -z "$selected_drive" ]]; then
            echo '-> Anulowano'
            return 0
        fi
        read -r -p "Nazwa pliku [$MINIX_IMAGE_PREFIX.img.final]: " target_name
        target_name="${target_name:-$MINIX_IMAGE_PREFIX.img.final}"
        copy_consistent_image "$selected_drive/$target_name"
        return $?
    done
}

copy_consistent_image() {
    local destination="$1" was_mounted=0 copy_status=0
    if image_is_mounted; then
        was_mounted=1
        umount_image || return 1
    fi

    cp -v -- "$MINIX_CUR_NAME" "$destination" || copy_status=$?

    if (( was_mounted )); then
        mount_image || return 1
    fi
    return "$copy_status"
}

action_status() {
    local auto_backup_count=0 named_backup_count=0
    local qemu_state='niedostępne'
    local mount_state='niezamontowany'
    local auto_backup_dir="$MINIX_AUTO_BACKUP_DIR"
    local named_backup_dir="$MINIX_BACKUP_DIR"

    [[ "$auto_backup_dir" == /* ]] || auto_backup_dir="$MINIX_DATA_DIR/$auto_backup_dir"
    [[ "$named_backup_dir" == /* ]] || named_backup_dir="$MINIX_DATA_DIR/$named_backup_dir"
    if command -v "$QEMU_CMD" >/dev/null 2>&1; then
        qemu_state='dostępne'
    fi
    if image_is_mounted; then
        mount_state='zamontowany (według tabeli mount)'
    fi
    if [[ -d "$auto_backup_dir" ]]; then
        auto_backup_count="$(find "$auto_backup_dir" -maxdepth 1 -type f | wc -l)"
    fi
    if [[ -d "$named_backup_dir" ]]; then
        named_backup_count="$(find "$named_backup_dir" -maxdepth 1 -type f | wc -l)"
    fi

    printf '%-25s %s\n' 'Profil:' "$MINIX_PROFILE"
    printf '%-25s %s\n' 'Katalog danych:' "$MINIX_DATA_DIR"
    printf '%-25s %s\n' 'QEMU:' "$qemu_state"
    printf '%-25s %s\n' 'Obraz źródłowy:' "$([[ -f "$MINIX_DATA_DIR/$MINIX_SOURCE_IMAGE_NAME" ]] && echo 'istnieje' || echo 'brak')"
    printf '%-25s %s\n' 'Obraz roboczy:' "$([[ -f "$MINIX_DATA_DIR/$MINIX_CUR_NAME" ]] && echo 'istnieje' || echo 'brak')"
    printf '%-25s %s\n' 'Punkt montowania:' "$mount_state"
    printf '%-25s %s\n' 'Kopie automatyczne:' "$auto_backup_count"
    printf '%-25s %s\n' 'Kopie nazwane:' "$named_backup_count"
}

action_clion() {
    local project_dir="$SCRIPT_DIR"
    local distro_name wsl_project_dir

    if ! command -v "$CLION_CMD" >/dev/null 2>&1; then
        die "Nie odnaleziono launchera CLiona '$CLION_CMD'. Ustaw CLION_CMD w config/minix.conf"
        return 1
    fi

    if [[ "${CLION_CMD,,}" == *.exe ]]; then
        distro_name="${CLION_WSL_DISTRO:-${WSL_DISTRO_NAME:-}}"
        if [[ -z "$distro_name" ]]; then
            die 'Nie odnaleziono nazwy dystrybucji WSL. Ustaw CLION_WSL_DISTRO w config/minix.conf'
            return 1
        fi
        wsl_project_dir="${SCRIPT_DIR//\//\\}"
        project_dir="\\\\wsl.localhost\\$distro_name$wsl_project_dir"
    fi

    (
        cd /mnt/c 2>/dev/null || cd /
        nohup "$CLION_CMD" "$project_dir" </dev/null >/dev/null 2>&1 &
    )
    echo "Uruchomiono CLiona dla projektu: $SCRIPT_DIR"
}

run_menu() {
    local choice

    ensure_qemu || return 1
    prepare_image_environment || return 1
    mount_image_if_configured || return 1
    while true; do
        echo
        echo '================================================='
        echo '== Wybierz polecenie:'
        echo '== 1) Uruchom minixa'
        echo '== 2) Stwórz backup obecnego obrazu'
        echo '== 3) Rozpocznij od czystego obrazu'
        echo '== 4) Przywróć poprzednią wersję'
        echo '== 5) Wyeksportuj zmienione pliki do archiwum'
        echo '== 6) Przenieś aktualny obraz na nośnik zewnętrzny'
        echo '== c) Otwórz projekt w CLionie'
        echo '== g) Uruchom gedit jako root'
        echo '== q) Zakończ pracę, idę spać.'
        read -r -p '== Wybór: ' choice
        echo '================================================='
        case "$choice" in
            1) action_start ;;
            2) action_backup ;;
            3) action_reset ;;
            4) action_restore ;;
            5) action_export ;;
            6) action_copy_image ;;
            c|C) action_clion ;;
            g|G)
                if command -v gedit >/dev/null 2>&1; then
                    gedit &
                    echo 'Uruchomiono gedit'
                else
                    echo 'Nie odnaleziono gedit' >&2
                fi
                ;;
            q|Q) echo '-> Zakończono'; break ;;
            '') ;;
            *) echo 'Nieznana opcja. Wybierz pozycję z menu' >&2 ;;
        esac
    done
    umount_image
}

main() {
    local command="${1:-menu}"
    case "$command" in
        help|-h|--help) print_help; return 0 ;;
        status) action_status; return 0 ;;
        menu) run_menu ;;
        start) action_start ;;
        backup)
            shift || true
            if (( $# > 1 )); then die 'Użycie: minix.sh backup [NAZWA|--auto]'; return 2; fi
            action_backup "$@"
            ;;
        reset)
            shift || true
            if (( $# > 1 )); then die 'Użycie: minix.sh reset [T|n]'; return 2; fi
            action_reset "${1-}"
            ;;
        restore)
            shift || true
            if (( $# > 1 )); then die 'Użycie: minix.sh restore [PLIK_KOPII]'; return 2; fi
            action_restore "${1-}"
            ;;
        export)
            shift || true
            if (( $# > 0 )); then die 'Użycie: minix.sh export'; return 2; fi
            action_export
            ;;
        copy-image)
            shift || true
            if (( $# > 1 )); then die 'Użycie: minix.sh copy-image [ŚCIEŻKA_DOCELOWA]'; return 2; fi
            action_copy_image "${1-}"
            ;;
        *) die "Nieznane polecenie: $command. Użyj './minix.sh help'"; return 2 ;;
    esac
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main "$@"
fi
