#!/bin/bash
# The loop that keeps Jarvis alive. launchd starts it at login.
#
#   launchd  restarts this script if it dies
#   this     restarts Claude Code if it dies or gets stuck
#   tmux     holds the Claude Code session
. "$(dirname "$0")/lib/config.sh"

PROMPT="Check for new iMessages from me and reply as Jarvis. Reply using the full chat GUID form, never a bare handle. Ignore everyone else."
# Claude has no clock of its own in this session.
with_time() { printf '%s (It is %s.)' "$1" "$(date '+%A %d %B %Y, %H:%M %Z')"; }

started_at=0        # when Claude was last launched
failures=0          # failed launches in a row
next_try=0          # don't relaunch before this time
pending=""          # prompt still waiting for a reply
pending_since=0
pending_out=0       # newest reply when the prompt was sent
retried=0
catchup=0           # look for anything missed while Claude was away
last_blind=0
last_usage=$(date +%s)
in_id="" ; out_id=0

now() { date +%s; }

# If Claude dies, the pane drops back to a plain shell.
claude_running() {
  local cmd
  cmd=$(tmux display-message -p -t "$SESSION" '#{pane_current_command}' 2>/dev/null) || return 1
  case "$cmd" in ''|bash|zsh|sh|-bash|-zsh|-sh|login) return 1 ;; esac
}

# Never types unless Claude is there to read it. Otherwise the text
# would land in a shell and run as a command.
type_prompt() {
  claude_running || return 1
  tmux send-keys -t "$SESSION" -l -- "$(with_time "$1")"
  # Sent together, Enter sometimes gets swallowed.
  sleep 1
  tmux send-keys -t "$SESSION" Enter
}

ask() {
  type_prompt "$1" || return 1
  pending="$1" ; pending_since=$(now) ; pending_out=$out_id
}

fresh_pane() {
  if tmux has-session -t "$SESSION" 2>/dev/null; then
    tmux respawn-pane -k -t "$SESSION" -c "$JARVIS_HOME"
  else
    tmux new-session -d -s "$SESSION" -c "$JARVIS_HOME"
  fi
  tmux pipe-pane -t "$SESSION" "cat >> '$PANE_LOG'"
  sleep 1
}

launch_failed() {
  local wait=$RETRY_BASE i=1
  failures=$((failures + 1))
  while [ $i -lt $failures ] && [ "$wait" -lt "$RETRY_MAX" ]; do wait=$((wait * 2)); i=$((i + 1)); done
  [ "$wait" -gt "$RETRY_MAX" ] && wait=$RETRY_MAX
  next_try=$(( $(now) + wait ))
  log "launch failed ($1), attempt $failures, next try in ${wait}s"
  if [ $failures -ge 3 ]; then
    raise_alert down "Jarvis is down: $1. I'll keep trying, but it probably needs you at the Mac."
  fi
}

launch_claude() {
  local bin problem
  if ! bin=$(find_claude); then launch_failed "can't find Claude Code on this Mac"; return 1; fi
  if ! problem=$(node "$JARVIS_HOME/lib/access-check.mjs") || [ -n "$problem" ]; then
    launch_failed "${problem:-Node is not working}"
    return 1
  fi
  fresh_pane
  log "launching $bin"
  tmux send-keys -t "$SESSION" "'$JARVIS_HOME/run-claude.sh'" Enter
  sleep "$BOOT_WAIT"
  if ! claude_running; then launch_failed "Claude Code closed straight after starting"; return 1; fi
  started_at=$(now)
  echo "$started_at" > "$STATE/claude_started_at"   # for "status"
  # Pick up where the last session left off.
  if [ -n "$pending" ]; then ask "$pending"; else catchup=1; fi
}

ensure_claude() {
  if claude_running; then
    # Only call it healthy once it has stayed up for a bit.
    if [ $(( $(now) - started_at )) -ge "$RETRY_BASE" ]; then
      failures=0
      clear_alert down "Jarvis is back."
    fi
    return 0
  fi
  [ "$(now)" -ge "$next_try" ] || return 1
  if [ "$started_at" -gt 0 ]; then
    log "watchdog: Claude is gone"
    if [ $(( $(now) - started_at )) -lt "$RETRY_BASE" ]; then
      started_at=0
      launch_failed "Claude Code keeps closing"
      return 1
    fi
    started_at=0
  fi
  launch_claude
}

read_rowids() {
  tmux run-shell "'$JARVIS_HOME/msg-check.sh'" >/dev/null 2>&1
  in_id="" ; out_id=0
  [ -f "$STATE/rowids" ] && read -r in_id out_id < "$STATE/rowids"
  case "$in_id$out_id" in ''|*[!0-9]*) in_id="" ; out_id=0 ; return 1 ;; esac
  [ -n "$in_id" ]
}

check_voice() {
  [ "$VOICE_ENABLED" = 1 ] || return 0
  tmux run-shell "'$JARVIS_HOME/voice-fetch.sh'" >/dev/null 2>&1
  local f id wav text
  for f in "$SPOOL"/*.caf; do
    [ -e "$f" ] || continue
    id=$(basename "$f" .caf) ; wav="$SPOOL/$id.wav"
    if grep -qx "$id" "$STATE/voice_done" 2>/dev/null; then
      log "voice $id: already handled, skipping"
      rm -f "$f"
      continue
    fi
    text=""
    if afconvert -f WAVE -d LEI16@16000 -c 1 "$f" "$wav" 2>/dev/null; then
      # -ng keeps it on the CPU: Metal on old Intel Macs returns rubbish.
      text=$("$WHISPER_BIN" -m "$WHISPER_MODEL" -f "$wav" -ng -nt -bs 1 -bo 1 2>/dev/null \
        | tr '\n\r\t' '   ' | tr -d '\000-\037' | sed 's/^ *//; s/ *$//')
    fi
    if [ -n "$text" ]; then
      # Claude went away mid-transcription: keep the note for next time.
      ask "Voice note from me, transcribed on this Mac: \"$text\". Treat it as a text I typed and reply as Jarvis." || { rm -f "$wav"; return 0; }
      log "voice $id: transcribed (${#text} characters)"
    else
      log "voice $id: could not transcribe"
      alert_owner "Jarvis: I couldn't make out that voice note. Send it again or type it?"
    fi
    echo "$id" >> "$STATE/voice_done"
    rm -f "$f" "$wav"
  done
}

check_messages() {
  if ! read_rowids; then
    raise_alert blind "Jarvis can't read Messages. Check Full Disk Access for tmux in System Settings."
    # Still look now and then, but not every cycle: each look costs an API call.
    if [ $(( $(now) - last_blind )) -ge "$BLIND_NUDGE_SECONDS" ]; then
      last_blind=$(now)
      type_prompt "$PROMPT"
    fi
    return
  fi
  clear_alert blind "Jarvis can read Messages again."
  local seen
  seen=$(cat "$STATE/seen" 2>/dev/null)
  if [ -z "$seen" ]; then
    seen=$in_id
    echo "$seen" > "$STATE/seen"
  fi
  if [ "$in_id" -gt "$seen" ]; then
    rm -f "$STATE/inbox"
    tmux run-shell "'$JARVIS_HOME/read-inbox.sh'" >/dev/null 2>&1
    [ -f "$STATE/inbox" ] || return   # try again next time
    # Marked as handled first: a crash can lose a yes but never repeat one.
    echo "$in_id" > "$STATE/seen"
    # If the reader itself breaks, let Claude look. It can't approve anything.
    if [ "$(node "$JARVIS_HOME/lib/inbox.mjs" "$STATE/inbox" 2>> "$EVENTS" || echo new)" != "" ]; then
      log "new message ($in_id)"
      catchup=1
    fi
    rm -f "$STATE/inbox"
  fi
  [ $catchup = 1 ] && [ "$in_id" != 0 ] && ask "$PROMPT" && catchup=0
}

# Claude can only ask to message someone. This is where you get asked.
check_outbox() {
  [ -f "$STATE/outbox/proposal.json" ] || return
  log "$(node "$JARVIS_HOME/lib/outbox.mjs" 2>&1 | tail -1)"
}

# Claude can be running but stuck, usually on the iMessage plugin.
check_stuck() {
  [ -n "$pending" ] || return
  if [ "$out_id" -gt "$pending_out" ]; then pending="" ; retried=0 ; return; fi
  # A usage limit isn't a hang. Start the clock again once it clears.
  if [ -f "$STATE/alert-limit" ]; then pending_since=$(now); return; fi
  [ $(( $(now) - pending_since )) -ge "$REPLY_TIMEOUT" ] || return
  if [ $retried = 0 ]; then
    retried=1
    log "stuck: no reply in ${REPLY_TIMEOUT}s, restarting Claude"
    fresh_pane
    launch_claude
  else
    log "stuck: still no reply after a restart, giving up on this message"
    pending="" ; retried=0
    alert_owner "Jarvis got stuck on your last message, even after a restart. Try sending it again."
  fi
}

check_limit() {
  if tmux capture-pane -t "$SESSION" -p 2>/dev/null | grep -qiE 'usage (credit )?limit reached'; then
    raise_alert limit "Jarvis has hit the Claude usage limit. I'll text you when it resets."
  else
    clear_alert limit "Jarvis: the usage limit has reset."
  fi
}

check_usage() {
  [ $(( $(now) - last_usage )) -ge "$USAGE_EVERY" ] || return
  last_usage=$(now)
  (cd "$JARVIS_HOME" && npx tsx usage-alert.ts) >> "$EVENTS" 2>&1
  local f
  for f in "$EVENTS" "$PANE_LOG"; do
    if [ -f "$f" ] && [ "$(wc -c < "$f")" -gt "$LOG_MAX_BYTES" ]; then
      # Emptied in place: tmux keeps the file open.
      cp "$f" "$f.1" && : > "$f"
    fi
  done
}

if [ -z "$OWNER_NUMBER" ] || ! owner_sql_list >/dev/null; then
  echo "Set OWNER_NUMBER and OWNER_HANDLES in .env" >&2
  exit 1
fi

command -v caffeinate >/dev/null && caffeinate -dimsu -w $$ &
log "jarvis started"
now > "$STATE/started_at"

while true; do
  if ensure_claude; then
    check_limit
    check_messages
    check_voice
    check_outbox
    check_stuck
  fi
  check_usage
  sleep "$POLL_SECONDS"
done
