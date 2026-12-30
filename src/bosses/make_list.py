#!/usr/bin/env python3
# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""The list of the bosses' routines, made from the first line of each file N_name.inc in this folder:

	; BOSS 8 heavy_press top 3 segment ENGINE look body

BOSS number and name; top = the highest part that the boss uses (the frame scans the parts up to it in each step); segment = where
its code goes. "shakes 6" behind it: no part above 6 can ever be hit, so the frame looks for the shaking after a hit only in the parts 0 to 6. make_list.py OUT writes OUT/list.inc (the tables boss_acts and boss_tops for frame.s) and for each boss OUT/boss_N.s,
the file that is assembled. Nobody edits a list by hand. A boss without a file gets the routine that does nothing.
A line that cannot be read, a number given twice or no file at all stops it."""
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
BOSSES = 10		# 0 = none, 1 to 9
# The parts that the walls stop at any time: alive without the original's bit 8. All
# other parts of all bosses ignore the map, so nothing asks for them. Behind each part what its walls have to ask for in each step (walls.inc):
# BIT = it has bit 8 at times, BOX = it has more than one hit box, DIES = it is dead for a good part of the fight.
WALLED = {1: {0: "BIT BOX", 3: "BIT", 4: "BIT"}, 2: {0: "BIT BOX", 1: "DIES", 2: "DIES"}, 8: {3: ""}}
LINE = re.compile(r"; BOSS (\d+) (\w+) top (\d+) segment (\w+)(?: (.*))?$")


def read(folder=HERE):
	found = {}
	for path in sorted(folder.glob("[0-9]*_*.inc")):
		with open(path) as file:
			first = next((line.rstrip("\n") for line in file if line.startswith("; BOSS ")), "")
		match = LINE.match(first)
		if not match:
			sys.exit(f"{path}: no line '; BOSS n name top t segment s': {first!r}")
		number, name, top, segment = int(match[1]), match[2], int(match[3]), match[4]
		if not 1 <= number < BOSSES or not 0 <= top < 20:
			sys.exit(f"{path}: boss {number}, highest part {top}?")
		if not path.name.startswith(f"{number}_{name}."):
			sys.exit(f"{path}: the file's name and its first line ({number}_{name}) differ")
		if number in found:
			sys.exit(f"{path}: boss {number} is {found[number]['path'].name} already")
		more = match[5] or ""
		shakes = re.search(r"\bshakes (\d+)", more)
		shakes = int(shakes[1]) if shakes else top
		if shakes > top:
			sys.exit(f"{path}: part {shakes} shakes, but the highest part is {top}")
		found[number] = {"path": path, "name": name, "top": top, "shakes": shakes, "segment": segment, "more": more}
	if not found:
		sys.exit(f"{folder}: no boss file at all")
	return found


def walled():
	"""For walls.s: which parts of each boss look at the map, and which ones forget what they know of it when tiles have changed."""
	lines = ["; Made by src/bosses/make_list.py from its list WALLED. Not to be edited."]
	for table, name in (("boss_walled", "walled"), ("boss_voids", "voids")):
		lines += [f"{table}:"] + [f"\t.word .loword({f'{name}_{number}' if number in WALLED else 'walled_none'})" for number in range(BOSSES)]
	for number, parts in WALLED.items():
		lines += [f"walled_{number}:"] + [f"\tPART_WALLS {part}, {' | '.join(f'WALLS_{ask}' for ask in asks.split()) or 0}" for part, asks in parts.items()] + ["\trts", f"voids_{number}:"] + [f"\tPART_VOID {part}" for part in parts] + ["\trts"]
	return "\n".join(lines + ["walled_none:", "\trts"]) + "\n"


def main():
	out = Path(sys.argv[1])
	out.mkdir(parents=True, exist_ok=True)
	found = read()
	lines = ["; Made by src/bosses/make_list.py from the first lines of the boss files. Not to be edited."]
	lines += [f".import boss_{number}\t\t; {one['path'].name}" for number, one in sorted(found.items())]
	lines.append("boss_acts:")
	lines += [f"\t.word .loword({'boss_%d' % number if number in found else 'boss_none'})" for number in range(BOSSES)]
	lines.append("boss_tops:\t; 2 * the highest part")
	lines += [f"\t.word {2 * found[number]['top'] if number in found else 0}" for number in range(BOSSES)]
	lines.append("boss_shakes:\t; 2 * the highest part that can be hit")
	lines += [f"\t.word {2 * found[number]['shakes'] if number in found else 0}" for number in range(BOSSES)]
	(out / "list.inc").write_text("\n".join(lines) + "\n")
	(out / "walled.inc").write_text(walled())
	for number, one in found.items():
		(out / f"boss_{number}.s").write_text(f"; Made by src/bosses/make_list.py. Not to be edited.\n.include \"bosses.inc\"\n.include \"looks.inc\"\n.include \"names.inc\"\n.include \"{one['path'].name}\"\n")
	print(" ".join(f"boss_{number}" for number in sorted(found)))


if __name__ == "__main__":
	main()
