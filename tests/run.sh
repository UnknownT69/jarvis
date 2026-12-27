#!/bin/bash
# Runs the real scripts against a made-up Messages database, a fake Claude
# and stand-ins for the macOS tools. Never touches your own messages.
SRC="$(cd "$(dirname "$0")/.." && pwd)"
T=$(mktemp -d); export HOME="$T/home" TMUX_TMPDIR="$T"; unset TMUX
B="$HOME/.local/bin"; APP="$T/app"; DB="$HOME/chat.db"
mkdir -p "$B" "$APP"; touch "$HOME/heard" "$HOME/texts"
cp -R "$SRC"/{lib,jarvis.sh,msg-check.sh,voice-fetch.sh} "$APP/"; chmod +x "$APP"/*.sh
gcc -o "$T/claude" "$SRC/tests/fake-claude.c" || exit 1
trap 'kill $PID 2>/dev/null; tmux kill-server 2>/dev/null; rm -rf "$T"' EXIT

stub() { printf '#!/bin/bash\n%s\n' "$2" > "$B/$1"; chmod +x "$B/$1"; }
stub osascript 'cat >/dev/null; echo "$3" >> "$HOME/texts"'
stub afconvert 'cp "${@: -2:1}" "${@: -1}"'
stub whisper 'while [ "$1" != -f ]; do shift; done; cat "$2"'
stub caffeinate 'exit 0'
stub npx 'exit 0'
cat > "$APP/.env" <<X
OWNER_NUMBER="+447700900000"
OWNER_HANDLES="+447700900000 me@example.com"
CHAT_DB="$DB"
WHISPER_BIN="$B/whisper"
WHISPER_MODEL="none"
POLL_SECONDS=1
BOOT_WAIT=1
RETRY_BASE=1
RETRY_MAX=2
REPLY_TIMEOUT=8
X
sql() { sqlite3 "$DB" "$1"; }
sql "CREATE TABLE message(ROWID INTEGER PRIMARY KEY, handle_id INT, is_from_me INT, is_audio_message INT DEFAULT 0);
CREATE TABLE handle(ROWID INTEGER PRIMARY KEY, id TEXT);
CREATE TABLE chat(ROWID INTEGER PRIMARY KEY, chat_identifier TEXT);
CREATE TABLE chat_message_join(chat_id INT, message_id INT);
CREATE TABLE attachment(ROWID INTEGER PRIMARY KEY, filename TEXT);
CREATE TABLE message_attachment_join(message_id INT, attachment_id INT);
INSERT INTO handle VALUES(1,'+447700900000'),(2,'+447700900111');
INSERT INTO chat VALUES(1,'+447700900000'),(2,'+447700900111');"
msg() { # id, person, from_me, audio
  sql "INSERT INTO message VALUES($1,$2,$3,${4:-0}); INSERT INTO chat_message_join VALUES($2,$1);"; }
voice() { # message id, person, from_me, attachment id, words
  echo "$5" > "$HOME/$4.caf"
  sql "BEGIN; INSERT INTO attachment VALUES($4,'~/$4.caf'); INSERT INTO message_attachment_join VALUES($1,$4);
       INSERT INTO message VALUES($1,$2,$3,1); INSERT INTO chat_message_join VALUES($2,$1); COMMIT;"; }

fails=0
check() { if [ "$2" = "$3" ]; then echo "ok    $1"; else echo "FAIL  $1 (wanted $3, got $2)"; fails=$((fails+1)); fi; }
heard() { grep -c -- "$1" "$HOME/heard"; }
texts() { grep -c -- "$1" "$HOME/texts"; }
until_true() { local i=0; while [ $i -lt "$1" ]; do eval "$2" && return; sleep 1; i=$((i+1)); done; }

# 1. Claude Code is missing
"$APP/jarvis.sh" 2>"$T/err" & PID=$!
until_true 20 '[ "$(texts "Jarvis is down")" -ge 1 ]'; sleep 4
check "missing Claude: texts me once, not over and over" "$(texts 'Jarvis is down')" 1

# 2. It comes back somewhere else on the disk
cp "$T/claude" "$B/claude"
until_true 15 '[ "$(texts "Jarvis is back")" -ge 1 ]'
check "finds Claude in a new place and says it's back" "$(texts 'Jarvis is back')" 1

# 3. Messages
msg 10 1 0; until_true 10 '[ "$(heard "Check for new")" -ge 1 ]'; msg 11 1 1; sleep 3
check "my text gets passed on once" "$(heard 'Check for new')" 1
msg 12 2 0; sleep 4
check "someone else's text is ignored" "$(heard 'Check for new')" 1

# 4. Voice notes
voice 20 1 0 100 'what is; touch pwned the time'
until_true 10 '[ "$(heard "what is; touch pwned")" -ge 1 ]'; msg 21 1 1; sleep 4
check "my voice note is passed on once" "$(heard 'what is; touch pwned')" 1
check "and isn't answered a second time as a text" "$(heard 'Check for new')" 1
voice 22 2 1 101 'private note to a friend'; sleep 4
check "a voice note I send a friend is left alone" "$(heard 'private note')" 0
echo 99 > "$APP/state/voice_rowid"; sleep 4
check "a replayed voice note is skipped" "$(heard 'what is; touch pwned')" 1

# 5. Claude dies
pkill -f "$B/claude"; sleep 1
until_true 15 'pgrep -f "$B/claude" >/dev/null'
pgrep -f "$B/claude" >/dev/null; check "relaunches Claude after a crash" $? 0
sleep 4
check "nothing was run as a shell command" "$(ls "$APP" | grep -c pwned)" 0
check "one catch-up look after a crash" "$(heard 'Check for new')" 2
msg 23 1 1; sleep 2

# 6. Claude is running but never answers
msg 30 1 0
until_true 40 '[ "$(texts "got stuck")" -ge 1 ]'
check "stuck: restarts once, then tells me" "$(texts 'got stuck')/$(grep -c 'restarting Claude' "$APP/logs/events.log")" 1/1

# 7. Messages can't be read
n=$(heard 'Check for new'); mv "$DB" "$DB.off"; sleep 8
check "can't read Messages: tells me" "$(texts "can't read Messages")" 1
check "and doesn't spend a call every cycle" "$(( $(heard 'Check for new') - n ))" 1
mv "$DB.off" "$DB"; until_true 10 '[ "$(texts "can read Messages again")" -ge 1 ]'
check "says when it can read them again" "$(texts 'can read Messages again')" 1

check "voice note words aren't written to the event log" "$(grep -c 'touch pwned' "$APP/logs/events.log")" 0
check "no script errors" "$(wc -c < "$T/err" | tr -d ' ')" 0
[ $fails = 0 ] && echo "All passed" || { echo "$fails failed"; cat "$APP/logs/events.log" "$T/err" "$HOME/texts" "$HOME/heard"; }
exit $fails
