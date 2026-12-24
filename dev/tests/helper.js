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

async function main() {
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
