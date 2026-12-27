import "dotenv/config";
import { existsSync, mkdirSync, readFileSync, readdirSync, statSync, writeFileSync } from "node:fs";
import { execFileSync } from "node:child_process";
import { dirname, join } from "node:path";
import { homedir } from "node:os";
import { fileURLToPath } from "node:url";

// Adds up today's token use from Claude Code's own transcripts and texts the
// owner once a day if it passes USAGE_ALERT_DAILY_USD. On a subscription you
// aren't billed per token: the dollar figure shows how fast the plan's
// allowance is going.

const ROOT = dirname(fileURLToPath(import.meta.url));
const LOGS = join(ROOT, "logs");
const STATE = join(ROOT, "state");
const DAILY_LOG = join(LOGS, "usage-daily.log");
const ALERTED = join(STATE, "usage_alerted");
// Claude Code names each transcript folder after the project path.
const TRANSCRIPTS = join(homedir(), ".claude", "projects", ROOT.replace(/[^A-Za-z0-9]/g, "-"));

const threshold = Number(process.env.USAGE_ALERT_DAILY_USD ?? "25");
const owner = process.env.OWNER_NUMBER;
if (!Number.isFinite(threshold) || threshold <= 0) throw new Error("USAGE_ALERT_DAILY_USD must be a positive number");
if (!owner) throw new Error("OWNER_NUMBER is not set in .env");

type Price = { in: number; out: number; write5m: number; write1h: number; read: number };

// Dollars per million tokens, from
// https://platform.claude.com/docs/en/about-claude/pricing (checked 27 December 2026).
const PRICES: Record<string, Price> = {
  sonnet: { in: 2, out: 10, write5m: 2.5, write1h: 4, read: 0.1 },
  opus: { in: 4, out: 20, write5m: 5, write1h: 8, read: 0.2 },
  fable: { in: 8, out: 40, write5m: 10, write1h: 16, read: 0.2 },
  haiku: { in: 0.1, out: 0.5, write5m: 0.125, write1h: 0.2, read: 0.01 },
};
const HAIKU_LONG: Price = { in: 0.5, out: 2.5, write5m: 0.625, write1h: 1, read: 0.05 };

function priceFor(model: string, promptTokens: number): Price {
  if (model.includes("haiku") && promptTokens > 100_000) return HAIKU_LONG;
  const name = Object.keys(PRICES).find((k) => model.includes(k));
  if (!name) console.log(`no price for ${model}, using sonnet`);
  return PRICES[name ?? "sonnet"];
}

const localDate = (d: Date) => d.toLocaleDateString("en-CA"); // YYYY-MM-DD
const today = localDate(new Date());

let calls = 0;
let usd = 0;
const seen = new Set<string>();

const files = existsSync(TRANSCRIPTS) ? readdirSync(TRANSCRIPTS).filter((f) => f.endsWith(".jsonl")) : [];
for (const file of files) {
  const path = join(TRANSCRIPTS, file);
  if (localDate(statSync(path).mtime) < today) continue;
  for (const line of readFileSync(path, "utf8").split("\n")) {
    if (!line.includes('"usage"')) continue;
    let e: any;
    try {
      e = JSON.parse(line);
    } catch {
      continue; // half-written last line
    }
    const u = e?.message?.usage;
    const model: string = e?.message?.model ?? "";
    if (e?.type !== "assistant" || !u || !e.timestamp || model === "<synthetic>") continue;
    if (localDate(new Date(e.timestamp)) !== today) continue;
    // One reply can be written to the transcript several times.
    const key = `${e.message.id}:${e.requestId ?? e.uuid}`;
    if (seen.has(key)) continue;
    seen.add(key);

    const input = u.input_tokens ?? 0;
    const read = u.cache_read_input_tokens ?? 0;
    const write = u.cache_creation_input_tokens ?? 0;
    const write1h = u.cache_creation?.ephemeral_1h_input_tokens ?? 0;
    const p = priceFor(model, input + read + write);
    usd +=
      (input * p.in +
        (u.output_tokens ?? 0) * p.out +
        (write - write1h) * p.write5m +
        write1h * p.write1h +
        read * p.read) /
      1e6;
    calls++;
  }
}

mkdirSync(LOGS, { recursive: true });
mkdirSync(STATE, { recursive: true });
const earlier = existsSync(DAILY_LOG)
  ? readFileSync(DAILY_LOG, "utf8").split("\n").filter((l) => l && !l.startsWith(today))
  : [];
writeFileSync(DAILY_LOG, [...earlier, `${today}  calls=${calls}  $${usd.toFixed(2)}`, ""].join("\n"));

const alerted = existsSync(ALERTED) && readFileSync(ALERTED, "utf8").trim() === today;
console.log(`${today} calls=${calls} $${usd.toFixed(2)} of $${threshold}`);

if (usd >= threshold && !alerted) {
  const text = `Jarvis: today's Claude usage has reached $${usd.toFixed(2)} at API prices. Your limit is $${threshold}. I'll only say this once today.\nSent by Jarvis`;
  const script = `on run argv
  tell application "Messages"
    set svc to 1st account whose service type = iMessage
    send (item 2 of argv) to participant (item 1 of argv) of svc
  end tell
end run`;
  execFileSync("osascript", ["-e", script, owner, text]);
  writeFileSync(ALERTED, today + "\n");
}
