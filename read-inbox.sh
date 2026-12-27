#!/bin/bash
# Writes the owner's texts since the last one handled to state/inbox, for
# lib/inbox.mjs. Runs through `tmux run-shell` because tmux holds Full Disk Access.
. "$(dirname "$0")/lib/config.sh"

handles=$(owner_sql_list) || exit 1
since=$(cat "$STATE/seen" 2>/dev/null)
case "$since" in ''|*[!0-9]*) exit 1 ;; esac
audio=""
[ "$VOICE_ENABLED" = 1 ] && audio="AND m.is_audio_message = 0"

# iMessage only: the sender of an SMS can be faked.
sqlite3 -readonly -separator '|' "$CHAT_DB" "
  SELECT m.ROWID, hex(COALESCE(m.text, '')), hex(COALESCE(m.attributedBody, x'')), m.cache_has_attachments
  FROM message m JOIN handle h ON h.ROWID = m.handle_id
  WHERE m.ROWID > $since AND m.is_from_me = 0 $audio AND m.service = 'iMessage' AND h.id IN ($handles)
  ORDER BY m.ROWID LIMIT 200;
" > "$STATE/inbox.tmp" 2>/dev/null && mv "$STATE/inbox.tmp" "$STATE/inbox"
