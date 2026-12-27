// The iMessage plugin can reply to anyone on its allowlist without asking.
// So nobody but the owner may be on it. Prints what's wrong, or nothing.
import { existsSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";
import { ownerHandles, readJson } from "./common.mjs";

const file = join(homedir(), ".claude", "channels", "imessage", "access.json");
if (existsSync(file)) {
  const a = readJson(file);
  const mine = new Set(ownerHandles());
  if (!a) console.log("can't read the iMessage access list");
  else if ((a.allowFrom ?? []).some((h) => !mine.has(String(h).toLowerCase())))
    console.log("someone who isn't in OWNER_HANDLES is on the iMessage access list");
  else if (Object.keys(a.groups ?? {}).length) console.log("a group chat is on the iMessage access list");
  else if (a.dmPolicy === "pairing") console.log("iMessage pairing is on, so strangers would get a reply");
}
