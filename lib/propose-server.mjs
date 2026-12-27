// The only way Claude can start a message to someone else. It writes the
// request down and nothing more: jarvis.sh asks the owner and does the sending.
// A small MCP server over stdin/stdout.
import { createInterface } from "node:readline";
import { HANDLE, PROPOSAL, ownerHandles, writeJson } from "./common.mjs";

const TOOL = {
  name: "propose_message",
  description:
    "Ask the owner to approve an iMessage to someone else. This does not send anything. " +
    "The owner is texted the exact message and recipient and must approve it with a code. " +
    "A new request replaces one that is still waiting.",
  inputSchema: {
    type: "object",
    properties: {
      to: { type: "string", description: "Phone number with country code, such as +447700900123, or an Apple ID email." },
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
  const recipient = to.trim().includes("@") ? to.trim() : to.replace(/[\s()-]/g, "");
  if (!HANDLE.test(recipient)) throw new Error("Use a phone number with its country code, or an email.");
  if (ownerHandles().includes(recipient.toLowerCase())) throw new Error("That's the owner. Use the iMessage reply tool.");
  if (!text.trim()) throw new Error("The message is empty.");
  if (text.length > 1000) throw new Error("The message is over 1000 characters.");
  if (HIDDEN.test(text)) throw new Error("The message has hidden characters in it.");
  writeJson(PROPOSAL, { to: recipient, text });
  return "NOT SENT. The owner is being texted the message and a code. It goes out only if they approve it. Don't say it was sent.";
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
        serverInfo: { name: "jarvis", version: "1.1.0" },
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
