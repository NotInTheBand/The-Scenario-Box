#!/usr/bin/env node
// Hands an assistant's tool calls to the editor of The Scenario Box and brings back the answers (MCP over stdio).
// It only writes asks into the editor's letterbox folder and reads answers from it. It opens no connection, starts no
// program, and needs nothing but Node 18. docs/assistant.md in the repository describes the letterbox.
// This is a download of its own. The mod works without it and never starts it.
//
//   node server.js                         for an app that speaks MCP
//   node server.js look                    one ask by hand
//   node server.js change '{"what": ...}'  the same with fields; "-" reads them from standard input
"use strict";
const fs = require("fs");
const os = require("os");
const path = require("path");

const GAME = "5246700";
const MODERN = ["2026-07-28"];
const OLDER = ["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"];
const PATIENCE = 60000;         // a dry run or a maker who is drawing takes a while
const STALE = 12;               // seconds without a sign of life from the editor
const GAP = 3000;               // state.json is away for a moment each time the editor writes it anew
const OFF = "The editor isn't listening. Ask your person to open their mission in The Scenario Box (Scenarios, Build your own), press \"Claude\" at the top and turn it on. Then try again.";
const TAKEN = "The editor took this, but no answer came. A change may have been made, so look first, before you send it again.";

// --- The letterbox

function places() {
  const inside = path.join("Godot", "app_userdata", "Defilade", "scenario_box", "assistant");
  const home = os.homedir();
  const out = [process.env.SCENARIO_BOX_LETTERBOX, __dirname];
  if (process.env.APPDATA) out.push(path.join(process.env.APPDATA, inside));
  out.push(path.join(home, "Library", "Application Support", inside), path.join(home, ".local", "share", inside));
  for (const steam of [".local/share/Steam", ".steam/steam", ".var/app/com.valvesoftware.Steam/.local/share/Steam"])
    out.push(path.join(home, steam, "steamapps/compatdata", GAME, "pfx/drive_c/users/steamuser/AppData/Roaming", inside));
  // The World Editor on a PC without Defilade.
  const alone = path.join("Scenario Box World Editor", "scenario_box", "assistant");
  if (process.env.APPDATA) out.push(path.join(process.env.APPDATA, alone));
  out.push(path.join(home, "Library", "Application Support", alone), path.join(home, ".local", "share", alone));
  return out.filter(Boolean);
}

function state(folder) {
  try {
    const s = JSON.parse(fs.readFileSync(path.join(folder, "state.json"), "utf8"));
    return s.open === true && Math.abs(Date.now() / 1000 - s.at) < STALE ? s : null;
  } catch {
    return null;
  }
}

const letterbox = () => places().find(state);
const sleep = (ms) => new Promise((done) => setTimeout(done, ms));

let count = 0;
async function ask(tool, fields) {
  let folder = letterbox();
  for (let i = 0; !folder && i < 5; i++) {
    await sleep(50);
    folder = letterbox();
  }
  if (!folder) return { ok: false, text: OFF };
  const name = `${Date.now()}-${process.pid}-${++count}.json`;
  const to = path.join(folder, "asks", name);
  const answer = path.join(folder, "answers", name);
  fs.writeFileSync(to + ".part", JSON.stringify({ tool, with: fields || {} }));
  fs.renameSync(to + ".part", to);
  const until = Date.now() + PATIENCE;
  let seen = Date.now();
  while (Date.now() < until) {
    await sleep(40);
    if (fs.existsSync(answer)) {
      let text;
      try { text = fs.readFileSync(answer, "utf8"); } catch { continue; /* held by another program for a moment */ }
      try { fs.unlinkSync(answer); } catch { /* the editor clears it away */ }
      const got = JSON.parse(text);
      if (got.picture) {
        // Only the editor's own pictures, whatever the answer says. Under Proton the path isn't one of this system.
        got.file = path.join(folder, "pictures", path.basename(String(got.picture).replace(/\\/g, "/")));
      }
      return got;
    }
    if (state(folder)) seen = Date.now();
    else if (Date.now() - seen > GAP) break;
  }
  try { fs.unlinkSync(to); } catch { return { ok: false, text: TAKEN }; }
  return { ok: false, text: state(folder) ? "The editor didn't answer in time, and nothing was changed. Try again in a moment." : OFF };
}

// --- MCP

function about() {
  // The editor's own list is the newer one when the mod was updated and this program wasn't.
  for (const folder of [letterbox(), __dirname]) {
    try {
      if (folder) return JSON.parse(fs.readFileSync(path.join(folder, "tools.json"), "utf8"));
    } catch { /* the next one */ }
  }
  return { version: "0", instructions: "", tools: [] };
}

const me = () => ({ name: "scenario-box", title: "The Scenario Box", version: about().version });

function whole(result, cached) {
  Object.assign(result, { resultType: "complete", _meta: { "io.modelcontextprotocol/serverInfo": me() } });
  return cached ? Object.assign(result, { ttlMs: 60000, cacheScope: "private" }) : result;
}

async function reply(method, params) {
  const wants = params._meta && params._meta["io.modelcontextprotocol/protocolVersion"];
  if (wants && !MODERN.includes(wants))
    throw { code: -32022, message: "Unsupported protocol version", data: { supported: MODERN, requested: wants } };
  switch (method) {
    case "server/discover":
      return whole({ supportedVersions: MODERN, capabilities: { tools: {} }, instructions: about().instructions }, true);
    case "initialize":
      return {
        protocolVersion: OLDER.includes(params.protocolVersion) ? params.protocolVersion : OLDER[0],
        capabilities: { tools: {} }, serverInfo: me(), instructions: about().instructions,
      };
    case "ping":
      return {};
    case "tools/list":
      return whole({ tools: about().tools }, true);
    case "tools/call": {
      if (!about().tools.some((t) => t.name === params.name)) throw { code: -32602, message: `Unknown tool: ${params.name}` };
      const got = await ask(params.name, params.arguments);
      const content = [{ type: "text", text: String(got.text || "") }];
      if (got.file) {
        try {
          content.unshift({ type: "image", data: fs.readFileSync(got.file).toString("base64"), mimeType: "image/png" });
        } catch {
          return whole({ content: [{ type: "text", text: "The picture couldn't be read. Use look and ground instead." }], isError: true });
        }
      }
      return whole({ content, isError: got.ok !== true });
    }
  }
  throw { code: -32601, message: `Unknown method: ${method}` };
}

const send = (message) => process.stdout.write(JSON.stringify({ jsonrpc: "2.0", ...message }) + "\n");

async function hear(line) {
  let message;
  try {
    message = JSON.parse(line);
  } catch {
    return send({ id: null, error: { code: -32700, message: "Parse error" } });
  }
  if (!message || message.id === undefined || typeof message.method !== "string") return;      // a notification
  try {
    send({ id: message.id, result: await reply(message.method, message.params || {}) });
  } catch (e) {
    send({ id: message.id, error: { code: e.code || -32603, message: String(e.message || e), ...(e.data ? { data: e.data } : {}) } });
  }
}

function listen() {
  let rest = "";
  let last = Promise.resolve();
  process.stdin.setEncoding("utf8");
  process.stdin.on("data", (part) => {
    const lines = (rest + part).split("\n");
    rest = lines.pop();
    // One after the other: the editor does one thing at a time.
    for (const line of lines) if (line.trim()) last = last.then(() => hear(line));
  });
  process.stdin.on("end", () => last.then(() => process.exit(0)));
}

async function byHand(tool, text) {
  let fields = {};
  try {
    fields = text ? JSON.parse(text === "-" ? fs.readFileSync(0, "utf8") : text) : {};
  } catch (e) {
    console.error(`The fields aren't valid JSON: ${e.message}`);
    process.exit(2);
  }
  const got = await ask(tool, fields);
  console.log(got.text + (got.file ? `\nPicture: ${got.file}` : ""));
  process.exitCode = got.ok ? 0 : 1;
}

if (process.argv.length > 2) byHand(process.argv[2], process.argv[3]);
else listen();
