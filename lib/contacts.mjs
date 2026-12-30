// Finds someone's number from their name. Looks in contacts.txt first, then in the
// Mac's Contacts app if MAC_CONTACTS is on. Claude only passes a name in: it can't
// open either one, and isn't told the number.
import { execFileSync } from "node:child_process";
import { existsSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { HANDLE, ROOT } from "./common.mjs";

const key = (name) => name.trim().replace(/\s+/g, " ").toLowerCase();
const plain = (name) => name.replace(/[\p{C}\s]+/gu, " ").trim().slice(0, 60);

export function cleanHandle(h) {
  if (h.includes("@")) return h.trim();
  const n = h.replace(/[^+0-9]/g, "").replace(/^00/, "+");
  // 07700 900111 becomes +447700900111 if COUNTRY_CODE is +44.
  const code = process.env.COUNTRY_CODE ?? "";
  return n.startsWith("0") && /^\+[1-9][0-9]{0,2}$/.test(code) ? code + n.slice(1) : n;
}

function fromFile() {
  const file = join(ROOT, "contacts.txt");
  if (!existsSync(file)) return [];
  return readFileSync(file, "utf8").split(/\r?\n/)
    .filter((l) => l.includes("=") && !l.trim().startsWith("#"))
    .map((l) => {
      const at = l.indexOf("=");
      return { name: plain(l.slice(0, at)), handle: cleanHandle(l.slice(at + 1)) };
    })
    .filter((c) => c.name);
}

const SCRIPT = `on run argv
  set q to item 2 of argv
  set out to ""
  tell application "Contacts"
    repeat with p in (every person whose name is q or first name is q or nickname is q)
      set out to out & "P" & tab & (name of p) & linefeed
      repeat with n in phones of p
        set out to out & "N" & tab & (label of n) & tab & (value of n) & linefeed
      end repeat
      repeat with e in emails of p
        set out to out & "E" & tab & (label of e) & tab & (value of e) & linefeed
      end repeat
    end repeat
  end tell
  return out
end run`;

// Everyone in the Contacts app with this full name, first name or nickname.
function fromMac(name) {
  let out;
  try {
    out = execFileSync("osascript", ["-", "contacts", name], {
      input: SCRIPT, encoding: "utf8", timeout: 30_000, stdio: ["pipe", "pipe", "ignore"],
    });
  } catch {
    throw new Error("Jarvis couldn't open Contacts on the Mac. The owner may need to allow it there. Ask for the number.");
  }
  const people = [];
  for (const line of out.split(/\r?\n/)) {
    const [kind, a = "", b = ""] = line.split("\t");
    if (kind === "P") people.push({ name: plain(a), phones: [], emails: [] });
    else if (kind === "N") people.at(-1)?.phones.push({ mobile: /mobile|iphone/i.test(a), handle: cleanHandle(b) });
    else if (kind === "E") people.at(-1)?.emails.push({ mobile: false, handle: cleanHandle(b) });
  }
  return people.map(({ name, phones, emails }) => {
    const all = (phones.length ? phones : emails).filter((x) => HANDLE.test(x.handle));
    const mobiles = all.filter((x) => x.mobile);
    return { name, handles: [...new Set((mobiles.length ? mobiles : all).map((x) => x.handle))] };
  });
}

// Returns { handle, name }. Never guesses between two people or two numbers.
export function lookUp(name) {
  const saved = fromFile().filter((c) => key(c.name) === key(name));
  if (saved.length > 1) throw new Error("There's more than one person with that name. Ask which number to use.");
  if (saved.length) {
    if (!HANDLE.test(saved[0].handle)) throw new Error("The number saved for that name isn't valid. Ask for the number.");
    return saved[0];
  }
  const people = process.env.MAC_CONTACTS === "1" ? fromMac(plain(name)) : [];
  if (!people.length) throw new Error("That name isn't in the owner's contacts. Ask for the number.");
  const handles = [...new Set(people.flatMap((p) => p.handles))];
  if (!handles.length) throw new Error("There's no full number saved for that name. Ask for it, with the country code.");
  if (handles.length > 1) {
    throw new Error(people.length > 1
      ? "There's more than one person with that name. Ask for the full name or the number."
      : "That person has more than one number. Ask which one to use.");
  }
  return { handle: handles[0], name: people.find((p) => p.handles.length).name };
}

// "Mum (+44...)" if there's a name for them, or just the number.
export function label(handle, name) {
  const known = fromFile().find((c) => c.handle.toLowerCase() === handle.toLowerCase())?.name ?? name;
  return known ? `${known} (${handle})` : handle;
}
