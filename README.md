# Jarvis

A personal assistant I text over iMessage. It runs on a 2017 MacBook Pro at home, so there's no server to rent and no app to install on my phone. Claude Code does the thinking. This repo is what keeps it running and stops it spending money when nobody's talking to it.

```mermaid
flowchart LR
  P[My phone] -->|iMessage| DB[(Messages database)]
  DB -->|checked every 5s, locally| J[jarvis.sh]
  J -->|only when I've texted| C[Claude Code in tmux]
  C -->|iMessage plugin| P
  J -.->|restarts it if it dies or sticks| C
  J -.->|texts me if it's down| P
```

## What it does

- Answers my texts. Other people's messages are ignored.
- Understands voice notes. They're turned into text on the Mac with whisper.cpp, and the audio isn't uploaded.
- Messages someone else when I ask, after showing me the exact text and who it's going to.
- Texts me if the day's usage passes a limit I set.
- Texts me if it breaks, using AppleScript so the alert doesn't depend on Claude.

## How it stays up

Three things watch each other. launchd restarts `jarvis.sh`. `jarvis.sh` restarts Claude Code. tmux holds the session.

| What goes wrong | What happens |
| --- | --- |
| Claude Code crashes | Relaunched, and it checks for anything it missed |
| Claude Code won't start | Waits longer between tries (30 seconds, up to 15 minutes) and texts me after the third |
| Claude Code moves on disk | Found again at the next launch |
| It's running but not replying | Restarted once after 10 minutes, then it tells me |
| macOS blocks access to Messages | Texts me, and checks every 10 minutes until it's fixed |
| The Mac restarts | Starts again once I've logged in |

## What it costs

The first version asked Claude to check for messages every 90 seconds, all day. I measured that at $1 to $2 an hour at API prices. Now the check is a local database read, and Claude is only called when there's a new text. An idle day costs nothing.

## The bug that taught me the most

The first watchdog passed both of my tests: I killed Claude and it was back in 92 seconds. Then the Claude Code program disappeared from the path I'd typed into the script. The watchdog tried to start a file that wasn't there about 16,800 times over five months, and never told me.

It had only been built for a crash. Version 1.0 looks for Claude Code each time, slows down when starting fails, and texts me. There's a test for exactly that.

## Setup

New to this? [SETUP.md](SETUP.md) goes through it one step at a time. The short version:

You need a Mac signed in to iMessage, a Claude account that works with Claude Code, and [Claude Code](https://code.claude.com/docs/en/setup), [Node](https://nodejs.org), [Bun](https://bun.sh) and tmux. Voice notes also need [whisper.cpp](https://github.com/ggml-org/whisper.cpp) with the `base.en` model.

1. Clone the repo, then run `cp .env.example .env` and put in your own number.
2. Run `claude` in the folder and type `/plugin install imessage@claude-plugins-official`. Choose user scope.
3. If you text from a second number or email, add it with `/imessage:access allow +44...`. Then type `/exit`.
4. In System Settings, Privacy & Security, Full Disk Access, add your terminal and the tmux program (`which tmux` shows where it is).
5. Run `claude --dangerously-skip-permissions` once, read the warning and accept it if you're happy with it. Then `/exit`.
6. Run `bash install.sh`, wait a minute and text yourself.

`tmux attach -t imsg` shows what it's doing. Press Ctrl-B then D to leave it running. `bash install.sh --remove` takes it off again.

To keep a MacBook awake with the lid shut, run `sudo pmset -a disablesleep 1`. Leave it plugged in and somewhere it can cool down.

The iMessage plugin is part of Claude Code's [channels](https://code.claude.com/docs/en/channels), which is a research preview. It may change.

## Read this before you run it

Jarvis runs with `--dangerously-skip-permissions`, because nobody is at the keyboard to click Allow. Anything it decides to do on that Mac, it can do. What protects you is that only your own handles get through.

Asking before it messages someone else is an instruction in `CLAUDE.md`. Code doesn't enforce it yet. That's the first thing on the list below.

`.env`, `state/` and `logs/` are ignored by git. `logs/pane.log` contains your conversations, so don't share it.

## Tests

`npm test` runs the real scripts against a made-up Messages database and a fake Claude: crashes, hangs, a missing program, lost access, and voice notes meant for someone else. It needs tmux, sqlite3 and gcc, and never reads your messages.

## Next

- 1.1: enforce the yes before messaging someone else in code
- 1.2: look up names, so "text Mum" works
- 1.3: a `status` text that says how long it's been up and what today cost

I built this with Claude Code. MIT licence.
