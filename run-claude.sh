#!/bin/bash
# Starts Claude Code with only the tools Jarvis needs. There's no command line,
# no file editing and no --dangerously-skip-permissions. Three separate locks:
#   --tools            the other built-in tools don't exist in this session
#   dontAsk            anything not listed is refused without asking
#   lib/guard.mjs      checks the list again before every call
. "$(dirname "$0")/lib/config.sh"

REPLY=mcp__plugin_imessage_imessage__reply
HISTORY=mcp__plugin_imessage_imessage__chat_messages
PROPOSE=mcp__jarvis__propose_message
export JARVIS_TOOLS="WebSearch,WebFetch,Read,$REPLY,$HISTORY,$PROPOSE"
export OWNER_HANDLES
export ENABLE_TOOL_SEARCH=false           # load the tools at the start
export IMESSAGE_APPEND_SIGNATURE=true     # lib/inbox.mjs relies on the signature

node -e '
  const { writeFileSync } = require("fs");
  const [home, state] = process.argv.slice(1);
  const node = process.execPath;
  writeFileSync(state + "/mcp.json", JSON.stringify({ mcpServers: { jarvis: {
    command: node, args: [home + "/lib/propose-server.mjs"], env: { OWNER_HANDLES: process.env.OWNER_HANDLES,
      MAC_CONTACTS: process.env.MAC_CONTACTS, COUNTRY_CODE: process.env.COUNTRY_CODE, PATH: process.env.PATH } } } }));
  writeFileSync(state + "/settings.json", JSON.stringify({
    permissions: { deny: ["Read(./.env)", "Read(./contacts.txt)", "Read(./state/**)", "Read(./logs/**)", "Read(~/.ssh/**)", "Read(~/.claude/**)"] },
    hooks: { PreToolUse: [{ matcher: "*", hooks: [{ type: "command",
      command: JSON.stringify(node) + " " + JSON.stringify(home + "/lib/guard.mjs") }] }] } }));
' "$JARVIS_HOME" "$STATE" || exit 1

bin=$(find_claude) || exit 1
exec "$bin" --model "$JARVIS_MODEL" \
  --permission-mode dontAsk \
  --tools "WebSearch,WebFetch,Read" \
  --allowedTools "WebSearch" "WebFetch" "Read(~/Library/Messages/Attachments/**)" "$REPLY" "$HISTORY" "$PROPOSE" \
  --disallowedTools "Bash" "Write" "Edit" "NotebookEdit" "Agent" "Skill" \
  --mcp-config "$STATE/mcp.json" \
  --settings "$STATE/settings.json" \
  --channels plugin:imessage@claude-plugins-official "$@"
