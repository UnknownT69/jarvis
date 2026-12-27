#!/bin/bash
# Runs the real scripts against a made-up Messages database, a fake Claude
# and stand-ins for the macOS tools. Never touches your own messages.
SRC="$(cd "$(dirname "$0")/.." && pwd)"
T=$(mktemp -d); export HOME="$T/home" TMUX_TMPDIR="$T"; unset TMUX
B="$HOME/.local/bin"; APP="$T/app"; DB="$HOME/chat.db"
mkdir -p "$B" "$APP"; touch "$HOME/heard" "$HOME/texts"
cp -R "$SRC"/{lib,*.sh} "$APP/"; chmod +x "$APP"/*.sh
gcc -o "$T/claude" "$SRC/tests/fake-claude.c" || exit 1
trap 'kill $PID 2>/dev/null; tmux kill-server 2>/dev/null; rm -rf "$T"' EXIT

stub() { printf '#!/bin/bash\n%s\n' "$2" > "$B/$1"; chmod +x "$B/$1"; }
stub osascript 'cat >/dev/null; printf "%s <- %s\n" "$2" "$3" >> "$HOME/texts"'
stub afconvert 'cp "${@: -2:1}" "${@: -1}"'
stub whisper 'while [ "$1" != -f ]; do shift; done; cat "$2"'
stub caffeinate 'exit 0'
stub npx 'exit 0'
ln -s "$(command -v node)" "$B/node"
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
sql "CREATE TABLE message(ROWID INTEGER PRIMARY KEY, handle_id INT, is_from_me INT, is_audio_message INT DEFAULT 0,
  text TEXT, attributedBody BLOB, service TEXT DEFAULT 'iMessage', cache_has_attachments INT DEFAULT 0);
CREATE TABLE handle(ROWID INTEGER PRIMARY KEY, id TEXT);
CREATE TABLE chat(ROWID INTEGER PRIMARY KEY, chat_identifier TEXT);
CREATE TABLE chat_message_join(chat_id INT, message_id INT);
CREATE TABLE attachment(ROWID INTEGER PRIMARY KEY, filename TEXT);
CREATE TABLE message_attachment_join(message_id INT, attachment_id INT);
INSERT INTO handle VALUES(1,'+447700900000'),(2,'+447700900111');
INSERT INTO chat VALUES(1,'+447700900000'),(2,'+447700900111');"
msg() { # id, person, from_me, words, service
  sql "INSERT INTO message VALUES($1,$2,$3,0,'${4:-hello}',NULL,'${5:-iMessage}',0); INSERT INTO chat_message_join VALUES($2,$1);"; }
voice() { # message id, person, from_me, attachment id, words
  echo "$5" > "$HOME/$4.caf"
  sql "BEGIN; INSERT INTO attachment VALUES($4,'~/$4.caf'); INSERT INTO message_attachment_join VALUES($1,$4);
       INSERT INTO message(ROWID,handle_id,is_from_me,is_audio_message) VALUES($1,$2,$3,1); INSERT INTO chat_message_join VALUES($2,$1); COMMIT;"; }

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

# 8. Messaging someone else
FRIEND=+447700900111
propose() { # person, words
  printf '{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"propose_message","arguments":{"to":"%s","text":"%s"}}}\n' "$1" "$2" |
    OWNER_HANDLES="+447700900000 me@example.com" node "$APP/lib/propose-server.mjs"; }
ask_and_wait() { # words. Sets CODE
  propose "$FRIEND" "$1" >/dev/null
  until_true 10 "[ \"\$(texts '^$1\$')\" -ge 1 ]"; sleep 1
  CODE=$(sed -n 's/.*YES \([0-9]\{4\}\).*/\1/p' "$HOME/texts" | tail -1); }
sent() { grep -c "^$FRIEND <- $1\$" "$HOME/texts"; }
other() { if [ "$1" = 1111 ]; then echo 2222; else echo 1111; fi; }

ask_and_wait 'See you at 6'
check "asks me first, with the exact words" "$(texts "wants to send this to $FRIEND")" 1
check "and sends nothing while it waits" "$(sent 'See you at 6')" 0
n=$(heard 'Check for new')
msg 40 2 0 "yes $CODE"; sleep 3
check "a yes from someone else is ignored" "$(sent 'See you at 6')" 0
msg 41 1 0 "yes $CODE" SMS; sleep 3
check "a yes by SMS is ignored (senders can be faked)" "$(sent 'See you at 6')" 0
msg 42 1 0 "yes $CODE
Sent by Claude"; sleep 3
check "Claude can't say yes to itself" "$(sent 'See you at 6')" 0
msg 43 1 0 "yes $(other "$CODE")"; sleep 3
check "a wrong code sends nothing" "$(sent 'See you at 6')" 0
msg 44 1 0 "Yes $CODE"; until_true 8 '[ "$(sent "See you at 6")" -ge 1 ]'
check "my yes sends it, word for word" "$(sent 'See you at 6')" 1
check "codes never get passed to Claude" "$(( $(heard 'Check for new') - n ))" 0
msg 45 1 0 "yes $CODE"; sleep 3
check "the same yes can't send it twice" "$(sent 'See you at 6')" 1

ask_and_wait 'Never mind'
msg 46 1 0 "no $CODE"; sleep 3; msg 47 1 0 "yes $CODE"; sleep 3
check "no cancels it for good" "$(sent 'Never mind')" 0

ask_and_wait 'First version'; OLD=$CODE; ask_and_wait 'Second version'
[ "$OLD" = "$CODE" ] || msg 48 1 0 "yes $OLD"; sleep 3
check "an old code can't approve changed words" "$(sent 'First version')$(sent 'Second version')" 00
# Newer macOS: the words are in a blob and the text column is empty.
hex=$(printf 'streamtyped\201NSString\001\224\204\001+\010yes %s' "$CODE" | od -An -tx1 | tr -d ' \n')
sql "INSERT INTO message(ROWID,handle_id,is_from_me,attributedBody) VALUES(49,1,0,x'$hex');"
until_true 8 '[ "$(sent "Second version")" -ge 1 ]'
check "reads a yes from newer macOS too" "$(sent 'Second version')" 1

ask_and_wait 'Too late'
node -e 'const f=process.argv[1],fs=require("fs"),p=JSON.parse(fs.readFileSync(f));p.askedAt-=11*60000;fs.writeFileSync(f,JSON.stringify(p))' "$APP/state/outbox/pending.json"
msg 50 1 0 "yes $CODE"; sleep 3
check "a yes after 10 minutes sends nothing" "$(sent 'Too late')/$(texts 'that one ran out')" 0/1
ask_and_wait 'Guessing'
for i in 1 2 3 4 5; do msg 5$i 1 0 "yes $(other "$CODE")"; sleep 2; done; msg 57 1 0 "yes $CODE"; sleep 3
check "five wrong codes cancel it" "$(sent 'Guessing')/$(texts 'too many wrong codes')" 0/1

refused() { propose "$1" "$2" | grep -c '"isError":true'; }
check "refuses a bad number" "$(refused '07700 900111; rm -rf x' hi)" 1
check "refuses hidden characters" "$(refused $FRIEND 'hi \u202egnp')" 1
check "refuses an empty message" "$(refused $FRIEND ' ')" 1

# 9. What Claude is allowed to do
check "never starts with permissions skipped" "$(grep -c 'dangerously\|bypass' "$HOME/args")" 0
check "starts in the mode that refuses anything unlisted" "$(grep -A1 -- '--permission-mode' "$HOME/args" | tail -1)" dontAsk
check "only three built-in tools" "$(grep -A1 -- '^--tools' "$HOME/args" | tail -1)" "WebSearch,WebFetch,Read"
guard() { echo "{\"tool_name\":\"$1\"}" | JARVIS_TOOLS="WebSearch,Read" node "$APP/lib/guard.mjs" 2>/dev/null; echo $?; }
check "the guard blocks anything else" "$(guard Bash)$(guard mcp__gmail__send)$(guard '')$(guard Read)" 2220
mkdir -p "$HOME/.claude/channels/imessage"
echo "{\"allowFrom\":[\"$FRIEND\"]}" > "$HOME/.claude/channels/imessage/access.json"
: > "$HOME/texts"; pkill -f "$B/claude"
until_true 25 '[ "$(texts "access list")" -ge 1 ]'
check "won't start if someone else is on the access list" "$(texts 'access list')/$(pgrep -fc "$B/claude --model")" 1/0

check "voice note words aren't written to the event log" "$(grep -c 'touch pwned' "$APP/logs/events.log")" 0
check "no script errors" "$(wc -c < "$T/err" | tr -d ' ')" 0
[ $fails = 0 ] && echo "All passed" || { echo "$fails failed"; cat "$APP/logs/events.log" "$T/err" "$HOME/texts" "$HOME/heard"; }
exit $fails
