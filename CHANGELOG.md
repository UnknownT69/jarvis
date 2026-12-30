# Changelog

## 1.3.0

- Finds people in your Mac's Contacts app, so you don't have to type them into a file. Your Mac asks for permission the first time. It looks for a full name, first name or nickname.
- Claude still can't open your contacts. It passes on the name, and a script finds the number.
- If two people match, or someone has two mobile numbers, it asks you which. It doesn't guess.
- `COUNTRY_CODE` in `.env` lets it use numbers saved like 07700 900111.

If you're updating: add `MAC_CONTACTS="1"` and `COUNTRY_CODE="+44"` (or yours) to `.env`, pull the new files, then run `bash install.sh` again.

## 1.2.0

- Text `status` to see how long it's been up, what today cost and whether a message is waiting for your yes. It doesn't use Claude, so it's free and works at a usage limit.
- Message people by name. Put them in `contacts.txt`, then "tell Mum I'm running late" works. You still approve every message, and you're shown the number as well as the name.
- Approve once or always. When Jarvis asks, reply `YES` and the code for that message, or `ALWAYS` and the code to stop it asking for that person. It still texts you what it sent. Text `ASK FIRST` to go back to approving everyone, or `ASK FIRST Mum` for one person.
- After 10 automatic messages in an hour it starts asking again, in case something's gone wrong.
- The approval text now shows the real time limit if you've changed `APPROVAL_MINUTES`. Before, it always said 10 minutes.
- Newer versions of the GitHub actions that run the tests.

If you're updating: pull the new files, then run `bash install.sh` again.

## 1.1.0

- Messaging someone else now needs a yes that Claude can't fake or skip. The script asks, checks the code and sends. Claude can only make the request.
- Claude no longer runs with `--dangerously-skip-permissions`. It gets a short list of tools, with no command line and no file editing.
- Won't start if anyone but the owner is on the iMessage plugin's access list.
- Fixes Jarvis reading its own replies as new messages when you text yourself.
- Ignores SMS, because the sender can be faked.

If you're updating: pull the new files, then run `bash install.sh` again.

## 1.0.0

First public version. Changes from the one I'd been running at home:

- Finds Claude Code at every launch. The old path was fixed, and Jarvis stopped when it changed.
- Waits longer between failed launches and texts me after the third.
- Restarts Claude when it's running but hasn't replied for 10 minutes.
- Only types into the session when Claude is there. Before, messages could land in a shell and run as commands.
- Leaves voice notes I send to other people alone. Before, any voice note I sent was treated as an instruction.
- Handles each voice note once. Before, it could be answered as a voice note and again as a text.
- Checks every 10 minutes when it can't read Messages. Before, it called Claude every cycle.
- Reads phone numbers and paths from `.env`.
- Keeps voice note transcripts out of the event log, and caps log size.
- Uses December 2026 prices for the spending alert.
- Adds tests and an installer.
