#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"

die() {
    printf 'BŁĄD: %s\n' "$*" >&2
    exit 1
}

print_help() {
    cat <<'HELP'
Przygotowanie środowiska MINIX Toolkit w WSL2

Użycie:
  bash setup.sh       Przygotuj środowisko i uruchom menu
  bash setup.sh help  Wyświetl tę pomoc

HELP
}

require_wsl2() {
    local kernel_release
    kernel_release="$(uname -r)"
    [[ "${kernel_release,,}" == *microsoft* && "${kernel_release,,}" == *wsl2* ]] \
        || die 'Ten skrypt wymaga WSL2. Uruchom go z terminala dystrybucji WSL.'
}

install_dependencies() {
    local -a packages=()

    command -v sudo >/dev/null 2>&1 || die 'Nie znaleziono sudo.'
    command -v wget >/dev/null 2>&1 || packages+=(wget)
    command -v qemu-system-i386 >/dev/null 2>&1 || packages+=(qemu-system-x86)
    command -v zip >/dev/null 2>&1 || packages+=(zip)
    command -v nano >/dev/null 2>&1 || packages+=(nano)
    command -v fuser >/dev/null 2>&1 || packages+=(psmisc)
    command -v mount >/dev/null 2>&1 && command -v umount >/dev/null 2>&1 \
        || packages+=(util-linux)

    if (( ${#packages[@]} == 0 )); then
        echo 'Wymagane pakiety są już zainstalowane.'
        return
    fi

    command -v apt-get >/dev/null 2>&1 \
        || die 'Automatyczna instalacja obsługuje dystrybucje Debian/Ubuntu z apt-get.'
    printf 'Zainstaluję brakujące pakiety: %s\n' "${packages[*]}"
    sudo apt-get update
    sudo apt-get install -y "${packages[@]}"

    command -v wget >/dev/null 2>&1 || die 'Po instalacji nadal brakuje wget.'
    command -v qemu-system-i386 >/dev/null 2>&1 || die 'Po instalacji nadal brakuje qemu-system-i386.'
    command -v zip >/dev/null 2>&1 || die 'Po instalacji nadal brakuje zip.'
    command -v nano >/dev/null 2>&1 || die 'Po instalacji nadal brakuje nano.'
    command -v fuser >/dev/null 2>&1 || die 'Po instalacji nadal brakuje fuser (pakiet psmisc).'
    command -v mount >/dev/null 2>&1 && command -v umount >/dev/null 2>&1 \
        || die 'Po instalacji nadal brakuje mount lub umount.'
}

prepare_wsl_kernel() {
    local answer

    if bash "$SCRIPT_DIR/wsl-kernel.sh" check; then
        return
    fi

    echo
    echo 'Jądro WSL nie obsługuje MINIX FS lub urządzeń loop, wymaganych do zamontowania obrazu.'
    read -r -p 'Czy pobrać i zainstalować jądro z GitHub Release? Zmieni to .wslconfig i wymaga restartu WSL [t/N]: ' answer
    case "$answer" in
        t|T|tak|TAK|y|Y|yes|YES)
            bash "$SCRIPT_DIR/wsl-kernel.sh" install --latest
            echo
            echo 'Jądro zainstalowane. Zapisano kopię poprzedniego .wslconfig.'
            echo 'W PowerShellu lub CMD wykonaj: wsl --shutdown'
            echo 'Otwórz ponownie WSL, przejdź do katalogu repozytorium i uruchom ponownie: bash setup.sh'
            exit 0
            ;;
        *)
            echo 'Możesz później wykonać: bash wsl-kernel.sh install --latest'
            echo 'Następnie w Windows: wsl --shutdown, otwórz WSL i ponownie uruchom bash setup.sh.'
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

    [[ -t 0 ]] || die 'Uruchom skrypt w terminalu interaktywnym.'
    require_wsl2
    install_dependencies
    prepare_wsl_kernel

    echo
    echo 'Wszystko jest gotowe. Uruchamiam menu MINIX; sudo może poprosić o hasło.'
    exec sudo bash "$SCRIPT_DIR/minix.sh" menu
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main "$@"
fi
