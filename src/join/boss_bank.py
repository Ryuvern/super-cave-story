#!/usr/bin/env python3
# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""The bosses' code in a bank of its own: boss_bank.py FOLDER OUT ENGINE

The engine's bank does not hold the engine, the weapons and nine bosses. This copies src/bosses to OUT and changes the copy: the frame, the
contact, the walls and every boss go into the segment BOSSES, and their calls of the engine through its far entries (gates.inc, walk.inc). A routine
of the weapons is called by own_name instead of far_name: that one leaves the window alone, which shows the boss's parts and not the records.
What a room without a boss runs of them stays in the engine's bank: boss_gates.s here. A call that is not known stops the build."""
import re
import shutil
import sys
from pathlib import Path

ENTRIES = {"step_boss": "boss_step_here", "boss_after": "boss_after_here"}	# NEAR for the engine's step: boss_gates.s has these names now
CALL = re.compile(r"^(?P<head>[^;\n]*?)\b(?P<what>jsr|jmp|bra|brl|b[a-z]{2})[ \t]+(?P<name>[a-z_]\w*)\b(?P<rest>[^\n]*)$", re.M)


def main():
	source, out = Path(sys.argv[1]), Path(sys.argv[2])
	shutil.rmtree(out, ignore_errors=True)
	shutil.copytree(source, out, ignore=shutil.ignore_patterns("__pycache__"))
	files = [out / f"{name}.s" for name in ("frame", "contact", "walls")] + sorted(out.glob("*.inc"))
	texts = {path: path.read_text() for path in files}
	all_of_it = "\n".join(texts.values())
	own = set(re.findall(r"^([a-z_]\w*):", all_of_it, re.M)) | set(re.findall(r"^\s*\.local\s+(.+)$", all_of_it, re.M))
	engine = Path(sys.argv[3])
	gates = set(re.findall(r"^GATE\w* (\w+)", (engine / "gates.inc").read_text(), re.M)) | {"place_player", "solid_soft"}
	parts = set(re.findall(r"^GATE_PART (\w+)", (engine / "gates.inc").read_text(), re.M))
	used, strange, moved = set(), [], 0

	def entry(name):
		used.add(("own_" if name in parts else "far_") + name)
		return ("own_" if name in parts else "far_") + name
	for path, text in texts.items():
		def call(match):
			name = match["name"]
			if name in own or name not in gates:
				return match[0]
			if match["what"] == "jsr":
				return f"{match['head']}jsl {entry(name)}{match['rest']}"
			if match["what"] == "jmp" and match["head"].strip() in ("", ":"):
				return f"{match['head']}jsl {entry(name)}{match['rest']}\n\trts"
			strange.append(f"{path.name}: {match[0].strip()}")
			return match[0]
		text = CALL.sub(call, text)
		for line in text.splitlines():
			match = re.match(r"[^;]*\bjsr[ \t]+([a-z_]\w*)", line)
			if match and match[1] not in own:
				strange.append(f"{path.name}: {line.strip()}: neither the bosses' own nor a gate of the engine")
		for old, new in ENTRIES.items():
			text = re.sub(rf"\b{old}\b", new, text)
		text, found = re.subn(r'^\.segment "ENGINE"$', '.segment "BOSSES"', text, flags=re.M)
		moved += found
		if re.search(r'^\.segment "ENGINE"', text, re.M):
			strange.append(f"{path.name}: a segment ENGINE is left")
		texts[path] = text
	if strange or not used or moved < 4:
		sys.exit("\n".join([f"boss_bank.py: {moved} segments moved, {len(used)} routines of the engine called", *strange]))
	for path, text in texts.items():
		path.write_text(text)
	(out / "far.inc").write_text("; Made by src/join/boss_bank.py: the engine's far entries that the bosses call\n" + "".join(f".import {name} : far\n" for name in sorted(used)))
	bosses = out / "bosses.inc"
	bosses.write_text(bosses.read_text() + '\n.include "far.inc"\n')


if __name__ == "__main__":
	main()
