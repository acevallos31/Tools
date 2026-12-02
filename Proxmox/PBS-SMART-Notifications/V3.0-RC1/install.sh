#!/bin/bash
set -Eeuo pipefail
umask 077

RELEASE=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
BASE="/opt/pbs/smart-alerts"
SYSTEMD="/etc/systemd/system"
STATE="/var/lib/pbs-storage-watchdog"
BACKUPS="/var/backups/pbs-smart-alerts/deployments"
LOCK="/run/pbs-storage-watchdog.lock"
DEPLOY_LOCK="/run/pbs-smart-alerts-deploy.lock"
JOURNAL="$BACKUPS/in-progress"
FILES_CHANGED=0
DEPLOY_BACKUP=""
OPERATION=install

TIMERS=(
    pbs-storage-watchdog.timer
    pbs-smart-queue.timer
    pbs-alert-ingress.timer
)

SERVICES=(
    pbs-storage-watchdog.service
    pbs-smart-queue.service
    pbs-alert-ingress.service
)

TIMEOUT_OVERRIDE="$SYSTEMD/pbs-storage-watchdog.service.d/10-timeout.conf"

[ "$(id -u)" -eq 0 ] || {
    echo "ERROR: Root required"
    exit 1
}

atomic_install() {
    local source="$1"
    local target="$2"
    local mode="$3"
    local temp

    mkdir -p "$(dirname "$target")"

    temp=$(mktemp "$(dirname "$target")/.pbs-install.XXXXXX")

    install -m "$mode" "$source" "$temp"
    sync -f "$temp"
    mv -fT "$temp" "$target"
    sync -f "$(dirname "$target")"
}

targets() {
    local file

    for file in "$RELEASE/bin/"*; do
        printf '%s\n' "$BASE/$(basename "$file")"
    done

    while IFS= read -r file; do
        printf '%s\n' "$SYSTEMD/${file#"$RELEASE/systemd/"}"
    done < <(find "$RELEASE/systemd" -type f | sort)

    printf '%s\n' "$TIMEOUT_OVERRIDE"
}

check_release() {
    echo "===== RELEASE INTEGRITY ====="

    (
        cd "$RELEASE"
        sha256sum -c SHA256SUMS
    )

    echo "===== REQUIRED COMMANDS ====="

    for command in \
        python3 docker systemctl flock \
        findmnt timeout sha256sum
    do
        command -v "$command" >/dev/null
        echo "$command: OK"
    done

    echo "===== STORAGE VALIDATION ====="

    "$RELEASE/bin/pbs-storage-check"

    echo "===== CONTAINER VALIDATION ====="

    test "$("$RELEASE/bin/pbs-container-control" status)" = "RUNNING"

    test "$(docker inspect \
        -f '{{.State.Health.Status}}' pbs)" = "healthy"

    test "$(docker inspect \
        -f '{{.HostConfig.RestartPolicy.Name}}' pbs)" = "no"

    echo "PBS container: PASS"

    echo "===== PROTECTION VALIDATION ====="

    test ! -e "$STATE/critical.lock"
    test ! -e "$STATE/recovery.in-progress"
    test ! -e /run/pbs-storage-watchdog.fail

    systemctl is-active --quiet pbs-guard.service
    systemctl is-active --quiet smartmontools.service

    echo "Protection state: PASS"

    echo "===== SMTP CONFIGURATION ====="

    "$RELEASE/bin/pbs-smtp-fallback" --check

    echo "===== SQLITE VALIDATION ====="

    python3 - <<'PY'
import sqlite3
from pathlib import Path

path = Path("/var/spool/pbs-smart-mail/queue.sqlite3")
if not path.is_file() or path.is_symlink():
    raise SystemExit("Existing SQLite database required")
with sqlite3.connect(path.as_uri() + "?mode=ro", uri=True) as conn:
    assert conn.execute(
        "PRAGMA integrity_check"
    ).fetchall() == [("ok",)]

print("SQLite integrity: PASS")
PY

    echo "===== PRECHECK COMPLETE ====="
}

wait_workers() {
    local service
    local status

    for service in "${SERVICES[@]}"; do
        for attempt in $(seq 1 100); do
            status=$(systemctl show "$service" \
                -p ActiveState --value)

            case "$status" in
                inactive|failed|"")
                    break
                    ;;
            esac

            sleep 5
        done

        case "$status" in
            inactive|failed|"")
                ;;
            *)
                echo "ERROR: Worker did not finish: $service"
                return 1
                ;;
        esac
    done
}

stop_timers() {
    local timer

    for timer in "${TIMERS[@]}"; do
        if systemctl is-active --quiet "$timer"; then
            systemctl stop "$timer"
        fi
        case "$(systemctl show "$timer" -p ActiveState --value)" in
            inactive|failed) ;;
            *) echo "Timer not stopped: $timer" >&2; return 1 ;;
        esac
    done
}

save_backup() {
    local backup="$1"
    local target
    local timer

    install -d -m 700 "$backup/files"

    targets > "$backup/targets"

    while IFS= read -r target; do
        if [ -f "$target" ]; then
            mkdir -p "$backup/files$(dirname "$target")"
            cp -a "$target" "$backup/files$target"
        fi
    done < "$backup/targets"

    for timer in "${TIMERS[@]}"; do
        if systemctl is-enabled --quiet "$timer"; then
            echo "$timer" >> "$backup/enabled"
        fi

        if systemctl is-active --quiet "$timer"; then
            echo "$timer" >> "$backup/active"
        fi
    done

    touch "$backup/enabled" "$backup/active"

    python3 - "$backup" <<'PY'
import sqlite3
import sys
from pathlib import Path

path = Path(sys.argv[1]) / "queue-before-install.sqlite3"

with sqlite3.connect(
    "/var/spool/pbs-smart-mail/queue.sqlite3"
) as source:
    with sqlite3.connect(path) as target:
        source.backup(target)

print("SQLite safety backup: PASS")
PY

    sync -f "$backup"

    echo "Backup: $backup"
}

restore_timers() {
    local backup="$1"
    local timer

    for timer in "${TIMERS[@]}"; do
        if grep -Fxq "$timer" "$backup/enabled"; then
            systemctl enable "$timer"
        else
            systemctl disable "$timer" 2>/dev/null || true
        fi

        if grep -Fxq "$timer" "$backup/active"; then
            systemctl start "$timer"
        fi
    done
}

restore_files() {
    local backup="$1"
    local target
    local mode
    local timer

    for timer in "${TIMERS[@]}"; do
        if ! grep -Fxq "$timer" "$backup/enabled" && systemctl is-enabled --quiet "$timer"; then
            systemctl disable "$timer"
        fi
    done
    while IFS= read -r target; do
        if [ -f "$backup/files$target" ]; then
            mode=$(stat -c '%a' "$backup/files$target")

            atomic_install \
                "$backup/files$target" \
                "$target" "$mode"
        else
            rm -f "$target"
        fi
    done < "$backup/targets"

    systemctl daemon-reload

    echo "Previous component versions restored"
    echo "Live SQLite database preserved"
}

already_installed() {
    local file

    for file in "$RELEASE/bin/"*; do
        cmp -s "$file" "$BASE/$(basename "$file")" \
            || return 1
    done

    while IFS= read -r file; do
        cmp -s "$file" \
            "$SYSTEMD/${file#"$RELEASE/systemd/"}" \
            || return 1
    done < <(find "$RELEASE/systemd" -type f)

    test ! -e "$TIMEOUT_OVERRIDE" || return 1

    for timer in "${TIMERS[@]}"; do
        systemctl is-enabled --quiet "$timer" || return 1
        systemctl is-active --quiet "$timer" || return 1
    done

    return 0
}

install_release() {
    local backup
    local file

    check_release

    if already_installed; then
        echo "Release already installed"
        echo "No changes required"
        return 0
    fi

    install -d -m 700 "$BACKUPS"

    backup=$(mktemp -d \
        "$BACKUPS/$(date +%Y%m%d-%H%M%S).XXXXXX")

    save_backup "$backup"

    write_pointer "$JOURNAL" "$backup"
    DEPLOY_BACKUP="$backup"
    trap 'deployment_failure "$DEPLOY_BACKUP"' EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM

    stop_timers
    wait_workers

    exec 9>"$LOCK"
    flock -w 30 9

    test ! -e "$STATE/critical.lock"
    test ! -e "$STATE/recovery.in-progress"
    test ! -e /run/pbs-storage-watchdog.fail

    "$RELEASE/bin/pbs-storage-check"
    require_empty_sources
    systemctl stop smartmontools.service
    FILES_CHANGED=1

    install -d -m 700 \
        /var/spool/pbs-smart-inbox \
        /var/spool/pbs-smart-mail \
        "$STATE/events"

    echo "===== INSTALL COMPONENTS ====="

    for file in "$RELEASE/bin/"*; do
        atomic_install "$file" \
            "$BASE/$(basename "$file")" 750
    done

    echo "===== INSTALL SYSTEMD UNITS ====="

    while IFS= read -r file; do
        atomic_install "$file" \
            "$SYSTEMD/${file#"$RELEASE/systemd/"}" 644
    done < <(find "$RELEASE/systemd" -type f)

    rm -f "$TIMEOUT_OVERRIDE"

    systemctl daemon-reload

    echo "===== VALIDATE INSTALLED SERVICES ====="

    systemd-analyze --generators=yes verify \
        "$SYSTEMD/pbs-storage-watchdog.service" \
        "$SYSTEMD/pbs-smart-queue.service" \
        "$SYSTEMD/pbs-alert-ingress.service" \
        "$SYSTEMD/pbs-guard.service"

    "$BASE/pbs-guard-recovery-check"

    "$BASE/pbs-smart-queue" status
    "$BASE/pbs-storage-check"

    test "$(systemctl show pbs-storage-watchdog.service \
        -p TimeoutStartUSec --value)" = "10min"

    flock -u 9

    echo "===== ENABLE TIMERS ====="

    for timer in "${TIMERS[@]}"; do
        systemctl enable --now "$timer"
    done

    write_pointer "$BACKUPS/last-deployment" "$backup"
    systemctl start smartmontools.service
    systemctl is-active --quiet smartmontools.service
    rm -f "$JOURNAL"
    sync -f "$BACKUPS"
    trap - EXIT INT TERM

    echo "===== INSTALLATION COMPLETE ====="
    echo "Rollback backup: $backup"
}

rollback_release() {
    local backup="${1:-}"

    if [ -z "$backup" ]; then
        if [ -f "$JOURNAL" ]; then
            backup=$(cat "$JOURNAL")
        else
            backup=$(cat "$BACKUPS/last-deployment")
        fi
    fi

    test -f "$backup/targets"
    test -d "$backup/files"

    case "$(realpath "$backup")" in
        "$BACKUPS/"*)
            ;;
        *)
            echo "ERROR: Invalid backup directory"
            exit 1
            ;;
    esac

    test ! -e "$STATE/critical.lock"
    test ! -e "$STATE/recovery.in-progress"
    require_empty_sources
    write_pointer "$JOURNAL" "$backup"
    DEPLOY_BACKUP="$backup"
    trap 'deployment_failure "$DEPLOY_BACKUP"' EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM
    systemctl stop smartmontools.service
    stop_timers
    wait_workers
    exec 9>"$LOCK"
    flock -w 30 9
    test ! -e "$STATE/critical.lock"
    test ! -e "$STATE/recovery.in-progress"
    require_empty_sources
    FILES_CHANGED=1
    restore_files "$backup"
    flock -u 9
    restore_timers "$backup"
    systemctl start smartmontools.service
    systemctl is-active --quiet smartmontools.service
    rm -f "$JOURNAL"
    sync -f "$BACKUPS"
    trap - EXIT INT TERM

    echo "===== ROLLBACK COMPLETE ====="
    echo "No PBS restart performed"
}

write_pointer() {
    local temp
    temp=$(mktemp "$BACKUPS/.pointer.XXXXXX")
    printf '%s\n' "$2" > "$temp"
    sync -f "$temp"
    mv -fT "$temp" "$1"
    sync -f "$BACKUPS"
}

require_empty_sources() {
    python3 - <<'PY2'
from pathlib import Path
import json
for directory in (Path("/var/spool/pbs-smart-inbox"), Path("/var/lib/pbs-storage-watchdog/events")):
    if any(directory.glob("*.json")):
        raise SystemExit("Persistent alerts pending; drain before rollback")
state = Path("/var/lib/pbs-storage-watchdog/incident.json")
if state.exists():
    data = json.loads(state.read_text())
    if data.get("pending") != [] or data.get("phase") not in ("HEALTHY", "RECOVERED"):
        raise SystemExit("Watchdog incident requires review")
PY2
}

deployment_failure() {
    local rc=$? backup="$1"
    trap - EXIT INT TERM
    echo "ERROR: Deployment interrupted ($rc). Backup: $backup" >&2
    # Use a fresh subshell with errexit, not an if-tested function.
    set +e
    exec 9>&-
    (
        set -e
        if [ "$FILES_CHANGED" = 1 ]; then
            systemctl stop smartmontools.service
            stop_timers
            wait_workers
            exec 9>"$LOCK"
            flock -w 30 9
            test ! -e "$STATE/critical.lock"
            test ! -e "$STATE/recovery.in-progress"
            require_empty_sources
            restore_files "$backup"
            flock -u 9
        fi
        if [ "$OPERATION" = rollback ] && [ "$FILES_CHANGED" = 0 ]; then
            echo "Rollback refused before file changes; restoring current timers"
            for timer in "${TIMERS[@]}"; do
                if systemctl is-enabled --quiet "$timer"; then
                    systemctl start "$timer"
                fi
            done
        else
            restore_timers "$backup"
        fi
        systemctl start smartmontools.service
        rm -f "$JOURNAL"
        sync -f "$BACKUPS"
    )
    if [ "$?" -eq 0 ]; then
        echo "Previous protection restored" >&2
    else
        echo "ERROR: Automatic rollback incomplete; journal retained" >&2
        echo "Inspect protection immediately; do not clear critical locks" >&2
    fi
    exit 1
}

case "${1:-}" in
    --check)
        check_release
        ;;
    --install)
        install -d -m 700 "$BACKUPS"
        exec 8>"$DEPLOY_LOCK"
        flock -n 8
        test ! -e "$JOURNAL" || { echo "Interrupted deployment requires review"; exit 1; }
        install_release
        ;;
    --rollback)
        install -d -m 700 "$BACKUPS"
        exec 8>"$DEPLOY_LOCK"
        flock -n 8
        OPERATION=rollback
        rollback_release "${2:-}"
        ;;
    *)
        echo "Usage:"
        echo "  $0 --check"
        echo "  $0 --install"
        echo "  $0 --rollback [backup-directory]"
        exit 2
        ;;
esac
