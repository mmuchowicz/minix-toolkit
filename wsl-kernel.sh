#!/usr/bin/env bash
#
# Polecenia:
#   check                    czy działające jądro obsługuje MINIX FS i pętle
#   install --latest         pobierz jądro z GitHub Release i zainstaluj je
#   install --from PLIK      zainstaluj lokalny plik jądra
#   uninstall                usuń wpis kernel= z .wslconfig (powrót do jądra domyślnego)
#   help
#
set -euo pipefail

SCRIPT_PATH="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)/${BASH_SOURCE[0]##*/}"
RELEASE_BASE_URL=${RELEASE_BASE_URL:-https://github.com/mmuchowicz/minix-toolkit/releases/download}
DOWNLOAD_DIR=${DOWNLOAD_DIR:-$HOME/.cache/minix-toolkit/wsl-kernel}
WIN_KERNEL_SUBDIR='.wsl-kernels'

die()  { echo "Błąd: $*" >&2; exit 1; }
info() { echo "-> $*"; }
script_command() { printf 'bash %q' "$SCRIPT_PATH"; }

require_wsl() {
    grep -qi microsoft /proc/version 2>/dev/null || die "to polecenie działa tylko w WSL2"
}

has_minix() { grep -qw minix /proc/filesystems; }
module_available() {
    command -v modinfo >/dev/null 2>&1 \
        && modinfo -k "$(uname -r)" "$1" >/dev/null 2>&1
}
has_loop() { grep -qw loop /proc/devices; }

cmd_check() {
    local rc=0
    info "jądro: $(uname -r)"
    if has_minix; then
        info "MINIX FS: jest"
    elif module_available minix; then
        info "MINIX FS: moduł minix jest dostępny i może zostać załadowany przy montowaniu"
    else
        echo "!! MINIX FS: brak (uruchom: $(script_command) install --latest)" >&2
        rc=1
    fi
    if has_loop; then
        info "urządzenia loop: są"
    elif module_available loop; then
        info "urządzenia loop: moduł loop jest dostępny i może zostać załadowany przy montowaniu"
    else
        echo "!! urządzenia loop: brak (mount -o loop nie zadziała)" >&2
        rc=1
    fi
    return "$rc"
}

release_asset() {
    local arch="${1:-$(uname -m)}"
    case $arch in
        x86_64)  printf 'kernel-minix-x86_64\n' ;;
        aarch64) printf 'kernel-minix-aarch64\n' ;;
        *) die "Nieobsługiwana architektura: $arch" ;;
    esac
}

release_tag() {
    local arch="${1:-$(uname -m)}"
    case $arch in
        x86_64)  printf 'wsl-kernel-x86_64-v1\n' ;;
        aarch64) printf 'wsl-kernel-arm-v1\n' ;;
        *) die "Nieobsługiwana architektura: $arch" ;;
    esac
}

download_release_kernel() {
    local arch asset tag destination temporary
    arch=$(uname -m)
    asset=$(release_asset "$arch") || die 'Nie można dobrać jądra dla tej architektury'
    tag=$(release_tag "$arch") || die 'Nie można dobrać wydania dla tej architektury'
    command -v wget >/dev/null 2>&1 || die 'Do pobrania jądra wymagane jest wget'
    mkdir -p -- "$DOWNLOAD_DIR" || die "Nie można utworzyć katalogu pobierania: $DOWNLOAD_DIR"
    temporary=$(mktemp -d "$DOWNLOAD_DIR/.download.XXXXXX") \
        || die "Nie można utworzyć tymczasowego katalogu pobierania w $DOWNLOAD_DIR"

    info "Pobieram jądro dla $arch z wydania $tag" >&2
    if ! wget -q -O "$temporary/$asset" "${RELEASE_BASE_URL%/}/$tag/$asset" \
        || ! wget -q -O "$temporary/$asset.sha256" "${RELEASE_BASE_URL%/}/$tag/$asset.sha256"; then
        rm -rf -- "$temporary"
        die "Nie udało się pobrać jądra lub sumy kontrolnej z wydania $tag"
    fi
    if ! awk -v asset="$asset" '
        NF != 2 || length($1) != 64 || $1 !~ /^[[:xdigit:]]+$/ || $2 != asset { exit 1 }
        END { if (NR != 1) exit 1 }
    ' "$temporary/$asset.sha256"; then
        rm -rf -- "$temporary"
        die 'Manifest SHA-256 wydania jest nieprawidłowy'
    fi
    if ! ( cd "$temporary" && sha256sum -c "$asset.sha256" ) >/dev/null; then
        rm -rf -- "$temporary"
        die 'Suma SHA-256 pobranego jądra jest nieprawidłowa'
    fi

    destination="$DOWNLOAD_DIR/$asset"
    mv -f -- "$temporary/$asset" "$destination" \
        || { rm -rf -- "$temporary"; die "Nie można zapisać pobranego jądra: $destination"; }
    mv -f -- "$temporary/$asset.sha256" "$destination.sha256" \
        || { rm -rf -- "$temporary"; die "Nie można zapisać sumy kontrolnej: $destination.sha256"; }
    rm -rf -- "$temporary"
    printf '%s\n' "$destination"
}

win_home() {
    local p
    p=$( cd /mnt/c && cmd.exe /c 'echo %USERPROFILE%' 2>/dev/null | tr -d '\r' ) || true
    [[ -n $p ]] || die "Nie można ustalić katalogu użytkownika Windows"
    wslpath -u "$p"
}

wslconfig_commit() {
    local file=$1 input=$2 output=$3 crlf="$3.crlf"
    sed 's/$/\r/' "$output" > "$crlf" || {
        rm -f -- "$input" "$output" "$crlf"
        return 1
    }
    if [[ -f $file ]]; then
        chmod --reference="$file" "$crlf" 2>/dev/null || true
    fi
    mv -- "$crlf" "$file" || { rm -f -- "$input" "$output" "$crlf"; return 1; }
    rm -f -- "$input" "$output"
}

wslconfig_set_kernel() {
    local file=$1 value=$2 input output kernel_line
    input=$(mktemp) || return 1
    output=$(mktemp "${file}.XXXXXX") || { rm -f -- "$input"; return 1; }
    if [[ -f $file ]]; then
        tr -d '\r' < "$file" > "$input" || { rm -f -- "$input" "$output"; return 1; }
    fi

    kernel_line="kernel=$value"
    if ! WSL_KERNEL_LINE="$kernel_line" awk '
        BEGIN { in_wsl2 = 0; seen_wsl2 = 0 }
        /^[[:space:]]*\[[^]]+\][[:space:]]*$/ {
            in_wsl2 = tolower($0) ~ /^[[:space:]]*\[wsl2\][[:space:]]*$/
            print
            if (in_wsl2 && !seen_wsl2) {
                print ENVIRON["WSL_KERNEL_LINE"]
                seen_wsl2 = 1
            }
            next
        }
        in_wsl2 && tolower($0) ~ /^[ \t]*kernel[ \t]*=/ { next }
        { print }
        END {
            if (!seen_wsl2) {
                if (NR > 0) print ""
                print "[wsl2]"
                print ENVIRON["WSL_KERNEL_LINE"]
            }
        }
    ' "$input" > "$output"; then
        rm -f -- "$input" "$output"
        return 1
    fi

    wslconfig_commit "$file" "$input" "$output"
}

wslconfig_unset_kernel() {
    local file=$1 input output
    [[ -f $file ]] || return 0
    input=$(mktemp) || return 1
    output=$(mktemp "${file}.XXXXXX") || { rm -f -- "$input"; return 1; }
    tr -d '\r' < "$file" > "$input" || { rm -f -- "$input" "$output"; return 1; }
    if ! awk -v sub_dir="$WIN_KERNEL_SUBDIR" '
        /^[[:space:]]*\[[^]]+\][[:space:]]*$/ {
            in_wsl2 = tolower($0) ~ /^[[:space:]]*\[wsl2\][[:space:]]*$/
        }
        in_wsl2 && tolower($0) ~ /^[ \t]*kernel[ \t]*=/ && index(tolower($0), tolower(sub_dir)) { next }
        { print }
    ' "$input" > "$output"; then
        rm -f -- "$input" "$output"
        return 1
    fi
    wslconfig_commit "$file" "$input" "$output"
}

cmd_install() {
    require_wsl
    local src
    case "${1:-}" in
        --latest)
            [[ $# == 1 ]] || die 'Użycie: install --latest'
            src=$(download_release_kernel) || die 'Nie udało się pobrać jądra z GitHub Release'
            ;;
        --from)
            [[ $# == 2 && -n ${2:-} ]] || die 'Użycie: install --from PLIK'
            src=$2
            ;;
        *) die 'Użyj: install --latest albo install --from PLIK' ;;
    esac
    [[ -f $src ]] || die "Brak pliku jądra: $src"
    if [[ -f $src.sha256 ]]; then
        ( cd "$(dirname "$src")" && sha256sum -c "$(basename "$src").sha256" ) \
            || die "Suma kontrolna się nie zgadza"
    fi

    local home dest_dir hash dest dest_win value conf
    home=$(win_home)
    dest_dir="$home/$WIN_KERNEL_SUBDIR"
    mkdir -p "$dest_dir"
    hash=$(sha256sum "$src" | cut -c1-8)
    dest="$dest_dir/kernel-minix-$hash"
    cp -f "$src" "$dest"

    dest_win=$(wslpath -w "$dest")
    value=${dest_win//\\/\\\\}
    conf="$home/.wslconfig"
    backup_wslconfig "$conf"
    wslconfig_set_kernel "$conf" "$value"

    info "Jądro: $dest_win"
    info "Wpis w $(wslpath -w "$conf"):"
    grep -i '^kernel' "$conf" | tr -d '\r' | sed 's/^/     /'
    echo
    echo "Teraz wpisz w wierszu poleceń:  wsl.exe --shutdown"
    echo "Potem otwórz WSL ponownie i sprawdź:  $(script_command) check"
}

backup_wslconfig() {
    local file=$1 backup suffix=1
    [[ -f $file ]] || return 0
    backup="$file.bak-$(date +%Y%m%d%H%M%S)"
    while [[ -e $backup ]]; do
        backup="$file.bak-$(date +%Y%m%d%H%M%S)-$suffix"
        suffix=$((suffix + 1))
    done
    cp -p -- "$file" "$backup" || die "Nie udało się utworzyć kopii konfiguracji: $backup"
    info "Kopia konfiguracji: $backup"
}

cmd_uninstall() {
    require_wsl
    local conf
    conf="$(win_home)/.wslconfig"
    backup_wslconfig "$conf"
    wslconfig_unset_kernel "$conf"
    info "Usunięto wpis kernel= z $(wslpath -w "$conf")"
    echo "Teraz wpisz w wierszu poleceń:  wsl.exe --shutdown"
}

cmd_help() { sed -n '3,8{s/^# \{0,1\}//;p;}' "${BASH_SOURCE[0]}"; }

main() {
    case "${1:-help}" in
        check)     cmd_check ;;
        install)   shift; cmd_install "$@" ;;
        uninstall) cmd_uninstall ;;
        help|-h|--help) cmd_help ;;
        *) cmd_help; exit 1 ;;
    esac
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
    main "$@"
fi
