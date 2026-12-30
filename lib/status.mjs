// Answers "status" without Claude, so it's free and still works at a usage limit.
import { existsSync, readFileSync, statSync } from "node:fs";
import { join } from "node:path";
import { PENDING, ROOT, readJson } from "./common.mjs";
import { label } from "./contacts.mjs";
import { trusted } from "./trust.mjs";

const MINUTES = Number(process.env.APPROVAL_MINUTES ?? "10");

function ago(seconds) {
  const m = Math.floor(seconds / 60), h = Math.floor(m / 60), d = Math.floor(h / 24);
  const n = (x, word) => `${x} ${word}${x === 1 ? "" : "s"}`;
  if (d) return h % 24 ? `${n(d, "day")} ${n(h % 24, "hour")}` : n(d, "day");
  if (h) return m % 60 ? `${n(h, "hour")} ${n(m % 60, "minute")}` : n(h, "hour");
  return m ? n(m, "minute") : "less than a minute";
}

function since(file) {
  const path = join(ROOT, "state", file);
  const t = existsSync(path) ? Number(readFileSync(path, "utf8")) : NaN;
  return t > 0 ? ago(Math.max(0, Date.now() / 1000 - t)) : null;
}

function usage() {
  const path = join(ROOT, "logs", "usage-daily.log");
  const today = new Date().toLocaleDateString("en-CA");
  const line = existsSync(path) && readFileSync(path, "utf8").split("\n").find((l) => l.startsWith(today));
  const m = line && /calls=(\d+)\s+\$([\d.]+)/.exec(line);
  if (!m) return "Today's usage hasn't been added up yet.";
  const at = statSync(path).mtime.toTimeString().slice(0, 5);
  return `Today: $${m[2]} at API prices, ${m[1]} calls (as of ${at}).`;
}

export function status() {
  const up = since("started_at"), claude = since("claude_started_at");
  const lines = [up ? `Jarvis has been up for ${up}.` : "Jarvis is up."];
  if (claude) lines.push(`Claude last started ${claude} ago.`);
  if (existsSync(join(ROOT, "state", "alert-limit"))) lines.push("Claude is at its usage limit, so replies are waiting.");
  lines.push(usage());
  const p = readJson(PENDING);
  if (p && Date.now() - p.askedAt <= MINUTES * 60_000) lines.push(`Waiting for your yes: a message to ${label(p.to, p.name)}.`);
  if (trusted().length) lines.push(`Not asking first for: ${trusted().map((t) => label(t.handle, t.name)).join(", ")}.`);
  return lines.join("\n");
}
