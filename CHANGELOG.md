# Changelog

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
