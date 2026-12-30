// The only way Claude can start a message to someone else. It writes the
// request down and nothing more: jarvis.sh asks the owner and does the sending.
// A small MCP server over stdin/stdout.
import { createInterface } from "node:readline";
import { HANDLE, PROPOSAL, ownerHandles, writeJson } from "./common.mjs";
import { cleanHandle, lookUp } from "./contacts.mjs";

const TOOL = {
  name: "propose_message",
  description:
    "Ask the owner to approve an iMessage to someone else. This does not send anything. " +
    "A script handles it: the owner is texted the exact message and approves it with a code, unless they've told the script not to ask for that person. " +
    "A new request replaces one that is still waiting.",
  inputSchema: {
    type: "object",
    properties: {
      to: { type: "string", description: "A name the owner used, such as Mum, or a phone number with country code, or an Apple ID email." },
      text: { type: "string", description: "The exact message to send. At most 1000 characters." },
    },
    required: ["to", "text"],
    additionalProperties: false,
  },
};

// Control characters, and the ones that make text display in a different order.
// eslint-disable-next-line no-control-regex
const HIDDEN = /[\u0000-\u0009\u000b-\u001f\u007f-\u009f\u200b\u200e\u200f\u202a-\u202e\u2060-\u2069\ufeff]/;

function propose({ to, text } = {}) {
  if (typeof to !== "string" || typeof text !== "string") throw new Error("to and text must both be text.");
  // Anything with an @ or no letters is an address. The rest is a name to look up.
  const { handle: recipient, name } =
    to.includes("@") || !/\p{L}/u.test(to) ? { handle: cleanHandle(to) } : lookUp(to);
  if (!HANDLE.test(recipient)) throw new Error("Use a phone number with its country code, or an email.");
  if (ownerHandles().includes(recipient.toLowerCase())) throw new Error("That's the owner. Use the iMessage reply tool.");
  if (!text.trim()) throw new Error("The message is empty.");
  if (text.length > 1000) throw new Error("The message is over 1000 characters.");
  if (HIDDEN.test(text)) throw new Error("The message has hidden characters in it.");
  writeJson(PROPOSAL, { to: recipient, name, text });
  return "NOT SENT YET. A script has the request now. It will ask the owner, or send it if they've said always for this person, and tell them what happened. Don't say it was sent.";
}

const reply = (id, body) => process.stdout.write(JSON.stringify({ jsonrpc: "2.0", id, ...body }) + "\n");

createInterface({ input: process.stdin }).on("line", (line) => {
  let msg;
  try {
    msg = JSON.parse(line);
  } catch {
    return;
  }
  const { id, method, params } = msg;
  if (id === undefined || method === undefined) return; // notifications need no answer
  if (method === "initialize") {
    reply(id, {
      result: {
        protocolVersion: params?.protocolVersion ?? "2025-06-18",
        capabilities: { tools: {} },
        serverInfo: { name: "jarvis", version: "1.3.0" },
      },
    });
  } else if (method === "ping") {
    reply(id, { result: {} });
  } else if (method === "tools/list") {
    reply(id, { result: { tools: [TOOL] } });
  } else if (method === "tools/call" && params?.name === TOOL.name) {
    try {
      reply(id, { result: { content: [{ type: "text", text: propose(params.arguments) }] } });
    } catch (e) {
      reply(id, { result: { content: [{ type: "text", text: e.message }], isError: true } });
    }
  } else {
    reply(id, { error: { code: -32601, message: "Not supported" } });
  }
});
