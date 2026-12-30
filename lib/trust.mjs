// People the owner has said "always" to. Only a text from the owner changes this
// list, and Claude can't open it. It holds numbers, not names, so if someone's
// number changes in contacts.txt, Jarvis goes back to asking.
import { join } from "node:path";
import { ROOT, readJson, writeJson } from "./common.mjs";

const TRUSTED = join(ROOT, "state", "trusted.json");
const RECENT = join(ROOT, "state", "outbox", "auto-sent.json");
export const HOURLY_LIMIT = 10; // past this it asks again, in case something's gone wrong

const list = (file) => { const v = readJson(file); return Array.isArray(v) ? v : []; };

export const trusted = () => list(TRUSTED);
export const isTrusted = (handle) => trusted().includes(handle.toLowerCase());
export const trust = (handle) => writeJson(TRUSTED, [...new Set([...trusted(), handle.toLowerCase()])]);
export const untrust = (handle) => writeJson(TRUSTED, handle ? trusted().filter((h) => h !== handle.toLowerCase()) : []);

// Counts one automatic send. False means there have been too many this hour.
export function underLimit() {
  const recent = list(RECENT).filter((t) => Date.now() - t < 3_600_000);
  if (recent.length >= HOURLY_LIMIT) return false;
  writeJson(RECENT, [...recent, Date.now()]);
  return true;
}
