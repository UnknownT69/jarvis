// Picks up a request from Claude's tool and asks the owner about it.
import { randomInt } from "node:crypto";
import { existsSync, renameSync, rmSync } from "node:fs";
import { HANDLE, PENDING, PROPOSAL, readJson, tellOwner, writeJson } from "./common.mjs";

if (existsSync(PROPOSAL)) {
  const taken = `${PROPOSAL}.taken`;
  renameSync(PROPOSAL, taken);
  const p = readJson(taken);
  rmSync(taken);
  if (p && HANDLE.test(p.to) && typeof p.text === "string") {
    const replaced = existsSync(PENDING);
    const code = String(randomInt(1000, 10000));
    // Saved before asking, so what goes out later is exactly what was shown.
    writeJson(PENDING, { to: p.to, text: p.text, code, askedAt: Date.now(), wrong: 0 });
    tellOwner(
      `Jarvis wants to send this to ${p.to}:\n\n${p.text}\n\n` +
        `Reply YES ${code} to send it or NO ${code} to cancel. You have 10 minutes.` +
        (replaced ? " This replaces the last one I asked about." : ""),
    );
    console.log("asked the owner to approve a message");
  }
}
