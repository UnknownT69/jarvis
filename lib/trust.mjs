// People the owner has said "always" to. Only a text from the owner changes this
// list, and Claude can't open it. It goes by number, so if someone's number
// changes in your contacts, Jarvis goes back to asking.
import { join } from "node:path";
import { ROOT, readJson, writeJson } from "./common.mjs";

const TRUSTED = join(ROOT, "state", "trusted.json");
const RECENT = join(ROOT, "state", "outbox", "auto-sent.json");
export const HOURLY_LIMIT = 10; // past this it asks again, in case something's gone wrong

const list = (file) => { const v = readJson(file); return Array.isArray(v) ? v : []; };

// [{ handle, name }]. Version 1.2 saved only the numbers.
export const trusted = () => list(TRUSTED).map((t) => (typeof t === "string" ? { handle: t } : t));
export const isTrusted = (handle) => trusted().some((t) => t.handle === handle.toLowerCase());
const without = (handle) => trusted().filter((t) => t.handle !== handle.toLowerCase());
export const trust = (handle, name) => writeJson(TRUSTED, [...without(handle), { handle: handle.toLowerCase(), name }]);
export const untrust = (handle) => writeJson(TRUSTED, handle ? without(handle) : []);

// Counts one automatic send. False means there have been too many this hour.
export function underLimit() {
  const recent = list(RECENT).filter((t) => Date.now() - t < 3_600_000);
  if (recent.length >= HOURLY_LIMIT) return false;
  writeJson(RECENT, [...recent, Date.now()]);
  return true;
}
