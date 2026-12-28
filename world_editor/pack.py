"""Makes the downloads of the World Editor for Windows, Mac and Linux in build/. Needs Python 3 and Godot 4.7.1.

    python3 world_editor/pack.py <Godot> [windows|mac|linux ...] [--with-mod]

Each has the program, the page "How to" with its pictures (python3 dev/world_editor.py --how-to makes them anew) and the
Claude helper. With --with-mod the mod for Defilade lies beside it, for somebody who tries both together.

Godot's own ready-made programs (its export templates) are fetched once, from its page on GitHub, and kept in
build/godot-templates. Only the three files that are needed are read out of the large download.
"""
import base64
import hashlib
import importlib.util
import io
import json
import os
import re
import shutil
import subprocess
import sys
import urllib.request
import zipfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
BUILD = ROOT / "build"
GODOT = "4.7.1"
NAME = "Scenario Box World Editor"
TEMPLATES = f"https://github.com/godotengine/godot/releases/download/{GODOT}-stable/Godot_v{GODOT}-stable_export_templates.tpz"
NOT_IN_IT = ["pack.py", "tries.gd", "Read me first.txt", "how_to", ".godot"]
SYSTEMS = {
    "windows": {
        "template": "windows_release_x86_64.exe",
        "sha256": "76269a403bb832599edeee4432a5b7a7e88c018eb5c9c798dfd8289359b0ec07",
        "platform": "Windows Desktop",
        "file": f"{NAME}.exe",
        "options": {"binary_format/embed_pck": True, "application/modify_resources": True, "application/product_name": NAME, "application/file_description": NAME, "application/company_name": "NotInTheBand"},
        "start": f'start "{NAME}.exe".',
        "warning": """  Windows may say that it protected your PC, because this program isn't signed.
  "More info", then "Run anyway" starts it.
""",
    },
    "mac": {
        "template": "macos.zip",
        "sha256": "f9de131f5ed0210924b9b156aea43b1e20fd720dd97690e151081a65c0937a3e",
        "platform": "macOS",
        "file": f"{NAME}.zip",
        "options": {"binary_format/architecture": "universal", "application/bundle_identifier": "io.github.notintheband.scenario-box-world-editor", "codesign/codesign": 1,
                    "notarization/notarization": 0, "export/distribution_type": 1},
        "start": f'open "{NAME}".',
        "warning": """  macOS will refuse at first, because this program isn't signed by a developer known to Apple.
  Open System Settings, Privacy & Security, and press "Open Anyway" at the bottom.
  Nobody has tried it on a Mac yet.
""",
    },
    "linux": {
        "template": "linux_release.x86_64",
        "sha256": "2cb27aee3f7fdf763d0ae16972f6975606959a071f4cd33f6ef1429eb8385049",
        "platform": "Linux",
        "file": "scenario-box-world-editor.x86_64",
        "options": {"binary_format/architecture": "x86_64"},
        "start": "start scenario-box-world-editor.x86_64.",
        "warning": "",
    },
}


class Remote(io.RawIOBase):
    """A file on a server, of which only the parts that are asked for are fetched."""

    def __init__(self, url: str) -> None:
        self.url = url
        self.at = 0
        with urllib.request.urlopen(urllib.request.Request(url, headers={"Range": "bytes=0-0"})) as answer:
            self.size = int(answer.headers["Content-Range"].split("/")[1])

    def readable(self) -> bool:
        return True

    def seekable(self) -> bool:
        return True

    def tell(self) -> int:
        return self.at

    def seek(self, by: int, whence: int = 0) -> int:
        self.at = by + (0, self.at, self.size)[whence]
        return self.at

    def readinto(self, into) -> int:
        count = min(len(into), self.size - self.at)
        if count <= 0:
            return 0
        with urllib.request.urlopen(urllib.request.Request(self.url, headers={"Range": f"bytes={self.at}-{self.at + count - 1}"})) as answer:
            data = answer.read()
        into[: len(data)] = data
        self.at += len(data)
        return len(data)


def template(system: dict) -> Path:
    to = BUILD / "godot-templates" / GODOT / system["template"]
    if not to.exists():
        to.parent.mkdir(parents=True, exist_ok=True)
        print("Fetching", to.name)
        part = to.with_name(to.name + ".part")
        with zipfile.ZipFile(io.BufferedReader(Remote(TEMPLATES), 4 * 1024 * 1024)) as z, z.open("templates/" + to.name) as from_, part.open("wb") as f:
            shutil.copyfileobj(from_, f, 4 * 1024 * 1024)
        part.replace(to)
    found = hashlib.sha256(to.read_bytes()).hexdigest()
    if found != system["sha256"]:
        sys.exit(f"{to} isn't the file that was checked for this. Its SHA-256 is {found}.")
    return to


def shown(value) -> str:
    return json.dumps(value)


def presets(systems: dict, version: str) -> str:
    out = []
    for i, (name, system) in enumerate(systems.items()):
        options = {"custom_template/release": str(template(system)), **system["options"]}
        if name == "windows":
            options.update({"application/file_version": version + ".0", "application/product_version": version + ".0"})
        if name == "mac":
            options.update({"application/short_version": version, "application/version": version})
        # Scripts stay text (0), because the parts of the mod are compiled from text, like in the game.
        out.append(f"""[preset.{i}]
name="{name}"
platform="{system['platform']}"
runnable=true
export_filter="all_resources"
include_filter="*.json,*.md,*.qoa,*/LICENSE"
exclude_filter=""
script_export_mode=0

[preset.{i}.options]
""" + "\n".join(f"{k}={shown(v)}" for k, v in options.items()) + "\n")
    return "\n".join(out)


def project(systems: dict, version: str) -> Path:
    """A copy of the program with the mod inside, so that nothing is written into the repository."""
    to = BUILD / "world-editor"
    shutil.rmtree(to, ignore_errors=True)
    shutil.copytree(HERE, to, ignore=shutil.ignore_patterns(*NOT_IN_IT, "*.uid", "*.import", "__pycache__"))
    shutil.copytree(ROOT / "scenario_box", to / "scenario_box", ignore=shutil.ignore_patterns("*.uid", "*.import", ".godot"))
    # Pictures go in as they are, because the mod reads the files themselves. Godot would put only its own version of them in.
    for picture in (to / "scenario_box").rglob("*.png"):
        picture.with_name(picture.name + ".import").write_text('[remap]\n\nimporter="keep"\n', encoding="utf-8")
    # Without this Godot turns sounds into something of its own, and the editor doesn't find the files that it copies for makers.
    for sound in [f for f in (to / "scenario_box").rglob("*") if f.suffix in {".ogg", ".mp3", ".wav"}]:
        sound.with_name(sound.name + ".import").write_text('[remap]\n\nimporter="keep"\n', encoding="utf-8")
    settings = to / "project.godot"
    settings.write_text(settings.read_text(encoding="utf-8").replace("[application]\n", f'[application]\nconfig/version="{version}"\n', 1), encoding="utf-8")
    (to / "export_presets.cfg").write_text(presets(systems, version), encoding="utf-8")
    return to


def run(godot: str, *what: str) -> None:
    done = subprocess.run([godot, "--headless", "--no-header", *what], capture_output=True, text=True)
    if done.returncode != 0:
        sys.exit(done.stdout + done.stderr)


def add(z: zipfile.ZipFile, name: str, data: bytes, mode: int) -> None:
    info = zipfile.ZipInfo(name, (2026, 1, 1, 0, 0, 0))
    info.compress_type = zipfile.ZIP_DEFLATED
    info.external_attr = mode << 16
    info.create_system = 3
    z.writestr(info, data)


def part_of_repository(folder: str):
    """A pack.py from another folder of this repository."""
    spec = importlib.util.spec_from_file_location("pack_" + (folder or "all"), ROOT / folder / "pack.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def how_to(version: str, with_mod: bool) -> bytes:
    """The page with its pictures inside, so that it is one file."""
    text = (HERE / "how_to/how-to.html").read_text(encoding="utf-8")
    text = text.replace("{version}", version).replace("{mod}", f" It lies in this folder: scenario-box-{version}.zip. Add it with your mod manager, or unpack it into Defilade's mods folder." if with_mod else "")
    return re.sub(r'src="([\w-]+\.jpg)"', lambda m: 'src="data:image/jpeg;base64,%s"' % base64.b64encode((HERE / "how_to" / m[1]).read_bytes()).decode(), text).encode("utf-8")


def beside(version: str, with_mod: bool) -> dict:
    """What lies beside the program: {name: bytes}."""
    out = {"How to.html": how_to(version, with_mod)}
    with zipfile.ZipFile(part_of_repository("claude_helper").make(BUILD)) as z:
        out["Claude helper.mcpb"] = z.read("scenario-box.mcpb")
    with zipfile.ZipFile(io.BytesIO(out["Claude helper.mcpb"])) as z:
        for name in z.namelist():
            out["Claude helper (folder)/" + name] = z.read(name)
    if with_mod:
        found, files = part_of_repository("").the_mod()
        mod = io.BytesIO()
        with zipfile.ZipFile(mod, "w") as z:
            for name in sorted(files):
                add(z, name, files[name], 0o100644)
        out[f"scenario-box-{found}.zip"] = mod.getvalue()
    return out


def pack(name: str, system: dict, made: Path, version: str, godot_licence: str, more: dict) -> Path:
    to = BUILD / f"scenario-box-world-editor-{version}-{name}.zip"
    text = (HERE / "Read me first.txt").read_text(encoding="utf-8").format(version=version, start=system["start"], warning=system["warning"])
    line = "\r\n" if name == "windows" else "\n"
    with zipfile.ZipFile(to, "w") as z:
        for path in sorted(made.iterdir()):
            if name == "mac":
                with zipfile.ZipFile(path) as app:
                    for part in app.infolist():
                        if not part.is_dir():
                            add(z, f"{NAME}/{part.filename}", app.read(part), part.external_attr >> 16 or 0o100644)
            else:
                add(z, f"{NAME}/{path.name}", path.read_bytes(), 0o100644 if path.suffix == ".pck" else 0o100755)
        for file, content in {"Read me first.txt": text, "LICENSE.txt": (ROOT / "LICENSE").read_text(encoding="utf-8"), "GODOT-LICENSE.txt": godot_licence}.items():
            add(z, f"{NAME}/{file}", content.replace("\n", line).encode("utf-8"), 0o100644)
        for file, data in more.items():
            add(z, f"{NAME}/{file}", data, 0o100644)
    return to


def licence_of_godot(godot: str, to: Path) -> str:
    """Godot's own licence and those of what is in it, as Godot itself lists them."""
    script = to / "licence.gd"
    script.write_text("""extends SceneTree
func _init() -> void:
	var out := "Godot Engine (https://godotengine.org)\\n\\n" + Engine.get_license_text() + "\\n\\nWHAT IS IN IT\\n"
	for part in Engine.get_copyright_info():
		out += "\\n%s\\n" % part.name
		for one in part.parts:
			out += "  (c) %s\\n  License: %s\\n" % ["\\n  (c) ".join(one.copyright), one.license]
	var all := Engine.get_license_info()
	for one in all:
		out += "\\n\\n--- %s ---\\n\\n%s\\n" % [one, all[one]]
	var f := FileAccess.open("res://licence.txt", FileAccess.WRITE)
	f.store_string(out)
	f.close()
	quit()
""", encoding="utf-8")
    run(godot, "--path", str(to), "--script", "res://licence.gd")
    text = (to / "licence.txt").read_text(encoding="utf-8")
    script.unlink()
    (to / "licence.txt").unlink()
    return text


def main() -> None:
    with_mod = "--with-mod" in sys.argv
    if with_mod:
        sys.argv.remove("--with-mod")
    if len(sys.argv) < 2 or not set(sys.argv[2:]) <= set(SYSTEMS):
        sys.exit(__doc__)
    godot = shutil.which(sys.argv[1]) or sys.exit(f"There is no {sys.argv[1]}.")
    godot = os.path.abspath(godot)
    there = subprocess.run([godot, "--version"], capture_output=True, text=True).stdout.strip()
    if not re.match(re.escape(GODOT) + r"\.stable\b", there):
        sys.exit(f"This needs Godot {GODOT}, not {there}.")
    version = json.loads((ROOT / "scenario_box/mod.json").read_text(encoding="utf-8"))["version"]
    systems = {n: SYSTEMS[n] for n in sys.argv[2:] or SYSTEMS}
    BUILD.mkdir(exist_ok=True)
    to = project(systems, version)
    licence = licence_of_godot(godot, to)
    run(godot, "--path", str(to), "--import")
    more = beside(version, with_mod)
    for name, system in systems.items():
        made = BUILD / "world-editor-made" / name
        shutil.rmtree(made, ignore_errors=True)
        made.mkdir(parents=True)
        run(godot, "--path", str(to), "--export-release", name, str(made / system["file"]))
        if not (made / system["file"]).exists():
            sys.exit(f"Godot made no program for {name}.")
        print(pack(name, system, made, version, licence, more))


if __name__ == "__main__":
    main()
