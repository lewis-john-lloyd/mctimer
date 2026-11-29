#!/bin/bash
# Install:    sudo bash install-mctimer.sh <childuser> [warn_min=60] [grace_min=15] [LogOffForDay|LogOff|GameOnly]
# Quick test: sudo bash install-mctimer.sh <childuser> 1 3
# Fresh hour: sudo bash install-mctimer.sh --reset
# Remove:     sudo bash install-mctimer.sh --uninstall
#
# Lockdown modes:
#   LogOffForDay  (default) close Minecraft, log him out, and log him out again
#                 if he signs back in before midnight
#   LogOff        close Minecraft and log him out once; he can sign back in,
#                 but Minecraft is closed on launch for the rest of the day
#   GameOnly      close Minecraft only; it's closed on launch for the rest of the day
set -e

[ "$(id -u)" = 0 ] || { echo "Run with sudo." >&2; exit 1; }

ROOT=/Library/MCTimer
LABEL=com.mctimer.watch
PLIST=/Library/LaunchDaemons/$LABEL.plist
HERE=$(cd "$(dirname "$0")" && pwd)

case "$1" in
    --uninstall)
        launchctl bootout system "$PLIST" 2>/dev/null || true
        rm -f "$PLIST"
        rm -rf "$ROOT"
        echo "MCTimer removed."
        exit 0 ;;
    --reset)
        launchctl bootout system "$PLIST" 2>/dev/null || true
        sleep 2
        rm -f "$ROOT/state"
        launchctl bootstrap system "$PLIST"
        echo "Today's timer reset."
        exit 0 ;;
    ""|-h|--help)
        sed -n '2,5p' "$0"
        exit 1 ;;
esac

CHILD="$1"
WARN="${2:-60}"
GRACE="${3:-15}"
LOCKDOWN="${4:-LogOffForDay}"

id -u "$CHILD" >/dev/null 2>&1 || { echo "No user '$CHILD'. Use the short account name (see: ls /Users)." >&2; exit 1; }
case "$WARN$GRACE" in ''|*[!0-9]*) echo "Minutes must be whole numbers." >&2; exit 1 ;; esac
case "$LOCKDOWN" in LogOffForDay|LogOff|GameOnly) ;; *) echo "Lockdown must be LogOffForDay, LogOff or GameOnly." >&2; exit 1 ;; esac
[ -f "$HERE/mctimer.sh" ] || { echo "mctimer.sh must be in the same folder as this installer." >&2; exit 1; }

if dseditgroup -o checkmember -m "$CHILD" admin >/dev/null 2>&1; then
    echo "WARNING: $CHILD is an administrator and could remove this. Make the account Standard." >&2
fi

# Stop any previous copy.
launchctl bootout system "$PLIST" 2>/dev/null || true
sleep 1

# Files: owned by root, read-only to everyone else.
mkdir -p "$ROOT"
install -m 755 -o root -g wheel "$HERE/mctimer.sh" "$ROOT/mctimer.sh"
cat > "$ROOT/config" <<EOF
CHILD_USER="$CHILD"
WARN_MINUTES=$WARN
GRACE_MINUTES=$GRACE
LOCKDOWN=$LOCKDOWN
EOF
chown -R root:wheel "$ROOT"
chmod 755 "$ROOT"
chmod 644 "$ROOT/config"

cat > "$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>$LABEL</string>
    <key>ProgramArguments</key>
    <array>
        <string>/bin/bash</string>
        <string>$ROOT/mctimer.sh</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <true/>
    <key>StandardErrorPath</key>
    <string>$ROOT/stderr.log</string>
</dict>
</plist>
EOF
chown root:wheel "$PLIST"
chmod 644 "$PLIST"

launchctl bootstrap system "$PLIST"
echo "Installed. Watching Java Edition for '$CHILD': warning after $WARN min of play, lockdown $GRACE min later ($LOCKDOWN)."
echo "Log: $ROOT/mctimer.log"
