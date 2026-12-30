# Set up Jarvis

Jarvis is an AI assistant you text over iMessage. This gets it running on your own Mac. You'll copy and paste a few lines into Terminal.

**Read this first.** Jarvis reads your chat with it and can open web pages by itself. It can't run commands or change files, and it can't message anyone else without your yes. Don't put it on a work computer, and don't text it passwords.

## What you need

- A Mac that can stay on, signed in to iMessage
- A Claude account that works with Claude Code
- [Homebrew](https://brew.sh) and [Node](https://nodejs.org), both installed

## 1. Install the tools

Open Terminal and paste these one at a time:

```bash
curl -fsSL https://claude.ai/install.sh | bash
```

```bash
curl -fsSL https://bun.sh/install | bash
```

```bash
brew install tmux
```

Close Terminal and open it again.

## 2. Download Jarvis

```bash
cd ~ && git clone https://github.com/UnknownT69/jarvis.git && cd jarvis
```

If your Mac offers to install developer tools, say yes, then paste it again.

## 3. Put your number in

```bash
cp .env.example .env && open -e .env
```

A settings file opens. Change these three lines and save it:

- `OWNER_NUMBER` is your mobile number, starting with your country code, such as `+44`.
- `OWNER_HANDLES` is the same number, plus your Apple ID email if you text from it. Leave a space between them.
- `VOICE_ENABLED` should be `"0"` for now. Voice notes need an extra tool.

This file stays on your Mac. Don't share it.

## 4. Let it read your messages

1. In Terminal, run `which tmux` and copy the line it prints.
2. Open System Settings, then Privacy & Security, then Full Disk Access.
3. Press +, choose Terminal, and switch it on.
4. Press + again, press Cmd+Shift+G, paste the line you copied, and switch that on too.

Quit Terminal and open it again.

## 5. Connect Claude to iMessage

```bash
cd ~/jarvis && claude
```

Sign in when it asks, and say you trust the folder. Then type:

```
/plugin install imessage@claude-plugins-official
```

Choose user scope. If you'll text from a different number or Apple ID to the one this Mac uses, add it. Only ever add your own:

```
/imessage:access allow +447700900000
```

Type `/exit` when you're done.

## 6. Start it

```bash
bash install.sh
```

If something's missing, it tells you what. Otherwise wait a minute, then text yourself "what can you do?" The first time it replies, your Mac may ask if it can control Messages. Click OK.

From now on it starts by itself when you log in.

## Ask it to message someone

Text it something like "tell +447700900111 I'm running late". It texts you the exact message and a code. Reply with one of these and the code:

- `YES` sends it this once
- `ALWAYS` sends it and stops asking for that person
- `NO` cancels it

If you choose always, it still texts you what it sent. Text `ASK FIRST` whenever you want to go back to approving.

You can use names too, such as "tell Mum I'm running late". Jarvis looks them up in your Mac's Contacts app. The first time, your Mac asks if that's OK, so do it once while you're sitting at it.

Two settings in `.env` control this. `COUNTRY_CODE` should be yours, such as `+44`. Set `MAC_CONTACTS` to `"0"` if you'd rather Jarvis stayed out of Contacts.

## Check on it

Text it `status`. It tells you how long it's been running and what today cost.

## If it doesn't reply

| Try this | What it does |
| --- | --- |
| `tail -20 ~/jarvis/logs/events.log` | Shows what went wrong |
| `tmux attach -t imsg` | Shows Claude's screen. Press Ctrl+B, then D, to leave |
| Check step 4 again | macOS updates can switch that access off |

## Turn it off

```bash
cd ~/jarvis && bash install.sh --remove
```

Stuck? [Open an issue](https://github.com/UnknownT69/jarvis/issues) and say which step you're on. Take your phone number out of anything you paste.
