#!/usr/bin/env python3
# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""Makes the lists of the objects' routines from the first lines of the files in objects/, so that nobody edits a list by hand.

Usage: make_objects.py <folder for what it makes>		make_kinds.py does the same in every build
       make_objects.py --measure <folder>			assembles each file alone and writes type_sizes.tsv. The types are laid into the banks anew then,
								so the cartridge is another one than before, also when no routine has changed

A file objects/NNN_name.inc holds one routine, for one type or for several that share it in the original. It begins with its head:

	; TYPES 64 [more numbers]	the types that this routine serves; NNN in the file's name is the first of them
	; NAME critter			the name behind ROUTINE in the file
	; BANK 1			the bank of code: 0 = the engine's own; 1 and up = a bank of types (bank.s), which one is worked out from
					the sizes (settle): the number only says who stands beside whom
	; SPRITES 248 [more]		optional: the sprites it shows, by NXEngine's numbers, the one of a new object first. Without the line:
					kind_sprites.py. 0 = nothing to see
	; SMALL				optional, for the reader: one of the types that live in the pool in the game (POOLED below, src/pools).
					Their routines are assembled only for the comparison build, with or without this line
	; REST off			optional: these types never rest by the table of tools/resting (make_rest.py). For a routine whose states
					are not the original's numbers
	; SHARED name bytes		optional, as many lines as needed: a variable that other types read or write too (the crystal's
					place ...). It gets a place in OBJECT_VARS and keeps its value from room to room; only power-on sets
					it to 0. Every file may use the name

A file objects/shared_name.inc has no head and no routine: words (macros) that several files use, each by .include "shared_name.inc".
The head ends at the first line that is no comment. Other comment lines may stand between them; make_kinds.py reads `; BETWEEN` (shared_between.inc).

What it makes, in the folder:
	kinds_made.inc		KIND number, name, bank for each type: kinds.inc includes it
	objects_made.inc	the includes of the files, each for its bank: objects.s includes it
	shared_made.inc		the places of the SHARED variables: object.inc includes it
	objects.json		for src/join/build.sh: how many banks of types there are, and which groups of files each of them has
Environment: KINDS_BANKS="44000 60000 ..." = the bytes that each bank of types has for routines (without it: BANK_ROOM, as many banks as needed).
"""
import argparse
import os
import json
import re
import shutil
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

sys.dont_write_bytecode = True
from kind_sprites import SPRITE_OF_KIND

HERE = Path(__file__).resolve().parent
OBJECTS = HERE / "objects"
SIZES = HERE / "type_sizes.tsv"
KINDS, SPRITES, MOST_BANKS = 361, 504, 9
BANK_ROOM = 57000		# of 65,536: the table of all types takes 1,500, the ways into the other banks and the gates up to 5,000
KEYS = ("TYPES", "NAME", "BANK", "SPRITES", "SMALL", "SHARED", "REST")
POOLED = (4, 73, 199, 265, 270, 286, 287, 295)	# the types of pool_kind_of in src/pools/pools.s
SHARED_SPACE = int(re.search(r"^VAR OBJECT_VARS,\s*(\d+)", (HERE / "memory.inc").read_text(), re.M).group(1))
# Types that the game makes while it runs. One of them without a routine would be gone in its first step, so that such objects do not pile up
MADE_IN_PLAY = (1, 4, 11, 33, 40, 45, 49, 50, 53, 66, 73, 84, 86, 87, 93, 103, 105, 123, 141, 145, 146, 148, 156, 161, 170, 172, 174, 177, 181, 182, 183,
	188, 199, 202, 207, 214, 223, 233, 237, 242, 244, 248, 249, 250, 251, 252, 255, 257, 264, 265, 266, 269, 270, 271, 273, 277, 279, 286, 287, 295, 301, 312,
	314, 315, 319, 321, 323, 327, 331, 332, 333, 335, 338, 341, 345, 351, 355)


class Wrong(Exception):
	"""A head, or the files together, against the rules: the text names the file and what is wrong."""


def head(path):
	"""The head of a file as {key: [words]}."""
	found = {}
	for line in path.read_text().splitlines():
		if not line.startswith(";"):
			break
		words = line[1:].split()
		if words and words[0] == "SHARED":
			found.setdefault("SHARED", []).append(words[1:])
		elif words and words[0] in KEYS:
			if words[0] in found:
				raise Wrong(f"{path.name}: {words[0]} stands twice")
			found[words[0]] = words[1:]
	return found


def numbers(path, key, words, least, most, count=None):
	"""The words behind `key` in a head as numbers from least to most, exactly `count` of them if it is given. Raises Wrong."""
	try:
		values = [int(word) for word in words]
	except ValueError:
		raise Wrong(f"{path.name}: {key} takes numbers, not '{' '.join(words)}'") from None
	if count is not None and len(values) != count or not values:
		raise Wrong(f"{path.name}: {key} takes {'one number' if count == 1 else 'numbers'}")
	if any(not least <= value <= most for value in values):
		raise Wrong(f"{path.name}: {key} from {least} to {most}, not {values}")
	return values


def read():
	"""All files as a list of {file, types, name, bank, sprites, small, shared}, in the order of their names. Raises Wrong."""
	files, owner, names = [], {}, {}
	for path in sorted(OBJECTS.glob("*.inc")):
		if path.name.startswith("shared_"):		# words of several files, which include it themselves
			continue
		if not re.fullmatch(r"\d{3}_[a-z][a-z0-9_]*\.inc", path.name):
			raise Wrong(f"{path.name}: a file of objects/ is called NNN_name.inc")
		found = head(path)
		for key in ("TYPES", "NAME", "BANK"):
			if key not in found:
				raise Wrong(f"{path.name}: its head has no line '; {key} ...'")
		types = numbers(path, "TYPES", found["TYPES"], 0, KINDS - 1)
		if types[0] != int(path.name[:3]) or sorted(set(types)) != types:
			raise Wrong(f"{path.name}: TYPES begins with the number in the file's name and rises")
		if len(found["NAME"]) != 1 or not re.fullmatch(r"[a-z][a-z0-9_]*", found["NAME"][0]):
			raise Wrong(f"{path.name}: NAME takes one name of small letters, digits and _")
		name = found["NAME"][0]
		if not re.search(rf"^\s*ROUTINE\s+{name}\s*(;.*)?$", path.read_text(), re.M):
			raise Wrong(f"{path.name}: no line 'ROUTINE {name}' in it")
		one = {"file": path.name, "types": types, "name": name, "bank": numbers(path, "BANK", found["BANK"], 0, MOST_BANKS, 1)[0],
			"sprites": numbers(path, "SPRITES", found["SPRITES"], 0, SPRITES - 1) if "SPRITES" in found else None,
			"small": bool(set(types) & set(POOLED)), "shared": []}
		for words in found.get("SHARED", []):
			if len(words) != 2 or not re.fullmatch(r"[a-z][a-z0-9_]*", words[0]) or words[1] not in ("1", "2", "4"):
				raise Wrong(f"{path.name}: SHARED takes a name and 1, 2 or 4 bytes")
			one["shared"].append((words[0], int(words[1])))
		if "SMALL" in found and found["SMALL"]:
			raise Wrong(f"{path.name}: SMALL takes no word")
		if not set(types) <= set(POOLED) and (one["small"] or "SMALL" in found):
			raise Wrong(f"{path.name}: the pool has the types {', '.join(map(str, POOLED))} and no others (src/pools); a file serves either such types or others")
		for kind in types:
			if kind in owner:
				raise Wrong(f"{path.name}: type {kind} has a routine in {owner[kind]} already")
			owner[kind] = path.name
		if name in names:
			raise Wrong(f"{path.name}: the name {name} is that of {names[name]} already")
		names[name] = path.name
		files.append(one)
	return files


def sprites(files):
	"""The first sprite of each type: the head's, or NXEngine's."""
	first = list(SPRITE_OF_KIND)
	for one in files:
		if one["sprites"]:
			for kind in one["types"]:
				first[kind] = one["sprites"][0]
	return first


LONG_BRANCHES = ("jeq", "jne", "jmi", "jpl", "jcs", "jcc", "jvs", "jvc")		# what .macpack longbranch defines


def names_of(path, seen=None):
	"""The names that a file and the files of words that it includes give to things: {name: the file that says so, or None for one that may be
	read once only}. Cheap labels (@name) are left out. A file of words that guards itself against being read twice begins with .ifndef or .if .not .definedmacro."""
	seen = set() if seen is None else seen
	found = {}
	if path in seen or not path.exists():
		return found
	seen.add(path)
	lines = [line for line in path.read_text().splitlines() if line.split(";")[0].strip()]
	guarded = path.name.startswith("shared_") and bool(lines) and re.match(r"\s*(\.ifndef|\.if\s+\.not\s+\.definedmacro)\b", lines[0])
	owner = path.name if guarded else None
	for line in lines:
		if inner := re.match(r'\s*\.include\s+"([^"]+)"', line):
			found.update(names_of(path.parent / Path(inner.group(1)).name, seen))
		elif re.match(r"\s*\.macpack\s+longbranch", line):
			found.update({name: owner for name in LONG_BRANCHES})
		elif name := re.match(r'\s*(?:\.macro|\.mac|\.define|ROUTINE|OWN)\s+"?([A-Za-z_]\w*)|([A-Za-z_]\w*)\s*(?::|=)', line):
			found[name.group(1) or name.group(2)] = owner
	return found


def group(files):
	"""Files that give one name to different things can not be assembled in one go: each file gets the number of the first group in which nobody
	has its names already. objects.s is assembled once for each group (GROUP)."""
	groups = []
	for one in files:
		mine = names_of(OBJECTS / one["file"])
		for number, taken in enumerate(groups):
			if all(name not in taken or owner and taken[name] == owner for name, owner in mine.items()):
				break
		else:
			number, taken = len(groups), {}
			groups.append(taken)
		taken.update(mine)
		one["group"] = number


def settle(files):
	"""Gives the files that ask for a bank of types the first one that has room, in the order of the banks they name: so who stands beside whom
	mostly stays there (from one to the next costs 4 cycles less in the same bank), and a small file fills what a large one left over."""
	known = dict(line.split("\t") for line in SIZES.read_text().splitlines()[1:]) if SIZES.exists() else {}
	rooms = [int(word) for word in os.environ.get("KINDS_BANKS", "").split()] or [BANK_ROOM] * MOST_BANKS
	left, total = list(rooms), 0
	for one in sorted((one for one in files if one["bank"] and not one["small"]), key=lambda one: (one["bank"], one["types"][0])):
		size = int(known.get(one["file"], 0)) or 4 * len(re.findall(r"^\s+[a-zA-Z]", (OBJECTS / one["file"]).read_text(), re.M)) * 2		# about, for a file that is not in the table
		total += size
		number = next((number for number, room in enumerate(left) if room >= size), None)
		if number is None:
			raise Wrong(f"the types' routines want more than the {len(rooms)} banks of {rooms} bytes, {total} bytes up to {one['file']}")
		left[number] -= size
		one["bank"] = number + 1


def measure(folder):
	"""type_sizes.tsv: the bytes of each file, both halves. folder: for what it needs meanwhile"""
	folder.mkdir(parents=True, exist_ok=True)
	files = read()
	for number, one in enumerate(files):
		one["group"], one["bank"] = number, 1
	make(folder, files)
	tools = Path(os.environ.get("CC65") or os.path.dirname(shutil.which("ca65") or sys.exit("ca65 is missing: CC65=its folder")))

	def size(one):
		target = folder / f"size_{one['group']}.o"
		subprocess.run([tools / "ca65", "-W", "0", "-I", HERE, "-I", HERE.parent / "pools", "-I", folder, "-D", "STEPS=60", "-D", "ACTS_APART=1",
			"-D", "TYPE_BANK=1", "-D", "MEASURE=1", "-D", f"GROUP={one['group']}", "-D", "HALF=0", "-o", target, HERE / "objects.s"], check=True)
		text = subprocess.run([tools / "od65", "--dump-segsize", target], capture_output=True, text=True, check=True).stdout
		target.unlink()
		return 2 * int(re.search(r"TYPES1:\s+(\d+)", text).group(1))

	with ThreadPoolExecutor(4) as pool:
		found = dict(zip((one["file"] for one in files), pool.map(size, files)))
	write(SIZES, "file\tbytes of both halves: settle() in make_objects.py lays the types into the banks by them\n" + "".join(f"{name}\t{bytes_}\n" for name, bytes_ in sorted(found.items())))
	print(f"{len(found)} files, {sum(found.values())} bytes")


def write(path, text):
	"""Whole or not at all: others read while this runs."""
	if path.exists() and path.read_text() == text:
		return
	new = path.with_name(path.name + ".new")
	new.write_text(text)
	new.replace(path)


def make(target, files=None):
	"""Writes the four files named above into the folder target, and gives back what read() has found, with bank and group as they are now.
	files: such a list, ready, instead of reading the folder."""
	if files is None:
		files = read()
		settle(files)
		group(files)
	kinds, includes, taken = ["; Made by make_objects.py from the heads of the files in objects/. Not to be edited."], [], set()
	includes.append(kinds[0])
	for one in files:
		lines, first = [], one["types"][0]
		for kind in one["types"]:
			taken.add(kind)
			lines.append(f"KIND {kind}, {one['name']}, {one['bank']}")
		block = [f".if KIND_{first}_BANK = TYPE_BANK && (GROUP = {one['group']} || GROUP < 0)", f'.include "objects/{one["file"]}"', ".endif"]
		if one["small"]:		# the pool has it in the game
			lines = [".ifndef POOLS", *lines, ".endif"]
			block = [".ifndef POOLS", *block, ".endif"]
		kinds += lines
		includes += block
	absent = [kind for kind in MADE_IN_PLAY if kind not in taken]
	if absent:
		kinds += ["; Made while the game runs, and without a routine: gone in its first step"]
		kinds += [f"KIND {kind}, absent, 0" for kind in absent]
	banks = max([one["bank"] for one in files] + [0])
	kinds.append(f"TYPE_BANKS_USED = {banks}")
	target.mkdir(parents=True, exist_ok=True)
	write(target / "kinds_made.inc", "\n".join(kinds) + "\n")
	write(target / "objects_made.inc", "\n".join(includes) + "\n")
	shared, at = ["; Made by make_objects.py from the heads of the files in objects/: variables that several types look at. Not to be edited."], 0
	seen = {}
	for one in files:
		for name, size in one["shared"]:
			if name in seen:		# another file asks for the same one: it is the same variable
				if seen[name][1] != size:
					raise Wrong(f"{one['file']}: the variable {name} has {seen[name][1]} bytes in {seen[name][0]} and {size} here")
				continue
			seen[name] = one["file"], size
			at += at % 2 if size > 1 else 0
			shared.append(f"{name}\t= OBJECT_VARS + {at}\t; {size} bytes, {one['file']}")
			at += size
	if at > SHARED_SPACE:
		raise Wrong(f"the SHARED variables take {at} bytes, and there are {SHARED_SPACE}")
	write(target / "shared_made.inc", "\n".join(shared) + "\n")
	# How often objects.s has to be assembled: "bank group" for each that has files
	units = [f"{bank} {number}" for bank, number in sorted({(0, 0)} | {(one["bank"], one["group"]) for one in files})]
	write(target / "objects.json", json.dumps({"banks": banks, "units": units}, indent="\t") + "\n")
	return files


def main():
	"""The command line (see the top)."""
	parser = argparse.ArgumentParser()
	parser.add_argument("target", nargs="?")
	parser.add_argument("--measure", type=Path)
	options = parser.parse_args()
	if options.measure:
		return measure(options.measure)
	try:
		if not options.target:
			parser.error("a folder or --measure")
		make(Path(options.target))
	except Wrong as problem:
		raise SystemExit(f"make_objects.py: {problem}") from None


if __name__ == "__main__":
	main()
