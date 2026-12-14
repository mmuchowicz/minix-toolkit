#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
CONFIG_FILE="$SCRIPT_DIR/config/minix.conf"

die() {
    printf 'BŁĄD: %s\n' "$*" >&2
    exit 1
}

print_help() {
    cat <<'HELP'
Przygotowanie środowiska MINIX Toolkit w WSL2

Użycie:
  bash setup.sh       Przygotuj środowisko, wybierz profil i uruchom menu
  bash setup.sh help  Wyświetl tę pomoc

HELP
}

require_wsl2() {
    local kernel_release
    kernel_release="$(uname -r)"
    [[ "${kernel_release,,}" == *microsoft* && "${kernel_release,,}" == *wsl2* ]] \
        || die 'Ten skrypt wymaga WSL2. Uruchom go z terminala dystrybucji WSL'
}

install_dependencies() {
    local -a packages=()

    command -v sudo >/dev/null 2>&1 || die 'Nie znaleziono sudo'
    command -v wget >/dev/null 2>&1 || packages+=(wget)
    command -v qemu-system-i386 >/dev/null 2>&1 || packages+=(qemu-system-x86)
    command -v zip >/dev/null 2>&1 || packages+=(zip)
    command -v nano >/dev/null 2>&1 || packages+=(nano)
    command -v fuser >/dev/null 2>&1 || packages+=(psmisc)
    command -v mount >/dev/null 2>&1 && command -v umount >/dev/null 2>&1 \
        || packages+=(util-linux)

    if (( ${#packages[@]} == 0 )); then
        echo 'Wymagane pakiety są już zainstalowane'
        return
    fi

    command -v apt-get >/dev/null 2>&1 \
        || die 'Automatyczna instalacja obsługuje dystrybucje Debian/Ubuntu z apt-get'
    printf 'Zainstaluję brakujące pakiety: %s\n' "${packages[*]}"
    sudo apt-get update
    sudo apt-get install -y "${packages[@]}"

    command -v wget >/dev/null 2>&1 || die 'Po instalacji nadal brakuje wget'
    command -v qemu-system-i386 >/dev/null 2>&1 || die 'Po instalacji nadal brakuje qemu-system-i386'
    command -v zip >/dev/null 2>&1 || die 'Po instalacji nadal brakuje zip'
    command -v nano >/dev/null 2>&1 || die 'Po instalacji nadal brakuje nano'
    command -v fuser >/dev/null 2>&1 || die 'Po instalacji nadal brakuje fuser'
    command -v mount >/dev/null 2>&1 && command -v umount >/dev/null 2>&1 \
        || die 'Po instalacji nadal brakuje mount lub umount'
}

ensure_config_file() {
    mkdir -p -- "$(dirname -- "$CONFIG_FILE")" || die 'Nie można utworzyć katalogu config'
    if [[ ! -e "$CONFIG_FILE" && ! -L "$CONFIG_FILE" ]]; then
        ( umask 077
            set -o noclobber
            cat > "$CONFIG_FILE" <<'CONFIG'
CLION_CMD=clion
CLION_WSL_DISTRO=''
CONFIG
        ) 2>/dev/null || true
    fi
    [[ -f "$CONFIG_FILE" ]] || die "Konfiguracja nie jest zwykłym plikiem: $CONFIG_FILE"
}

update_config_setting() {
    local key="$1" value="$2" shell_value replacement temporary
    ensure_config_file
    printf -v shell_value '%q' "$value"
    replacement="$key=$shell_value"
    temporary="$(mktemp "$CONFIG_FILE.XXXXXX")"

    if ! CONFIG_KEY="$key" CONFIG_REPLACEMENT="$replacement" awk '
        BEGIN { updated = 0 }
        $0 ~ "^[[:space:]]*" ENVIRON["CONFIG_KEY"] "[[:space:]]*=" {
            if (!updated) print ENVIRON["CONFIG_REPLACEMENT"]
            updated = 1
            next
        }
        { print }
        END { if (!updated) print ENVIRON["CONFIG_REPLACEMENT"] }
    ' "$CONFIG_FILE" > "$temporary"; then
        rm -f -- "$temporary"
        die "Nie udało się zaktualizować ustawienia $key."
    fi

    chmod --reference="$CONFIG_FILE" "$temporary" 2>/dev/null || true
    mv -- "$temporary" "$CONFIG_FILE"
}

configure_clion() {
    local answer launcher distro first_character last_character

    read -r -p 'Czy skonfigurować opcjonalną integrację z CLionem? [t/N]: ' answer
    case "$answer" in
        t|T|tak|TAK|y|Y|yes|YES) ;;
        *) echo 'Pomijam konfigurację CLiona; można ją dodać później przez bash setup.sh'; return 0 ;;
    esac

    printf '\nŚcieżka do programu CLion (możesz wkleić ścieżkę Windows, np. C:\\Program Files\\JetBrains\\CLion\\bin\\clion64.exe)\n'
    read -r -p 'Ścieżka: ' launcher
    launcher="${launcher:-clion}"

    if (( ${#launcher} >= 2 )); then
        first_character="${launcher:0:1}"
        last_character="${launcher: -1}"
        if [[ ( "$first_character" == '"' && "$last_character" == '"' ) \
            || ( "$first_character" == "'" && "$last_character" == "'" ) ]]; then
            launcher="${launcher:1:${#launcher}-2}"
        fi
    fi
    if [[ "$launcher" =~ ^[A-Za-z]:[\\/].* ]]; then
        command -v wslpath >/dev/null 2>&1 || die 'Nie znaleziono wslpath, nie mogę przekształcić ścieżki Windows'
        launcher="$(wslpath -u "$launcher")"
    fi

    if [[ "$launcher" != clion ]] && [[ ! -x "$launcher" ]] \
        && ! command -v "$launcher" >/dev/null 2>&1; then
        die "Nie znaleziono programu '$launcher'. Sprawdź ścieżkę i uruchom setup.sh ponownie"
    fi

    distro="${WSL_DISTRO_NAME:-}"
    if [[ "${launcher,,}" == *.exe && -z "$distro" ]]; then
        read -r -p 'Nazwa dystrybucji WSL (wynik polecenia wsl -l -q w Windows): ' distro
        [[ -n "$distro" ]] || die 'Windowsowy CLion wymaga nazwy dystrybucji WSL'
    fi

    update_config_setting CLION_CMD "$launcher"
    update_config_setting CLION_WSL_DISTRO "$distro"
    echo 'Zapisano ustawienia CLion w config/minix.conf'
    if [[ "$launcher" == clion ]] && ! command -v clion >/dev/null 2>&1; then
        echo 'Nie znaleziono polecenia clion w PATH; opcja otwierania CLiona w menu zadziała po podaniu jego ścieżki'
    fi
}

choose_minix_profile() {
    local choice

    echo
    echo 'Wybierz profil MINIX:'
    echo '  1) MINIX 2.0.3 (domyślny)'
    echo '  2) MINIX 3 x86'
    read -r -p 'Wybór [1]: ' choice || choice=''
    case "${choice:-1}" in
        1) SETUP_MINIX_PROFILE=minix203 ;;
        2) SETUP_MINIX_PROFILE=minix3 ;;
        *) die 'Nieprawidłowy wybór profilu. Wybierz 1 lub 2' ;;
    esac
}

prepare_wsl_kernel() {
    local answer

    if bash "$SCRIPT_DIR/wsl-kernel.sh" check; then
        return
    fi

    echo
    echo 'Jądro WSL nie obsługuje MINIX FS lub urządzeń loop, wymaganych do zamontowania obrazu'
    read -r -p 'Czy pobrać i zainstalować jądro z GitHub Release? Zmieni to .wslconfig i wymaga restartu WSL [t/N]: ' answer
    case "$answer" in
        t|T|tak|TAK|y|Y|yes|YES)
            bash "$SCRIPT_DIR/wsl-kernel.sh" install --latest
            echo
            echo 'Jądro zainstalowane. Zapisano kopię poprzedniego .wslconfig'
            echo 'Wpisz w wierszu poleceń: wsl.exe --shutdown'
            echo 'Otwórz ponownie WSL, przejdź do katalogu repozytorium i uruchom ponownie: bash setup.sh'
            exit 0
            ;;
        *)
            echo 'Możesz później wykonać: bash wsl-kernel.sh install --latest'
            echo 'Następnie w Windows: wsl.exe --shutdown, otwórz WSL i ponownie uruchom bash setup.sh'
            exit 1
            ;;
    esac
}

main() {
    case "${1:-}" in
        help|-h|--help)
            print_help
            return 0
            ;;
        '') ;;
        *) die "Nieznany argument: $1. Użyj: bash setup.sh help" ;;
    esac

    [[ -t 0 ]] || die 'Uruchom skrypt w terminalu interaktywnym'
    require_wsl2
    install_dependencies
    prepare_wsl_kernel
    ensure_config_file
    configure_clion
    choose_minix_profile

    echo
    echo 'Wszystko jest gotowe. Uruchamiam menu MINIX; sudo może poprosić o hasło'
    exec sudo bash "$SCRIPT_DIR/minix.sh" --profile "$SETUP_MINIX_PROFILE" menu
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main "$@"
fi
