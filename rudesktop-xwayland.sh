#!/usr/bin/env bash
#
# Запускает RuDesktop через XWayland (GTK/X11, Qt/XCB).
#
# Что делает:
#   * создаёт drop-in'ы для user-служб rudesktop-user и rudesktop-tray;
#   * создаёт пользовательский ярлык, перекрывающий системный;
#   * перезапускает службы, только если что-то изменилось.
#
# Использование:
#   rudesktop-xwayland.sh [--no-restart] [--yes] [--uninstall] [--help]

set -Eeuo pipefail

readonly CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
readonly DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
readonly UNITS=(rudesktop-user.service rudesktop-tray.service)
readonly SYSTEM_DESKTOP="/usr/share/applications/rudesktop.desktop"
readonly USER_DESKTOP="$DATA_HOME/applications/rudesktop.desktop"
readonly ENV_VARS="GDK_BACKEND=x11 QT_QPA_PLATFORM=xcb"
readonly KEEP_BACKUPS=3

CHANGED=0
DO_RESTART=1
ASSUME_YES=0
UNINSTALL=0
TMPFILES=()

cleanup() {
    if (( ${#TMPFILES[@]} )); then
        rm -f -- "${TMPFILES[@]}"
    fi
}
trap cleanup EXIT

die()  { echo "Ошибка: $*" >&2; exit 1; }
warn() { echo "Внимание: $*" >&2; }

usage() {
    sed -n '2,12p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
}

dropin_path() { echo "$CONFIG_HOME/systemd/user/${1}.d/override.conf"; }

unit_exists() { systemctl --user cat "$1" &>/dev/null; }

backup_file() {
    local file=$1 old=()
    cp -a -- "$file" "${file}.bak.$(date +%Y%m%d-%H%M%S)"
    # Храним только последние KEEP_BACKUPS копий.
    mapfile -t old < <(ls -1t -- "$file".bak.* 2>/dev/null | tail -n +$((KEEP_BACKUPS + 1)))
    if (( ${#old[@]} )); then
        rm -f -- "${old[@]}"
    fi
}

# Читает содержимое из stdin и атомарно записывает в $1, если оно изменилось.
write_file() {
    local destination=$1 temporary
    mkdir -p -- "$(dirname -- "$destination")"
    temporary=$(mktemp -- "${destination}.tmp.XXXXXX")
    TMPFILES+=("$temporary")
    cat > "$temporary"
    chmod 0644 -- "$temporary"

    if [[ -f $destination ]] && cmp -s -- "$temporary" "$destination"; then
        echo "Без изменений: $destination"
        return 0
    fi

    if [[ -f $destination ]]; then
        backup_file "$destination"
    fi

    mv -f -- "$temporary" "$destination"
    CHANGED=1
    echo "Создано/обновлено: $destination"
}

parse_args() {
    while (( $# )); do
        case $1 in
            --no-restart) DO_RESTART=0 ;;
            -y|--yes)     ASSUME_YES=1 ;;
            --uninstall)  UNINSTALL=1 ;;
            -h|--help)    usage; exit 0 ;;
            *)            die "неизвестный аргумент: $1 (см. --help)" ;;
        esac
        shift
    done
}

check_environment() {
    command -v systemctl >/dev/null || die "systemctl не найден"
    systemctl --user show-environment &>/dev/null \
        || die "user-экземпляр systemd недоступен (нет активной пользовательской сессии?)"

    if [[ ${XDG_SESSION_TYPE:-} != wayland ]]; then
        warn "сессия не Wayland (XDG_SESSION_TYPE=${XDG_SESSION_TYPE:-не задан}); переопределение, скорее всего, не нужно."
    fi

    # GDK_BACKEND=x11 без DISPLAY приведёт к падению службы.
    if ! systemctl --user show-environment | grep -q '^DISPLAY='; then
        if [[ -n ${DISPLAY:-} ]]; then
            echo "В окружение systemd --user не передан DISPLAY, импортирую."
            systemctl --user import-environment DISPLAY ${XAUTHORITY:+XAUTHORITY}
        else
            warn "DISPLAY не задан ни в systemd --user, ни в текущей оболочке. Запустите скрипт из графической сессии."
        fi
    fi
}

confirm_restart() {
    (( ASSUME_YES )) && return 0
    [[ -t 0 ]] || return 0
    local answer
    read -r -p "Перезапуск служб может оборвать активную удалённую сессию. Продолжить? [y/N] " answer
    [[ $answer =~ ^[yYдД] ]]
}

restart_units() {
    local unit
    for unit in "${UNITS[@]}"; do
        if unit_exists "$unit"; then
            # try-restart: перезапускает только уже запущенную службу.
            systemctl --user try-restart "$unit" || warn "не удалось перезапустить $unit"
        else
            warn "юнит не найден: $unit"
        fi
    done
}

apply_changes() {
    local unit
    if (( CHANGED )); then
        systemctl --user daemon-reload
        if (( DO_RESTART )); then
            if confirm_restart; then
                restart_units
            else
                echo "Перезапуск пропущен по запросу пользователя."
            fi
        else
            echo "Перезапуск пропущен (--no-restart). Выполните вручную:"
            for unit in "${UNITS[@]}"; do
                echo "  systemctl --user restart $unit"
            done
        fi
    else
        echo "Изменений нет, перезапуск не нужен."
    fi

    if command -v update-desktop-database >/dev/null 2>&1; then
        update-desktop-database "$DATA_HOME/applications" >/dev/null 2>&1 || true
    fi
}

install_dropins() {
    local unit
    for unit in "${UNITS[@]}"; do
        write_file "$(dropin_path "$unit")" <<'UNIT'
[Service]
Environment=GDK_BACKEND=x11
Environment=QT_QPA_PLATFORM=xcb
UNIT
    done
}

install_desktop_file() {
    if [[ -f $SYSTEM_DESKTOP ]]; then
        # За основу берём системный ярлык: сохраняются локализации, %u/%U,
        # Actions и прочие поля. Меняем только команды запуска.
        sed -E "s|^Exec=|Exec=env $ENV_VARS |" -- "$SYSTEM_DESKTOP" \
            | write_file "$USER_DESKTOP"
    else
        local bin
        bin=$(command -v rudesktop) || die "rudesktop не найден в PATH и нет $SYSTEM_DESKTOP"
        warn "системный ярлык не найден, создаю свой (проверьте StartupWMClass: xprop WM_CLASS)."
        write_file "$USER_DESKTOP" <<DESKTOP
[Desktop Entry]
Version=1.0
Name=RuDesktop
GenericName=Remote Desktop
Comment=Remote Desktop
Exec=env $ENV_VARS $bin %u
TryExec=$bin
Icon=rudesktop
Terminal=false
Type=Application
StartupNotify=true
StartupWMClass=rudesktop
Categories=Network;RemoteAccess;
MimeType=x-scheme-handler/rudesktop;
DESKTOP
    fi

    if command -v desktop-file-validate >/dev/null 2>&1; then
        desktop-file-validate "$USER_DESKTOP" || warn "desktop-file-validate нашёл замечания"
    fi
}

uninstall() {
    local unit file
    for unit in "${UNITS[@]}"; do
        file=$(dropin_path "$unit")
        if [[ -f $file ]]; then
            rm -f -- "$file"
            rmdir --ignore-fail-on-non-empty -- "$(dirname -- "$file")" 2>/dev/null || true
            CHANGED=1
            echo "Удалено: $file"
        fi
    done
    if [[ -f $USER_DESKTOP ]]; then
        rm -f -- "$USER_DESKTOP"
        CHANGED=1
        echo "Удалено: $USER_DESKTOP"
    fi
    echo "Файлы *.bak.* не тронуты, удалите их вручную при необходимости."
}

verify() {
    local unit pid
    echo
    echo "Проверка:"
    for unit in "${UNITS[@]}"; do
        if ! unit_exists "$unit"; then
            echo "  $unit: юнит не найден"
            continue
        fi
        echo "  $unit: $(systemctl --user is-active "$unit" || true)"
        pid=$(systemctl --user show -p MainPID --value "$unit")
        if [[ $pid != 0 && -r /proc/$pid/environ ]]; then
            tr '\0' '\n' < "/proc/$pid/environ" \
                | grep -E '^(GDK_BACKEND|QT_QPA_PLATFORM)=' | sed 's/^/    /' || true
        fi
    done
    if command -v xlsclients >/dev/null 2>&1; then
        echo "  X11-клиенты RuDesktop:"
        xlsclients 2>/dev/null | grep -i rudesktop | sed 's/^/    /' \
            || echo "    не найдены (окно ещё не открыто?)"
    fi
}

main() {
    parse_args "$@"
    check_environment

    if (( UNINSTALL )); then
        uninstall
    else
        install_dropins
        install_desktop_file
    fi

    apply_changes

    if (( ! UNINSTALL )); then
        verify
        echo
        echo "В меню приложений используйте пользовательский ярлык RuDesktop."
    fi
}

main "$@"
