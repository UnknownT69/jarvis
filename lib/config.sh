#!/bin/bash
# Shared settings and helpers. Sourced by every other script.
# Works on the bash 3.2 that ships with macOS.
# shellcheck disable=SC2034  # variables here are used by the scripts that source this

JARVIS_HOME="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export PATH="$HOME/.local/bin:$HOME/.bun/bin:/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin"

if [ ! -f "$JARVIS_HOME/.env" ]; then
  echo "No .env found. Copy .env.example to .env and fill it in." >&2
  exit 1
fi
# shellcheck disable=SC1091
. "$JARVIS_HOME/.env"

SESSION="${JARVIS_SESSION:-imsg}"
CHAT_DB="${CHAT_DB:-$HOME/Library/Messages/chat.db}"
STATE="$JARVIS_HOME/state"
LOGS="$JARVIS_HOME/logs"
SPOOL="$STATE/voice"
APPROVAL_MINUTES="${APPROVAL_MINUTES:-10}"  # how long a yes stays open
MAC_CONTACTS="${MAC_CONTACTS:-0}"           # 1 looks names up in the Contacts app
COUNTRY_CODE="${COUNTRY_CODE:-}"
export OWNER_NUMBER OWNER_HANDLES APPROVAL_MINUTES MAC_CONTACTS COUNTRY_CODE
EVENTS="$LOGS/events.log"
PANE_LOG="$LOGS/pane.log"
mkdir -p "$STATE" "$LOGS" "$SPOOL"
chmod 700 "$STATE" "$LOGS"

JARVIS_MODEL="${JARVIS_MODEL:-sonnet}"
VOICE_ENABLED="${VOICE_ENABLED:-1}"
POLL_SECONDS="${POLL_SECONDS:-5}"
BOOT_WAIT="${BOOT_WAIT:-25}"            # how long Claude Code takes to start
RETRY_BASE="${RETRY_BASE:-30}"          # first wait after a failed start; doubles each time
RETRY_MAX="${RETRY_MAX:-900}"
REPLY_TIMEOUT="${REPLY_TIMEOUT:-600}"   # no reply after this long means stuck
BLIND_NUDGE_SECONDS="${BLIND_NUDGE_SECONDS:-600}"
USAGE_EVERY="${USAGE_EVERY:-600}"
LOG_MAX_BYTES="${LOG_MAX_BYTES:-5000000}"

log() { echo "$(date '+%F %T') $*" >> "$EVENTS"; }

# Turns OWNER_HANDLES into a quoted SQL list, refusing anything that isn't
# a plain phone number or email.
owner_sql_list() {
  local h out=""
  for h in $OWNER_HANDLES; do
    if ! printf '%s' "$h" | grep -Eq '^(\+[0-9]{7,15}|[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+)$'; then
      log "config: ignoring bad handle in OWNER_HANDLES"
      continue
    fi
    out="$out${out:+,}'$h'"
  done
  [ -n "$out" ] || return 1
  printf '%s' "$out"
}

# Looked up on every launch: Claude Code can move when it updates.
find_claude() {
  local c
  for c in "$CLAUDE_BIN" "$HOME/.local/bin/claude" "$HOME/.claude/local/claude" \
           /usr/local/bin/claude /opt/homebrew/bin/claude; do
    if [ -n "$c" ] && [ -x "$c" ]; then printf '%s' "$c"; return 0; fi
  done
  return 1
}

# Sends an iMessage to the owner without Claude, so it still works when
# Claude is the thing that's down. Text goes in as an argument, never as code.
# The signature stops Jarvis reading its own texts back as yours.
alert_owner() {
  osascript - "$OWNER_NUMBER" "$1
Sent by Jarvis" >> "$EVENTS" 2>&1 <<'APPLESCRIPT'
on run argv
  tell application "Messages"
    set svc to 1st account whose service type = iMessage
    send (item 2 of argv) to participant (item 1 of argv) of svc
  end tell
end run
APPLESCRIPT
}

# One text when something breaks, one when it's fixed.
raise_alert() {
  [ -f "$STATE/alert-$1" ] && return 0
  touch "$STATE/alert-$1"
  log "alert: $1"
  alert_owner "$2"
}
clear_alert() {
  [ -f "$STATE/alert-$1" ] || return 0
  rm -f "$STATE/alert-$1"
  log "alert cleared: $1"
  [ -z "$2" ] || alert_owner "$2"
}
