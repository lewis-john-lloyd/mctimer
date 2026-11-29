#!/bin/bash
# MCTimer for macOS: daily play limit for Minecraft: Java Edition on one account.
# Runs as root under launchd (com.mctimer.watch). The clock only runs while the
# child's Java Minecraft process is running. Install with install-mctimer.sh.

# Tests point MCTIMER_ROOT at a scratch folder; launchd starts this with no such variable.
ROOT="${MCTIMER_ROOT:-/Library/MCTimer}"
CONF="$ROOT/config"
STATE="$ROOT/state"
LOG="$ROOT/mctimer.log"

CHILD_USER=""
WARN_MINUTES=60
GRACE_MINUTES=15
FINAL_WARN_MINUTES=2
LOCKDOWN=LogOffForDay        # LogOffForDay | LogOff | GameOnly
POLL=15
# shellcheck source=/dev/null  # the config is written by the installer, root-owned
[ -f "$CONF" ] && . "$CONF"
# Seconds are what the loop counts; tests set them directly.
WARN_SECONDS=${WARN_SECONDS:-$(( WARN_MINUTES * 60 ))}
GRACE_SECONDS=${GRACE_SECONDS:-$(( GRACE_MINUTES * 60 ))}
FINAL_WARN_SECONDS=${FINAL_WARN_SECONDS:-$(( FINAL_WARN_MINUTES * 60 ))}

[ -n "$CHILD_USER" ] || { echo "CHILD_USER not set in $CONF" >&2; sleep 60; exit 1; }
CHILD_UID=$(id -u "$CHILD_USER" 2>/dev/null) || { echo "No such user: $CHILD_USER" >&2; sleep 60; exit 1; }

log() { printf '%s  %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >> "$LOG"; }
today() { date +%F; }

# ---------- state: DATE PLAY_SECONDS WARNED_AT_EPOCH FINAL_WARNED LOCKED_OUT ----------
new_state() { S_DATE=$(today); S_PLAY=0; S_WARNED=0; S_FINAL=0; S_LOCKED=0; }

read_state() {
    if [ -f "$STATE" ] && read -r S_DATE S_PLAY S_WARNED S_FINAL S_LOCKED < "$STATE" \
        && [ "$S_DATE" = "$(today)" ]; then
        case "$S_PLAY$S_WARNED$S_FINAL$S_LOCKED" in
            ''|*[!0-9]*) new_state ;;
        esac
    else
        new_state
    fi
}

save_state() {
    echo "$S_DATE $S_PLAY $S_WARNED $S_FINAL $S_LOCKED" > "$STATE.tmp" && mv -f "$STATE.tmp" "$STATE"
}

# ---------- detection ----------
# Java Edition runs as a java process whose command line carries Minecraft game
# arguments. Works with the official launcher, Prism, CurseForge and modded installs.
# The brackets keep awk's own command line from matching its pattern.
minecraft_pids() {
    ps -axww -o pid= -o uid= -o command= |
        awk -v uid="$CHILD_UID" '$2 == uid && /net[.]minecraft|--game[D]ir|--asset[I]ndex/ { print $1 }'
}

stop_minecraft() {
    [ -n "$1" ] || return 0
    # $1 is a list of pids, one per word
    # shellcheck disable=SC2086
    kill -TERM $1 2>/dev/null
    sleep 3
    # shellcheck disable=SC2086
    kill -KILL $1 2>/dev/null
    return 0
}

child_logged_in() { launchctl print "gui/$CHILD_UID" >/dev/null 2>&1; }

# ---------- notices: spoken (works over fullscreen) plus a dialog ----------
notify() {
    local msg="$1"
    log "NOTICE: $msg"
    child_logged_in || return 0
    launchctl asuser "$CHILD_UID" sudo -u "$CHILD_USER" /usr/bin/say "$msg" >/dev/null 2>&1 &
    launchctl asuser "$CHILD_UID" sudo -u "$CHILD_USER" /usr/bin/osascript \
        -e 'on run argv' \
        -e 'display dialog (item 1 of argv) with title "Minecraft timer" buttons {"OK"} default button 1 with icon caution giving up after 300' \
        -e 'end run' "$msg" >/dev/null 2>&1 &
    return 0
}

logout_child() {
    child_logged_in || return 0
    notify "$1"
    sleep 10
    log "Logging out $CHILD_USER"
    launchctl bootout "gui/$CHILD_UID" >/dev/null 2>&1
    sleep 5
    if child_logged_in; then
        pkill -KILL -u "$CHILD_UID" loginwindow 2>/dev/null
        log "bootout didn't finish; killed loginwindow"
    fi
    return 0
}

# ---------- main loop ----------
log "Watcher started: user=$CHILD_USER warn=${WARN_SECONDS}s grace=${GRACE_SECONDS}s lockdown=$LOCKDOWN"
read_state
last=$(date +%s)

while true; do
    sleep "$POLL"
    now=$(date +%s)
    # Cap each step so sleep gaps (lid closed) don't count as play time.
    step=$(( now - last )); last=$now
    [ "$step" -gt $(( 2 * POLL )) ] && step=$(( 2 * POLL ))
    [ "$step" -lt 0 ] && step=0

    if [ "$S_DATE" != "$(today)" ]; then
        new_state
        log "New day: counters reset"
    fi

    pids=$(minecraft_pids)

    # Already locked out today: close Minecraft on sight, and optionally keep
    # the account logged out until midnight.
    if [ "$S_LOCKED" = 1 ]; then
        if [ -n "$pids" ]; then
            stop_minecraft "$pids"
            notify "Minecraft is done for today."
        fi
        if [ "$LOCKDOWN" = LogOffForDay ]; then
            logout_child "Computer time is over for today. Logging out."
        fi
        continue
    fi

    # The clock only runs while Java Edition is running.
    [ -n "$pids" ] && S_PLAY=$(( S_PLAY + step ))

    if [ "$S_WARNED" = 0 ] && [ "$S_PLAY" -ge "$WARN_SECONDS" ]; then
        S_WARNED=$now
        notify "Minecraft time is up. Save your world and quit now. Lockdown in $GRACE_MINUTES minutes."
    fi

    # After the warning, the grace period is wall-clock time.
    if [ "$S_WARNED" != 0 ]; then
        remaining=$(( S_WARNED + GRACE_SECONDS - now ))

        if [ "$S_FINAL" = 0 ] && [ "$GRACE_SECONDS" -gt "$FINAL_WARN_SECONDS" ] \
            && [ "$remaining" -le "$FINAL_WARN_SECONDS" ] && [ -n "$pids" ]; then
            S_FINAL=1
            notify "$FINAL_WARN_MINUTES minutes left. Save and quit Minecraft now."
        fi

        if [ "$remaining" -le 0 ]; then
            S_LOCKED=1
            save_state
            log "Lockdown"
            stop_minecraft "$pids"
            if [ "$LOCKDOWN" != GameOnly ]; then
                logout_child "Time is up. Logging out now."
            elif [ -n "$pids" ]; then
                notify "Minecraft is done for today."
            fi
        fi
    fi

    save_state
done
