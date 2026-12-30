// Reads the owner's new texts, passed in by jarvis.sh from read-inbox.sh.
// Handles "yes 1234", "always 1234", "no 1234" and "ask first" itself. Prints "new" if anything else is
// waiting for Claude. Answers "status" itself too.
import { existsSync, readFileSync, rmSync } from "node:fs";
import { PENDING, readJson, send, tellOwner, writeJson } from "./common.mjs";
import { cleanHandle, label, lookUp } from "./contacts.mjs";
import { status } from "./status.mjs";
import { isTrusted, trust, trusted, untrust } from "./trust.mjs";

const MINUTES = Number(process.env.APPROVAL_MINUTES ?? "10");

// Newer macOS leaves the text column empty and keeps the words in a blob.
// Same method as Anthropic's iMessage plugin.
function decodeBody(buf) {
  let i = buf.indexOf("NSString");
  if (i < 0) return "";
  i = buf.indexOf(0x2b, i + 8);
  if (i < 0) return "";
  let len = buf[++i];
  i++;
  if (len === 0x81) { len = buf[i]; i += 1; }
  else if (len === 0x82) { len = buf.readUInt16LE(i); i += 2; }
  else if (len === 0x83) { len = buf.readUIntLE(i, 3); i += 3; }
  return i + len > buf.length ? "" : buf.toString("utf8", i, i + len);
}

function decide(answer, code) {
  const p = readJson(PENDING);
  if (!p) return tellOwner("Jarvis: there's nothing waiting for a yes or no.");
  if (Date.now() - p.askedAt > MINUTES * 60_000) {
    rmSync(PENDING);
    return tellOwner("Jarvis: that one ran out, so I haven't sent it. Ask me again if you still want it.");
  }
  if (code !== p.code) {
    if (p.wrong >= 4) {
      rmSync(PENDING);
      return tellOwner("Jarvis: too many wrong codes, so I've cancelled that message.");
    }
    writeJson(PENDING, { ...p, wrong: p.wrong + 1 });
    return tellOwner("Jarvis: that code doesn't match, so I haven't sent anything.");
  }
  // Removed first, so one yes can never send twice.
  rmSync(PENDING);
  if (answer === "no") return tellOwner(`Jarvis: cancelled. Nothing went to ${label(p.to, p.name)}.`);
  try {
    send(p.to, p.text);
  } catch {
    console.error("approved message failed to send");
    return tellOwner(`Jarvis: Messages wouldn't send that to ${label(p.to, p.name)}. Check they use iMessage.`);
  }
  console.error("approved message sent");
  if (answer !== "always") return tellOwner(`Jarvis: sent to ${label(p.to, p.name)}.`);
  trust(p.to, p.name);
  return tellOwner(
    `Jarvis: sent to ${label(p.to, p.name)}. I won't ask again for them, but I'll always tell you what I sent. ` +
      "Text ASK FIRST whenever you want to go back to approving.",
  );
}

// "ask first" switches approval back on for everyone, "ask first Mum" for one
// person. Returns false if it's about nobody on the list, so Claude gets it.
function askFirst(who) {
  if (!who) {
    const n = trusted().length;
    untrust();
    tellOwner(n ? "Jarvis: OK. I'll ask you before every message again." : "Jarvis: I already ask you before every message.");
    return true;
  }
  if (!trusted().length) return false;
  let found;
  try {
    found = /[@+]/.test(who) ? { handle: cleanHandle(who) } : lookUp(who);
  } catch {
    return false;
  }
  if (!isTrusted(found.handle)) return false;
  untrust(found.handle);
  tellOwner(`Jarvis: OK. I'll ask you before messaging ${label(found.handle, found.name)} again.`);
  return true;
}

let waiting = false, wantsStatus = false;
const file = process.argv[2];
for (const line of existsSync(file) ? readFileSync(file, "utf8").split("\n") : []) {
  const [rowid, text, body, attachments] = line.split("|");
  if (!rowid) continue;
  const words = text ? Buffer.from(text, "hex").toString("utf8") : decodeBody(Buffer.from(body ?? "", "hex"));
  // When you text yourself, Jarvis's own messages come back looking like yours.
  // They always end in a signature, so they can't pass for a yes.
  if (/Sent by (Claude|Jarvis)\s*$/.test(words)) continue;
  const m = words.length <= 20 && /^\s*(yes|no|always)[\s.,:]*(\d{4})[\s.]*$/i.exec(words);
  const f = words.length <= 80 && /^\s*ask(?: me)? first(?:\s+(?:for\s+)?(.+?))?[\s.!]*$/i.exec(words);
  if (m) decide(m[1].toLowerCase(), m[2]);
  else if (f && askFirst(f[1])) continue;
  else if (/^\s*status[\s.?!]*$/i.test(words) && attachments !== "1") wantsStatus = true;
  else if (words.trim() || attachments === "1") waiting = true;
}
if (wantsStatus) tellOwner(status());
if (waiting) console.log("new");
