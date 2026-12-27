// Claude Code runs this before every tool call. Anything not on the list is
// blocked, even if your own Claude Code settings allow it. Exit code 2 = no.
import { readFileSync } from "node:fs";

const ALLOWED = new Set((process.env.JARVIS_TOOLS ?? "").split(","));
let tool = "";
try {
  tool = JSON.parse(readFileSync(0, "utf8")).tool_name;
} catch {}
if (!tool || !ALLOWED.has(tool)) {
  console.error(`Jarvis isn't allowed to use ${tool || "that tool"}.`);
  process.exit(2);
}
