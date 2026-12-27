#!/bin/bash
# Copies the owner's new voice notes into state/voice.
# Runs through `tmux run-shell` because tmux holds Full Disk Access.
. "$(dirname "$0")/lib/config.sh"

handles=$(owner_sql_list) || exit 1
last_file="$STATE/voice_rowid"

# First run: start from now, don't replay old notes.
if ! grep -Eq '^[0-9]+$' "$last_file" 2>/dev/null; then
  sqlite3 -readonly "$CHAT_DB" "SELECT COALESCE(MAX(ROWID),0) FROM attachment;" > "$last_file" 2>/dev/null
fi
last=$(cat "$last_file")
[ -n "$last" ] || exit 1

# A note counts if the owner sent it to Jarvis, or recorded it in their own
# self-chat. Notes the owner sends to other people are never touched.
sqlite3 -readonly -separator '|' "$CHAT_DB" "
  SELECT DISTINCT a.ROWID, a.filename
  FROM attachment a
  JOIN message_attachment_join maj ON maj.attachment_id = a.ROWID
  JOIN message m ON m.ROWID = maj.message_id
  LEFT JOIN handle h ON h.ROWID = m.handle_id
  LEFT JOIN chat_message_join cmj ON cmj.message_id = m.ROWID
  LEFT JOIN chat c ON c.ROWID = cmj.chat_id
  WHERE a.ROWID > $last
    AND m.is_audio_message = 1
    AND ((m.is_from_me = 0 AND h.id IN ($handles))
      OR (m.is_from_me = 1 AND c.chat_identifier IN ($handles)))
  ORDER BY a.ROWID;
" 2>/dev/null | while IFS='|' read -r rowid path; do
  # shellcheck disable=SC2088  # chat.db stores a literal ~
  case "$path" in "~/"*) path="$HOME/${path#\~/}" ;; esac
  # Not on disk yet: stop here and try again next time.
  [ -f "$path" ] || break
  cp "$path" "$SPOOL/$rowid.part" && mv "$SPOOL/$rowid.part" "$SPOOL/$rowid.caf"
  echo "$rowid" > "$last_file"
done
