// Shared by the Node helpers. Plain JavaScript so it starts quickly.
import { execFileSync } from "node:child_process";
import { mkdirSync, readFileSync, renameSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

export const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..");
export const OUTBOX = join(ROOT, "state", "outbox");
export const PROPOSAL = join(OUTBOX, "proposal.json"); // written by Claude's tool
export const PENDING = join(OUTBOX, "pending.json"); // waiting for the owner's yes
export const SIGNATURE = "Sent by Jarvis";
export const HANDLE = /^(\+[0-9]{7,15}|[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+)$/;

export const ownerHandles = () =>
  (process.env.OWNER_HANDLES ?? "").split(/\s+/).filter(Boolean).map((h) => h.toLowerCase());

export function readJson(path) {
  try {
    return JSON.parse(readFileSync(path, "utf8"));
  } catch {
    return null;
  }
}

export function writeJson(path, value) {
  mkdirSync(dirname(path), { recursive: true, mode: 0o700 });
  const tmp = `${path}.${process.pid}.tmp`;
  writeFileSync(tmp, JSON.stringify(value), { mode: 0o600 });
  renameSync(tmp, path); // never leaves a half-written file
}

const SCRIPT = `on run argv
  tell application "Messages"
    set svc to 1st account whose service type = iMessage
    send (item 2 of argv) to participant (item 1 of argv) of svc
  end tell
end run`;

// Text and recipient go in as arguments, never as code.
export const send = (to, text) =>
  void execFileSync("osascript", ["-", to, text], { input: SCRIPT, stdio: ["pipe", "ignore", "pipe"] });

export const tellOwner = (text) => send(process.env.OWNER_NUMBER, `${text}\n${SIGNATURE}`);
