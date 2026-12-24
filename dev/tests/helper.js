// Tries the Claude helper with a made-up editor: node dev/tests/helper.js
// It needs neither Godot nor the game. Every line has to say "ok".
"use strict";
const fs = require("fs");
const os = require("os");
const path = require("path");
const { spawn } = require("child_process");

const HELPER = path.join(__dirname, "../../claude_helper/server.js");
let failed = 0;

function check(what, good) {
  console.log((good ? "ok      " : "FAILED  ") + what);
  if (!good) failed++;
}

// `editor` gets the letterbox and the name of the ask once it is there.
async function change(editor) {
  const box = fs.mkdtempSync(path.join(os.tmpdir(), "scenario-box-helper-"));
  for (const n of ["asks", "answers"]) fs.mkdirSync(path.join(box, n));
  const beat = () => fs.writeFileSync(path.join(box, "state.json"), JSON.stringify({ open: true, at: Date.now() / 1000 }));
  beat();
  const helper = spawn(process.execPath, [HELPER, "change", '{"what": "a try"}'], { env: { ...process.env, SCENARIO_BOX_LETTERBOX: box } });
  let text = "";
  helper.stdout.on("data", (part) => { text += part; });
  const look = setInterval(() => {
    const name = fs.readdirSync(path.join(box, "asks")).find((n) => n.endsWith(".json"));
    if (!name) return;
    clearInterval(look);
    editor({ box, name, beat, take: () => fs.unlinkSync(path.join(box, "asks", name)),
      answer: () => fs.writeFileSync(path.join(box, "answers", name), JSON.stringify({ ok: true, text: "Done, as step 1." })) });
  }, 5);
  const code = await new Promise((done) => helper.on("close", done));
  clearInterval(look);
  const left = fs.readdirSync(path.join(box, "asks"));
  fs.rmSync(box, { recursive: true });
  return { code, text, left };
}

// An app that speaks MCP, with a made-up editor and a made-up battle. A wait may not hold up the rest.
async function battle() {
  const make = (state, list) => {
    const box = fs.mkdtempSync(path.join(os.tmpdir(), "scenario-box-helper-"));
    for (const n of ["asks", "answers"]) fs.mkdirSync(path.join(box, n));
    fs.writeFileSync(path.join(box, "state.json"), JSON.stringify({ open: true, at: Date.now() / 1000, ...state }));
    fs.copyFileSync(path.join(__dirname, "../../scenario_box/assistant", list), path.join(box, list));
    return box;
  };
  const editor = make({}, "tools.json");
  const field = make({ battle: true }, "battle_tools.json");
  const waits = [];
  const look = setInterval(() => {
    for (const box of [editor, field])
      for (const name of fs.readdirSync(path.join(box, "asks")).filter((n) => n.endsWith(".json"))) {
        const ask = JSON.parse(fs.readFileSync(path.join(box, "asks", name), "utf8"));
        fs.unlinkSync(path.join(box, "asks", name));
        const answer = () => fs.writeFileSync(path.join(box, "answers", name), JSON.stringify({ ok: true, text: `${ask.tool} in the ${box === field ? "battle" : "editor"}` }));
        if (ask.tool === "battle_wait") waits.push(answer);
        else answer();
      }
  }, 5);
  const run = (env, ...words) => {
    const helper = spawn(process.execPath, [HELPER, ...words], { env: { ...process.env, SCENARIO_BOX_LETTERBOX: editor, SCENARIO_BOX_COMMANDER: field, ...env } });
    const got = [];
    helper.stdout.on("data", (part) => { for (const l of String(part).split("\n")) if (l) got.push(JSON.parse(l)); });
    const call = (id, method, params) => helper.stdin.write(JSON.stringify({ jsonrpc: "2.0", id, method, params }) + "\n");
    const has = async (id) => { for (let i = 0; i < 300 && !got.some((m) => m.id === id); i++) await new Promise((d) => setTimeout(d, 10)); return got.find((m) => m.id === id); };
    return { helper, got, call, has };
  };
  const both = run({});
  both.call(1, "tools/list", {});
  const names = (await both.has(1)).result.tools.map((t) => t.name);
  check("the tools of the editor and of the battle", names.includes("change") && names.includes("battle_wait") && new Set(names).size === names.length);
  both.call(2, "tools/call", { name: "battle_wait", arguments: { seconds: 30 } });
  both.call(3, "tools/call", { name: "battle_look", arguments: {} });
  both.call(4, "tools/call", { name: "look", arguments: {} });
  check("each goes to its own folder", (await both.has(3)).result.content[0].text === "battle_look in the battle" && (await both.has(4)).result.content[0].text === "look in the editor");
  check("while the wait still waits", !both.got.some((m) => m.id === 2) && waits.length === 1);
  waits[0]();
  check("until there is news", (await both.has(2)).result.content[0].text === "battle_wait in the battle");
  both.helper.stdin.end();
  const few = run({}, "--battle");
  few.call(1, "tools/list", {});
  check("only the tools for a battle, if asked for", (await few.has(1)).result.tools.every((t) => t.name.startsWith("battle_")));
  few.helper.stdin.end();
  fs.unlinkSync(path.join(field, "state.json"));
  const over = run({});
  over.call(1, "tools/call", { name: "battle_look", arguments: {} });
  const off = (await over.has(1)).result || {};
  check("no battle, and it says so", off.isError === true && off.content[0].text.includes("No battle is listening"));
  over.helper.stdin.end();
  clearInterval(look);
  for (const box of [editor, field]) fs.rmSync(box, { recursive: true });
}

// The Box of today lays out asks.txt. The helper adds a line and makes no file of its own.
async function lines() {
  const box = fs.mkdtempSync(path.join(os.tmpdir(), "scenario-box-helper-"));
  for (const n of ["asks", "answers"]) fs.mkdirSync(path.join(box, n));
  fs.writeFileSync(path.join(box, "asks.txt"), "");
  fs.writeFileSync(path.join(box, "state.json"), JSON.stringify({ open: true, at: Date.now() / 1000 }));
  const run = async (what) => {
    const helper = spawn(process.execPath, [HELPER, "change", JSON.stringify({ what })], { env: { ...process.env, SCENARIO_BOX_LETTERBOX: box } });
    let text = "";
    helper.stdout.on("data", (part) => { text += part; });
    await new Promise((done) => helper.on("close", done));
    return text;
  };
  let made = 0;
  const look = setInterval(() => {
    made += fs.readdirSync(path.join(box, "asks")).length;
    for (const line of fs.readFileSync(path.join(box, "asks.txt"), "utf8").split("\n").slice(0, -1)) {
      const ask = JSON.parse(line);
      if (ask.until > Date.now() / 1000) fs.writeFileSync(path.join(box, "answers", ask.name), JSON.stringify({ ok: true, text: `Got ${ask.with.what}.` }));
    }
  }, 5);
  const got = await Promise.all([run("ä\nb"), run("two")]);
  clearInterval(look);
  check("two asks at once, each as a line of its own", got[0].includes("Got ä\nb.") && got[1].includes("Got two."));
  check("without a new file, which the game might not see", made === 0);
  fs.unlinkSync(path.join(box, "state.json"));
  fs.rmSync(box, { recursive: true });
}

async function main() {
  await battle();
  await lines();
  const [gap, gone, off] = await Promise.all([
    // On Windows the old state.json goes before the new one takes its name.
    change((e) => {
      e.take();
      fs.unlinkSync(path.join(e.box, "state.json"));
      setTimeout(e.beat, 100);
      setTimeout(e.answer, 300);
    }),
    // Turned off right after it had taken the ask.
    change((e) => {
      e.take();
      fs.unlinkSync(path.join(e.box, "state.json"));
    }),
    change((e) => fs.unlinkSync(path.join(e.box, "state.json"))),
  ]);
  check("a moment without state.json isn't the end", gap.code === 0 && gap.text.includes("Done, as step 1."));
  check("a change that was taken isn't called undone", gone.code === 1 && gone.text.includes("may have been made"));
  check("an ask that nobody took is taken back", off.code === 1 && off.text.includes("isn't listening") && off.left.length === 0);
  process.exitCode = failed ? 1 : 0;
}

main();
