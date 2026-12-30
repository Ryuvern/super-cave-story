#!/usr/bin/env python3
# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""Makes rest_made.inc for rest.s from tools/resting/resting.json: for each type and state that may rest, how far Quote has to be.

Usage: make_rest.py <resting.json> <rest_made.inc>

One row of 12 bytes for each type and state:
	.word state		$FFFF = any
	.word flags		REST_ON_SCREEN: it may rest in the picture too (still, counts); REST_FULL: nothing of its record may change
				(still, turns); REST_STATE_RUNS: its state may change among the row's; $8000: the type's last row
	.word x, y		Quote matters to its routine while he is nearer than this in x and in y, half pixels. 0, 0: never
	.word contact_x, y	the same for the program's test of Quote against the object
The distances carry REST_MARGIN (the engine looks at an eighth of the resting objects in a step, and objects push Quote) and 1 for the
cut to whole pixels.

Rows that are left out, so that their objects never rest: those that something else wakes (`wakes`), that rest in some directions only,
that move with another object (but see lies_there), and those whose contact distance was not measured. A file of objects/ leaves its types out with a line
"; REST off" in its head: one whose states are not the original's has to.
"""
import json
import sys
from pathlib import Path

sys.dont_write_bytecode = True
import make_objects

MARGIN = 36			# 20: Quote's 2.5 pixels a step, eight steps between two looks; 16: the most that an object pushed him in one step
NEVER, ANY = 0x7FFF, 0xFFFF
ON_SCREEN, FULL, STATE_RUNS, LAST = 1, 2, 4, 0x8000
KINDS = 361


def lies_there(row):
	"""What the map lays out to be picked up, 86 and 87. It rests only looking right (the original's 2), and not where the background blows
	things away. The engine need not ask for either: the row is `still`, so rest_look compares the whole record of two steps, and there one that
	looks left has counted and one that is blown away has moved. A room's background stays the same, so nothing has to wake it, too."""
	return row["wakes"] == ["background_kind"] and row["kind"] == "still" and row.get("directions") == [2] and all(way != 2 and what == "it ends" for way, what in row.get("also_moves", []))


def rows_of(table, off=()):
	"""{type: [(state, flags, x, y, contact_x, contact_y)]}, in whole pixels."""
	found = {}
	for row in table["rows"]:
		why = ("its file says REST off" if row["type"] in off else None if lies_there(row) else "something else wakes it" if row["wakes"] else "only some directions rest" if row.get("directions")
			else "it moves with another object" if row.get("also_moves") else "its contact distance was not measured" if row["contact_x"] is None or row["contact_y"] is None else None)
		if why:
			continue
		flags = (ON_SCREEN if row["kind"] in ("still", "counts") and not row["follows"] else 0) | (FULL if row["kind"] in ("still", "turns") else 0) | (STATE_RUNS if "state" in row["changes"] else 0)
		if row["x"] == 0 and row["y"] == 0:
			near = (0, 0)
		else:
			near = tuple(NEVER if side is None else max(0, side + MARGIN + 1) for side in (row["x"], row["y"]))
		contact = (max(0, row["contact_x"] + MARGIN + 1), max(0, row["contact_y"] + MARGIN + 1))
		for state in (["any"] if row["states"] == "any" else row["states"]):
			found.setdefault(row["type"], []).append((ANY if state == "any" else int(state), flags, *near, *contact))
	return found


def main(source, target):
	"""Writes the table with an index by type before it."""
	off = set()
	for path in sorted(make_objects.OBJECTS.glob("*.inc")):
		head = make_objects.head(path)
		if head.get("REST") == ["off"] and "TYPES" in head:
			off.update(int(word) for word in head["TYPES"])
	found = rows_of(json.loads(Path(source).read_text()), off)
	lines = ["; Made by make_rest.py from tools/resting/resting.json. Not to be edited.", f"REST_MARGIN = {MARGIN}", "rest_index:"]
	at, body = 13, []			# 0 = the type has no row; the number of a row is odd (rest.s, ROWS)
	for kind in range(KINDS):
		rows = found.get(kind, [])
		lines.append(f"	.word {at if rows else 0}")
		for number, (state, flags, *sides) in enumerate(rows):
			if number == len(rows) - 1:
				flags |= LAST
			body.append(f"	.word {state}, {flags}, {', '.join(str(min(2 * side, NEVER)) for side in sides)}		; type {kind}")
		at += 12 * len(rows)
	lines += ["rest_rows:", "	.word 0, 0, $7FFF, $7FFF, 0, 0		; number 1: he is never far enough. Of an object that became another one while it rested", *body]
	text = "\n".join(lines) + "\n"
	path = Path(target)
	if not path.exists() or path.read_text() != text:
		new = path.with_name(path.name + ".new")
		new.write_text(text)
		new.replace(path)


if __name__ == "__main__":
	main(*sys.argv[1:3])
