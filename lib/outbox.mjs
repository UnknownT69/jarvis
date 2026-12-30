// Picks up a request from Claude's tool and asks the owner about it. If the owner
// has already said "always" for that person, sends it and tells them what went.
import { randomInt } from "node:crypto";
import { existsSync, renameSync, rmSync } from "node:fs";
import { HANDLE, PENDING, PROPOSAL, readJson, send, tellOwner, writeJson } from "./common.mjs";
import { label } from "./contacts.mjs";
import { isTrusted, underLimit } from "./trust.mjs";

if (existsSync(PROPOSAL)) {
  const taken = `${PROPOSAL}.taken`;
  renameSync(PROPOSAL, taken);
  const p = readJson(taken);
  rmSync(taken);
  const valid = p && HANDLE.test(p.to) && typeof p.text === "string";
  if (valid && isTrusted(p.to) && underLimit()) {
    let ok = true;
    try {
      send(p.to, p.text);
    } catch {
      ok = false;
    }
    tellOwner(
      ok
        ? `Jarvis: sent to ${label(p.to, p.name)}, because you said always:\n\n${p.text}\n\nText ASK FIRST to approve messages again.`
        : `Jarvis: Messages wouldn't send that to ${label(p.to, p.name)}. Check they use iMessage.`,
    );
    console.log(ok ? "sent a message to someone on the always list" : "a message to someone on the always list failed");
  } else if (valid) {
    const replaced = existsSync(PENDING);
    const code = String(randomInt(1000, 10000));
    // Saved before asking, so what goes out later is exactly what was shown.
    writeJson(PENDING, { to: p.to, name: p.name, text: p.text, code, askedAt: Date.now(), wrong: 0 });
    tellOwner(
      `Jarvis wants to send this to ${label(p.to, p.name)}:\n\n${p.text}\n\n` +
        `YES ${code} - send it this once\n` +
        `ALWAYS ${code} - send it, and don't ask again for this person\n` +
        `NO ${code} - don't send it\n\n` +
        `You have ${process.env.APPROVAL_MINUTES ?? "10"} minutes.` +
        (replaced ? " This replaces the last one I asked about." : ""),
    );
    console.log("asked the owner to approve a message");
  }
}
