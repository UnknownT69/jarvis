# Jarvis

A personal assistant I text over iMessage. It runs on a 2017 MacBook Pro at home, so there's no server to rent and no app to install on my phone. Claude Code does the thinking. This repo is what keeps it running and stops it spending money when nobody's talking to it.

```mermaid
flowchart LR
  P[My phone] -->|iMessage| DB[(Messages database)]
  DB -->|checked every 5s, locally| J[jarvis.sh]
  J -->|only when I've texted| C[Claude Code in tmux]
  C -->|iMessage plugin| P
  J -.->|restarts it if it dies or sticks| C
  J -.->|texts me if it's down, or needs a yes| P
```

## What it does

- Answers my texts. Other people's messages are ignored.
- Understands voice notes. They're turned into text on the Mac with whisper.cpp, and the audio isn't uploaded.
- Messages someone else when I ask, but only after I approve the exact words with a code. I can approve once, or always for that person.
- Answers `status` with how long it's been up and what today cost, without using Claude.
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
5. Run `bash install.sh`, wait a minute and text yourself.

`tmux attach -t imsg` shows what it's doing. Press Ctrl-B then D to leave it running. `bash install.sh --remove` takes it off again.

To keep a MacBook awake with the lid shut, run `sudo pmset -a disablesleep 1`. Leave it plugged in and somewhere it can cool down.

The iMessage plugin is part of Claude Code's [channels](https://code.claude.com/docs/en/channels), which is a research preview. It may change.

## Messaging someone else

I can use names. A script looks them up in the Mac's Contacts app, after macOS has asked me to allow it. Claude can't open my contacts: it passes on the name I used, and the number only goes to me, in the approval text. If two people match, or someone has two mobiles, it asks.

Nicknames can go in `contacts.txt` (copy `contacts.example.txt`), which is checked first. To keep Jarvis out of Contacts, set `MAC_CONTACTS="0"` and use only that file.

Claude can't send a message to anyone but me. It can only ask, with a tool that writes the request down. Then the script, not Claude, texts me:

> Jarvis wants to send this to Mum (+447700900111):
>
> See you at 6
>
> YES 4821 - send it this once<br>
> ALWAYS 4821 - send it, and don't ask again for this person<br>
> NO 4821 - don't send it
>
> You have 10 minutes.

What goes out is the saved copy of what I was shown. The code works once. A new request needs a new code, five wrong codes cancel it, and a yes only counts from my own iMessage. When you text yourself, Jarvis's messages come back looking like yours, so anything with its signature is ignored. It can't say yes to itself.

### Approve once, or always

`ALWAYS` only covers the person in that message. After that Jarvis messages them without asking, and texts me what it sent each time. `ASK FIRST` switches approval back on for everyone, and `ASK FIRST Mum` for one person. `status` shows who's on the list.

Asking every time is safer. If a web page tricked Claude, "always" would let it message that person before I'd seen the words. So it's never on by default, it can't be turned on for everyone at once, and after 10 automatic messages in an hour it goes back to asking.

## What Claude can and can't do

Version 1.0 ran with `--dangerously-skip-permissions`. Version 1.1 doesn't. Claude can search the web, open web pages, look at pictures you send it, read and reply in your own chat, and ask to message someone. It has no command line and can't edit files.

Know the limits before you run it:

- Claude reads your chat with it and can open web pages. A page that tricks it could get it to give away something from that chat, so don't text it passwords.
- Keep only your own numbers on the iMessage plugin's access list. The plugin can reply to anyone on it without asking. Jarvis won't start if it finds someone else there.
- Anyone who can use your Mac can change these files. The locks are for Claude, not for them.

`.env`, `contacts.txt`, `state/` and `logs/` are ignored by git. `logs/pane.log` contains your conversations, so don't share it.

## Tests

`npm test` runs the real scripts against a made-up Messages database and a fake Claude: crashes, hangs, a missing program, lost access, voice notes meant for someone else, and every way I could think of to send a message I haven't allowed. It needs tmux, sqlite3 and gcc, and never reads your messages.

## Next

Discord, so it doesn't need a Mac on all day.

I built this with Claude Code. MIT licence.
