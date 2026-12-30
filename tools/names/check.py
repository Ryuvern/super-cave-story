#!/usr/bin/env python3
# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Which names did a linked program take from names.lib, the empty routines and variables of tools/names/empty.py?

	check.py --map FILE.map		FILE.map = the map file of ld65. src/join/build.sh calls it for the game

It prints the names in these groups:

	old names, handed on to the new one (INSTEAD_OF ..., same)
	numbers in an include file, whose address is handed over
	empty: no part gives this name
	EMPTY although the sources have it: the file is missing in the link, or does not export the name

Exit code 1 when there is one of the last group: the program would do nothing there, without a word. 2 when FILE is no map. The table is
src/names.inc; what the parts have comes from the text of their files, with the macros expanded (reader.py, parts.py)."""
import argparse, re, sys
from collections import defaultdict
from pathlib import Path
from reader import ROOT, Part, cut_comment, split_list
from parts import PARTS, files_of, folder_of, search_of

TABLE = ROOT / "src/names.inc"
VARIABLES = {"CHIP", "CART"}


class Row:
	"""A line of the table: NAME_OF or INSTEAD_OF. The columns are explained at the head of names.inc."""
	def __init__(self, kind, items, note):
		self.kind, self.note = kind, note
		items = items + [""] * (6 - len(items))
		self.name = items[0]
		if kind == "NAME":
			self.how, self.owner, self.more, self.size = items[1], items[2].strip('"'), items[4], items[5]
			if self.how == "CART":
				self.size = "far"
			self.bytes = int(self.more) if self.how in VARIABLES and self.more else 2
		else:
			self.new, self.same = items[1], items[3] == "same"


def read_table(path):
	rows = []
	for line in path.read_text().splitlines():
		m = re.match(r"(NAME|INSTEAD)_OF\b\s*(.*)$", cut_comment(line))
		if m:
			rows.append(Row(m.group(1), split_list(m.group(2)), line[len(cut_comment(line)):].lstrip("; \t")))
	return rows


class Check:
	"""The table, and the names in the files of the parts. folders = {part: its folder, or None}"""
	def __init__(self, folders, table):
		rows = read_table(table)
		self.names = {r.name: r for r in rows if r.kind == "NAME"}
		self.instead = {r.name: r for r in rows if r.kind == "INSTEAD"}
		self.parts = {n: Part(n, files_of(f), search_of(n, folders), PARTS[n].variants) for n, f in folders.items() if f}

	def owner_there(self, row):
		"""How the owner has this name: "given" to the linker, a "number" in its include file, or None."""
		p = self.parts.get(row.owner)
		x = p and p.names.get(row.name)
		if not x or not x.kind:
			return None
		return "given" if x.exported else "number" if x.shared and x.kind == "number" else None

	def group(self, name):
		"""What it means that a program has this name from names.lib."""
		if name in self.instead:
			return "old names, handed on to the new one"
		if name in self.names and self.owner_there(self.names[name]) == "number":
			return "numbers in an include file, whose address is handed over"
		has = [p.names[name] for p in self.parts.values() if name in p.names]
		if any(x.exported or x.files for x in has):		# files: a label of a file that includes names.inc needs no .export of its own
			return "EMPTY although the sources have it: the file is missing in the link, or does not export the name"
		return "empty: no part gives this name"


def main():
	a = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
	a.add_argument("--map", type=Path, required=True, metavar="FILE.map")
	o = a.parse_args()
	if not o.map.exists():
		print("No such file: %s. The linker writes none when a program does not link" % o.map)
		return 2
	text = o.map.read_text(errors="replace")
	if "Modules list" not in text:		# an empty file would look like a game that needs no empty routine
		print("%s is no map file of the linker" % o.map)
		return 2
	c = Check({n: folder_of(n) for n in PARTS}, TABLE)
	groups = defaultdict(list)
	for name in sorted(set(re.findall(r"names\.lib\((\w+)\.o\)", text))):
		groups[c.group(name)].append(name)
	for g, l in sorted(groups.items()):
		print("%s (%d): %s" % (g, len(l), " ".join(l)))
	if not groups:
		print("nothing of names.lib in this program")
	return 1 if any(g.startswith("EMPTY") for g in groups) else 0


if __name__ == "__main__":
	sys.exit(main())
