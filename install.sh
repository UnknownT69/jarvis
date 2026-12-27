#!/bin/bash
# Sets Jarvis to start at login. Run ./install.sh --remove to undo it.
cd "$(dirname "$0")" || exit 1
LABEL="com.jarvis.assistant"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"

if [ "$1" = "--remove" ]; then
  launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null
  rm -f "$PLIST"
  tmux kill-session -t imsg 2>/dev/null
  echo "Removed. Your .env, state and logs are still here."
  exit 0
fi

[ "$(uname)" = Darwin ] || { echo "Jarvis needs macOS."; exit 1; }
. lib/config.sh   # stops here if there's no .env

missing=0
for tool in tmux node npm bun sqlite3; do
  command -v "$tool" >/dev/null || { echo "Missing: $tool"; missing=1; }
done
if bin=$(find_claude); then echo "Claude Code: $bin"; else echo "Missing: Claude Code"; missing=1; fi
if [ "$VOICE_ENABLED" = 1 ] && { [ ! -x "$WHISPER_BIN" ] || [ ! -f "$WHISPER_MODEL" ]; }; then
  echo "Missing: whisper.cpp or its model. Build it, or set VOICE_ENABLED=\"0\" in .env."; missing=1
fi
[ "$OWNER_NUMBER" = "+447700900000" ] && { echo "Put your own number in .env first."; missing=1; }
[ $missing = 0 ] || exit 1

npm install || exit 1
chmod +x ./*.sh
mkdir -p "$HOME/Library/LaunchAgents"
cat > "$PLIST" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key><array><string>/bin/bash</string><string>$JARVIS_HOME/jarvis.sh</string></array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
  <key>ThrottleInterval</key><integer>30</integer>
  <key>StandardErrorPath</key><string>$LOGS/launchd.log</string>
</dict></plist>
P
plutil -lint "$PLIST" || exit 1
launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null
launchctl bootstrap "gui/$(id -u)" "$PLIST" && echo "Jarvis is starting. Give it a minute, then text it."
