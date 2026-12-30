// Names for people, from contacts.txt. You edit that file yourself: Claude can't
// read it or change it, and only finds out whether a name was found.
import { existsSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { HANDLE, ROOT } from "./common.mjs";

const key = (name) => name.trim().replace(/\s+/g, " ").toLowerCase();
export const cleanHandle = (h) => (h.includes("@") ? h.trim() : h.replace(/[\s()-]/g, ""));

function contacts() {
  const file = join(ROOT, "contacts.txt");
  if (!existsSync(file)) return [];
  return readFileSync(file, "utf8").split(/\r?\n/)
    .filter((l) => l.includes("=") && !l.trim().startsWith("#"))
    .map((l) => {
      const at = l.indexOf("=");
      return { name: l.slice(0, at).trim(), handle: cleanHandle(l.slice(at + 1)) };
    })
    .filter((c) => c.name);
}

// Returns the number or email for a name. Never guesses between two people.
export function handleFor(name) {
  const found = contacts().filter((c) => key(c.name) === key(name));
  if (!found.length) throw new Error("That name isn't in the owner's contacts file. Ask for the number.");
  if (found.length > 1) throw new Error("There's more than one person with that name. Ask which number to use.");
  if (!HANDLE.test(found[0].handle)) throw new Error("The number saved for that name isn't valid. Ask for the number.");
  return found[0].handle;
}

// "Mum (+44...)" if they're in the file, or just the number.
export function label(handle) {
  const c = contacts().find((x) => x.handle.toLowerCase() === handle.toLowerCase());
  return c ? `${c.name} (${handle})` : handle;
}
