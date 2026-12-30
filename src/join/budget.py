#!/usr/bin/env python3
# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""How much of the cartridge is used, and by what: budget.py FOLDER SOUND, a folder of src/join/build.sh and the one with the sound's banks

The game may have the whole cartridge of 8 MB, and 64 KB of it stay empty: with more than LIMIT bytes in the ROM's segments the build stops here. Then what each part takes,
and the segments by size."""
import json
import re
import sys
from collections import defaultdict
from pathlib import Path

EMPTY = 64 << 10		# stay free
LIMIT = (8 << 20) - EMPTY	# 8,323,072
SOUND = re.compile(r"OWN[0-9A-F]+(L[0-9A-F]*)?$")		# segments of the sound: OWNE0, OWNE0L, OWN36C860, and OWNDDL59C0: the end of a lower half
SMALLEST = 20000		# groups of segments with fewer bytes are told together


def segments(folder):
	"""{segment: bytes} of all that lies in the ROM, without the marks of the megabytes"""
	text, config = (folder / "game.map").read_text(), (folder / "link.cfg").read_text()
	sizes = {name: int(size, 16) for name, size in re.findall(r"^(\w+)\s+[0-9A-F]{6}\s+[0-9A-F]{6}\s+([0-9A-F]{6})\s+[0-9A-F]{5}$", text[text.index("Segment list"):], re.M)}
	areas = set(re.findall(r"^\s*(\w+):\s+start = \$\w+, size = \$\w+, fill = yes, file = %O;", config[:config.index("SEGMENTS")], re.M))
	loads = dict(re.findall(r"^\s*(\w+):\s+load = (\w+)", config[config.index("SEGMENTS"):], re.M))
	if not sizes or not areas:
		raise SystemExit(f"{folder}: no segments in the linker's map")
	return {name: size for name, size in sizes.items() if loads.get(name) in areas and not re.match(r"MARK\d$|UNSEEN$", loads[name])}


def sound(folder):
	"""({segment: bytes really used}, {set: bytes}, bytes of what belongs to no set). The sound's areas are filled up with zeros, so the linker's map does not know"""
	names = {"original": "Original", "snes": "Retro", "final": "Modern", "effects": "effects"}
	sets, other = defaultdict(int), 0
	about = json.loads((folder / "rom.json").read_text())
	for piece in about["pieces"]:
		whose = {names.get(user.split("/")[0]) for user in piece["whose"]}
		for one in whose - {None}:
			sets[one] += piece["bytes"]
		other += piece["bytes"] * (whose == {None})
	return {"OWN" + area["name"].upper(): area["bytes"] for area in about["areas"]}, dict(sets), other


def main(folder, sounds):
	used = segments(folder)
	filled, sets, other = sound(sounds)
	used |= {name: size for name, size in filled.items() if name in used}
	groups, of_sound = defaultdict(int), 0
	for name, size in used.items():
		if SOUND.match(name):
			of_sound += size
		else:
			groups[re.sub(r"\d+$", "", name)] += size
	total = sum(used.values())
	told = [("Original", sets), ("Retro", sets), ("Modern", sets), ("effects", sets), ("game", {"game": total - of_sound})]
	print(f"in the cartridge {total:,} bytes of {LIMIT:,}: {LIMIT - total:,} left, and {EMPTY:,} that stay empty")
	for name, of in told:
		print(f"{name:10}{of.get(name, 0):11,}")
	both = sum(sets.values()) + other - of_sound
	print(f"{'the rest':10}{of_sound - sum(sets.values()):11,}  of the sound: driver, tables, ends of its banks" if both <= 0 else f"{'the rest':10}{other:11,}  of the sound: driver and tables. {both:,} are counted twice above: two soundtracks have them")
	large = sorted(((size, name) for name, size in groups.items() if size >= SMALLEST), reverse=True)
	line = "the game: "
	for size, name in [*large, (sum(groups.values()) - sum(size for size, _ in large), "others")]:
		word = f"{name} {size:,}"
		if len(line) + len(word) > 150:
			print(line)
			line = "\t"
		line += word + "; "
	print(line[:-2])
	if total > LIMIT:
		print(f"TOO MUCH IN THE CARTRIDGE: {total - LIMIT:,} bytes more than the {LIMIT:,} that the game may have (8 MB, of which {EMPTY:,} stay empty)")
		return 1
	return 0


if __name__ == "__main__":
	if len(sys.argv) != 3:
		raise SystemExit(__doc__)
	sys.exit(main(Path(sys.argv[1]), Path(sys.argv[2])))
