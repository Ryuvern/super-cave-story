#!/usr/bin/env python3
# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Do the engine's four lists of tiles agree? tiles.py FOLDER, a folder of src/join/build.sh

What a tile is (its attribute: air, block, slope, water, current) stands in four lists, each in the form that its reader wants, because each saves its reader a
step: class_of, mask_of and stream_of (src/engine/cells.s) and quad_of (src/engine/map.s). An attribute that is a block in one and air in another would let
an object fall through a floor only sometimes. So this reads the lists from the finished cartridge, takes from class_of what each of the 256 attributes is,
and stops with exit 1 when another list says something else. Quote's own list (player_class_of) is not asked: some tiles are something else for him."""
import re
import sys
from pathlib import Path

from rom import SEEN, place


def numbers(*files):
	"""{name: value} of the lines NAME = number"""
	return {name: int(value.replace("$", "0x"), 0) for file in files for name, value in re.findall(r"^(\w+)\s*=\s*(\$[0-9A-Fa-f]+|\d+)\s*(?:;|$)", file.read_text(), re.M)}


def kinds(n):
	"""{class: (what it is, what mask_of, stream_of and quad_of have to say)}"""
	wall, water, current = n["SEEN_WALL"], n["TOUCH_WATER"], n["TOUCH_CURRENT"]
	out = {0: ("nothing", 0, 0, 0), n["CLASS_BLOCK"]: ("a block", wall, 4, 1), n["CLASS_BLOCK_44"]: ("a tile $44", n["SEEN_44"], 4, 3), n["CLASS_WATER"]: ("water", water, 2, 2),
		n["CLASS_BLOCK_WATER"]: ("a block with water", wall | water, 4, 3)}
	for k in range(8):
		out[n["CLASS_SLOPE"] + 2 * k] = "a slope", wall, 4, 3
		out[n["CLASS_SLOPE_WATER"] + 2 * k] = "a slope with water", wall | water, 4, 3
	for k in range(4):
		out[n["CLASS_CURRENT"] + 2 * k] = "a current", current << k, 0, 3
		out[n["CLASS_CURRENT_WATER"] + 2 * k] = "a current with water", current << k | n["SEEN_CURRENT_WATER"], 1, 3
	return out


def problems(lists, known):
	"""Sentences. lists: class_of, mask_of, stream_of, quad_of, and quad_of's second half, which has the same two bits further up."""
	wrong = []
	for tile, (kind, *says, higher) in enumerate(zip(*lists)):
		if kind not in known:
			wrong.append(f"tile ${tile:02X}: class_of says {kind}, which is no class")
			continue
		what, *wanted = known[kind]
		wrong += [f"tile ${tile:02X} is {what} in class_of, and {name} has ${says[k]:X} instead of ${wanted[k]:X}" for k, name in enumerate(("mask_of", "stream_of", "quad_of")) if says[k] != wanted[k]]
		if higher != says[2] << 2:
			wrong.append(f"tile ${tile:02X}: the second half of quad_of is not the first one, two bits further up")
	return wrong


def main():
	folder = Path(sys.argv[1])
	rom, labels = (folder / "game.sfc").read_bytes(), (folder / "game.lbl").read_text()
	def bytes_at(name, count):
		(address,) = set(re.findall(rf"^al ([0-9A-F]{{6}}) \.{name}$", labels, re.M))
		at = place(int(address, 16), SEEN)
		return rom[at:at + count]
	mask, quad = bytes_at("mask_of", 512), bytes_at("quad_of", 512)
	lists = bytes_at("class_of", 256), [mask[k] | mask[k + 1] << 8 for k in range(0, 512, 2)], bytes_at("stream_of", 256), quad[:256], quad[256:]
	engine = folder / "src/engine"
	wrong = problems(lists, kinds(numbers(engine / "record.inc", engine / "engine.inc", engine / "cells.s")))
	for one in wrong:
		print(one)
	print(f"the four lists of tiles: {len(wrong)} differences in 256 attributes")
	return int(bool(wrong))


if __name__ == "__main__":
	sys.exit(main())
