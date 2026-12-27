#!/bin/bash
# Writes "<newest text from the owner> <newest reply to the owner>" to
# state/rowids. A local database read: no network, no Claude, no cost.
# Runs through `tmux run-shell` because tmux holds Full Disk Access.
. "$(dirname "$0")/lib/config.sh"

handles=$(owner_sql_list) || exit 1
# Voice notes have their own path. Counting them here too would get each one answered twice.
audio=""
[ "$VOICE_ENABLED" = 1 ] && audio="AND m.is_audio_message = 0"

if sqlite3 -readonly -separator ' ' "$CHAT_DB" "
  SELECT
    (SELECT COALESCE(MAX(m.ROWID), 0) FROM message m
       JOIN handle h ON h.ROWID = m.handle_id
      WHERE m.is_from_me = 0 $audio AND m.service = 'iMessage' AND h.id IN ($handles)),
    (SELECT COALESCE(MAX(m.ROWID), 0) FROM message m
       JOIN chat_message_join cmj ON cmj.message_id = m.ROWID
       JOIN chat c ON c.ROWID = cmj.chat_id
      WHERE m.is_from_me = 1 AND c.chat_identifier IN ($handles));
" > "$STATE/rowids.tmp" 2>/dev/null; then
  mv "$STATE/rowids.tmp" "$STATE/rowids"
else
  rm -f "$STATE/rowids.tmp" "$STATE/rowids"
fi
