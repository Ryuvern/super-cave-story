#!/usr/bin/env python3
# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Writes a readable listing of a routine of the original program to build/original/listing/.

	listing.py 64                 object type 64
	listing.py BAT_BLUE           the same by NXEngine's name
	listing.py boss 3  shot 4  effect 2
	listing.py 0x4187F0           the routine that contains this address
	listing.py objects | bosses | shots | effects | engine | all
"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import names
from catalog import Catalog
from lift import constant, is_local
from program import OUTPUT
from structure import Writer


def routine_text(catalog, start, title):
	lifted, renderer = catalog.lift(start)
	covered = {base + 4 * n for base, _, rectangles in lifted.tables for n in range(4 * len(rectangles))}
	for block in lifted.order:
		block.statements = [s for s in block.statements
			if not (s.kind == "store" and is_local(s.target) and s.target[1] in covered and constant(s.value) is not None)
			and not (s.kind == "copy" and is_local(s.target) and s.target[1] in covered)]
	lines = ["routine 0x%06X-0x%06X  %s" % (start, lifted.routine.instructions[-1].address, title)]
	if lifted.raw:
		lines.append("NOT UNDERSTOOD: %d instructions, shown as 'machine: ...'" % len(lifted.raw))
	for base, name, rectangles in lifted.tables:
		lines.append("%s (left, top, right, bottom):" % name)
		for position, rectangle in enumerate(rectangles):
			lines.append("    %2d: %s" % (position, "%d, %d, %d, %d" % rectangle))
	lines.append("")
	lines += Writer(lifted, renderer).text()
	return lines


def entry_text(catalog, entry):
	head = "0x%06X" % entry.routines[0] if entry.number is None else "%s %d" % (entry.kind, entry.number)
	lines = [("%s  %s" % (head, entry.title)).rstrip()] + entry.notes + [""]
	for position, start in enumerate(entry.routines):
		title = names.ROUTINE_TITLES.get(start, "") if position == 0 else "called by the one above"
		lines += routine_text(catalog, start, title) + [""]
	return "\n".join(lines)


def main(words):
	if not words or words[0] in ("-h", "--help"):
		print(__doc__)
		return
	catalog = Catalog()
	entries = catalog.find(words)
	folder = os.path.join(OUTPUT, "listing")
	os.makedirs(folder, exist_ok=True)
	for entry in entries:
		path = os.path.join(folder, entry.file_name())
		with open(path, "w") as file:
			file.write(entry_text(catalog, entry))
		if len(entries) < 20:
			print(path)
	if len(entries) >= 20:
		print("%d listings in %s" % (len(entries), folder))


if __name__ == "__main__":
	main(sys.argv[1:])
