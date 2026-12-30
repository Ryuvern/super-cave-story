#!/usr/bin/env python3
# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""The pictures of the pool's small things for each room: the rows that src/pools/draw.s reads (pool.inc, ROW_*).

	make_rows.py FILE [--drawing FOLDER]	FILE: pool_rows.s, for ca65 (it holds places and tile numbers, no pixels)

ART=folder: what tools/art made. The drawing (src/sprites) says which cells a room has and which size its sprites usually have.
A picture stands where the original draws it: the drawing's table of measured places says it (art.py, middles).
"""
import argparse
import re
import sys
from pathlib import Path

sys.dont_write_bytecode = True
HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
LEFT, UP = -16, 6		# draw.inc; pool.inc: POOL_UP
# Type, sprite of NXEngine, its frame for each row (None: nothing to see)
SMOKE, UD_SMOKE, SHOT, SPIN, DROP, LAVA, RED = "SMOKE_CLOUD", "UD_SMOKE", "DOCTOR_SHOT", "UD_SPINNER_TRAIL", "WATER_DROPLET", "LAVA_DROPLET", "RED_ENERGY"
FLY = ((4, SMOKE, (None, 0, 1, 2, 3, 4, 5, 6)), (4, SMOKE, (None, 0, 1, 2, 3, 4, 5, 6)), (287, UD_SMOKE, range(7)))
REST = ((265, SHOT, (1, 2, 3)), (286, SPIN, range(3)), (199, DROP, range(5)), (73, DROP, (0, 1, 2, 3, 4, 1, 2, 3)), (73, LAVA, (0, 1, 2, 3, 4, 1, 2, 3)),
	(270, RED, (0, 1) * 4))
BEHIND = 0			# the priority of the smallest clouds: behind the three layers with the other ones, as in the original, where the larger a cloud is, the further to the front it is
CLOUDS = ("CLOUD_1", None), ("CLOUD_2", None), ("CLOUD_3", None), ("CLOUD_4", BEHIND), ("CLOUD_3", None), ("CLOUD_4", BEHIND)		# nobody makes the larger ones: layers have them
ROWS_FLY = sum(len(frames) for _, _, frames in FLY)
ROWS_REST = sum(len(frames) for _, _, frames in REST) + len(CLOUDS)
for name, number in ("ROWS_FLY", ROWS_FLY), ("ROWS_REST", ROWS_REST):		# draw.s goes by these
	if not re.search(rf"^{name}\s*= {number}\s*$", (ROOT / "src/pools/pool.inc").read_text(), re.M):
		raise SystemExit(f"src/pools/pool.inc does not say {name} = {number}")
CLOUD_REACH = 128		# draw.s, CLOUD_WIDE and CLOUD_HIGH
# Smoke with the direction up is another cloud in the original: a missile's burst. Its cells lie with the missiles' own, at the lower or the upper end of the
# weapons' cells, and src/sprites/weapon.s (smoke_rows) knows whether they are there: another weapon may have taken them, or the interface has borrowed them
BURST, BURST_FRAMES = "MISSILEHITSMOKE", (None, 6, 5, 0, 1, 2, 3, 4)
BURST_USES = range(17, 24)		# weapon * 4 + level + 1: missiles and super missiles


class Rows:
	def __init__(self, art, usual):
		self.art, self.usual, self.places = art, usual, None
		self.numbers = {s.name: n for n, s in art.sprites().items()}

	def parts(self, name, frame):
		"""[(x, y from the thing's place, size, cell word)]"""
		return self.art.from_middle(self.numbers[name], frame, 0)

	def cells(self, room, name):
		number = self.numbers.get(name)
		kind, cells = room.sprites.get(number, (None, None))
		return cells if kind in (self.art.FIXED, self.art.NEAR) else None

	def bit(self, room, name):
		"""The bit in sprites_ready (src/sprites/slots.s) of a sprite that is only loaded while somebody near the screen needs it; None: it is always there"""
		number = self.numbers[name]
		if room.sprites[number][0] != self.art.NEAR:
			return None
		import loads
		self.places = self.places or loads.with_same(loads.places.read())
		item = loads.near_items(self.places[room.number]["near"], room.number)[1][number]
		assert item < 16, f"room {room.number}: {name} is near sprite {item}, and draw.s looks at the first 16 only"
		return f"${1 << item:04X}"

	def one(self, room, kind, name, frame):
		"""The three words of a row: the row itself, and what it needs besides. Five when its sprite comes and goes: its bit, and what draws it when it is there"""
		cells = self.cells(room, name)
		if frame is None or cells is None:
			return (".loword(nothing_even)", "0"), ("0", "0"), (".loword(nothing_odd)", "0")
		part, = self.parts(name, frame)
		x, y, size, word = part
		tile = (cells[word & ~self.art.FLIPS] ^ word & self.art.FLIPS) | self.art.PRIORITY
		assert LEFT <= x <= 8 and -9 <= y <= 0, (name, part)
		corner = f"${(y - UP) * 256 + x - LEFT & 0xFFFF:04X}"
		flickers, usual = kind in (73, 270), size == self.usual[room.number]
		bit = self.bit(room, name)
		if usual and not flickers and not bit:
			return (corner, f"${tile:04X}"), (corner, f"${tile:04X}"), ("0", str(size // 8 - 1 << 1))
		how = ("flicker" if flickers else "smoke" if name in (SMOKE, UD_SMOKE) else "other") + ("" if usual else f"_{size}")
		if bit:
			near = "near" + "_smoke" * (name in (SMOKE, UD_SMOKE))
			assert how != "smoke" or size == 16
			how += "_same" * (how == "smoke")
			return (f".loword(even_{near})", "0"), (corner, f"${tile:04X}"), (f".loword(odd_{near})", str(size // 8 - 1 << 1)), (bit, "0"), (f".loword(even_{how})", f".loword(odd_{how})")
		return (f".loword(even_{how})", "0"), (corner, f"${tile:04X}"), (f".loword(odd_{how})", str(size // 8 - 1 << 1))

	def cloud(self, room, number):
		"""The parts of a cloud: x, y as the drawing counts, tile word, size, TURN"""
		name, priority = CLOUDS[number]
		cells = self.cells(room, name)
		if cells is None:
			return None
		out = []
		for x, y, size, word in self.parts(name, 0):
			tile = (cells[word & ~self.art.FLIPS] ^ word & self.art.FLIPS) | (self.art.PRIORITY if priority is None else priority)
			assert -CLOUD_REACH <= x and x + size <= CLOUD_REACH and -CLOUD_REACH <= y and y + size <= CLOUD_REACH, name
			out.append((x - LEFT, y - UP, tile, size // 8 - 1 << 1, len(out) % 2 * 0x80))
		return out

	def bursts(self, usual):
		"""{(place, weapon and level): the eight rows of a missile's burst, as three lists of words}, for the rooms whose usual size this is"""
		out, number = {}, self.numbers[BURST]
		for use, place, sprite, words in self.art.common():
			if sprite.id != number:
				continue
			rows = []
			for frame in BURST_FRAMES:
				if frame is None:
					rows.append(((".loword(nothing_even)", "0"), ("0", "0"), (".loword(nothing_odd)", "0")))
					continue
				(x, y, size, _), = self.art.from_middle(number, frame, 0, sprite)
				(tile,), *_ = words[frame]
				assert LEFT <= x <= 8 and -9 <= y <= 0 and size == 16 and tile & self.art.PRIORITY, (use, frame)
				corner = f"${(y - UP) * 256 + x - LEFT & 0xFFFF:04X}"
				rows.append(((corner, f"${tile:04X}"),) * 2 + (("0", "2"),) if usual == size else ((f".loword(even_smoke_{size})", "0"), (corner, f"${tile:04X}"), (f".loword(odd_smoke_{size})", "2")))
			out[place, use] = [[word for row in rows for word in row[k]] for k in range(3)]
		if {use for _, use in out} != set(BURST_USES) - {20}:		# there is no weapon 5 with level 0 - 1
			raise SystemExit(f"make_rows.py: the weapons with a missile's burst are {sorted(out)}, not those that src/sprites/weapon.s asks for")
		return out

	def blocks(self, room):
		"""The lines of both blocks of a room, without its number: rooms with the same cells share them"""
		out = []
		for block in (FLY, REST):
			rows = [self.one(room, kind, name, frame) for kind, name, frames in block for frame in frames]
			lists = []
			if block is REST:
				for number in range(len(CLOUDS)):
					parts = self.cloud(room, number)
					if parts is None:
						rows.append(((".loword(nothing_even)", "0"), ("0", "0"), (".loword(nothing_odd)", "0")))
						continue
					rows.append(((".loword(even_cloud)", "0"), (f".loword(@cloud_{number})", "0"), (".loword(odd_cloud)", "0")))
					lists.append(f"@cloud_{number}:\t.word {4 * len(parts)}")
					lists += [f"\t.word .loword({x}), .loword({y}), ${tile:04X}, {size}, {turn}" for x, y, tile, size, turn in parts] + ["\t.word CLOUD_ENDS"]
			# Each line of a block has as many pictures as pool.inc says for it (ROWS_FLY, ROWS_REST): draw.s finds the second and the third
			# line by that (FLY_MORE, ROWS_MORE). With another distance a new cloud at an odd place, whose first picture is nothing, jumps
			# through a word of another room's block, and the SA-1 leaves the program
			lines = ["\t.word " + ", ".join(f"{a}, {b}" for a, b in (row[k] for row in rows)) for k in range(3)]
			if any(len(row) > 3 for row in rows):		# ROWS_NEAR: two more lines, only where a sprite comes and goes
				lines += ["\t.word " + ", ".join(f"{a}, {b}" for a, b in (row[k] if len(row) > 3 else ("0", "0") for row in rows)) for k in (3, 4)]
			assert all(line.count(",") == 2 * (ROWS_REST if block is REST else ROWS_FLY) - 1 for line in lines), "draw.s finds the second and the third line by this"
			out.append(lines + lists)
		return out


def write(path, drawing):
	sys.path[:0] = [str(drawing)]
	import art
	import pictures
	rows = Rows(art, pictures.usual_sizes())
	names = [{}, {}]
	table = {}
	for room in art.rooms():
		table[room.number] = [names[k].setdefault("\n".join(lines), f"{'fr'[k]}{len(names[k])}") for k, lines in enumerate(rows.blocks(room))]
	out = ["; Written by src/pools/make_rows.py: the pictures of the pool's small things in each room (pool.inc, ROW_*)", '.segment "POOLFLY"']
	out += [f"{name}:\n{text}" for text, name in names[0].items()]
	bursts, where = {}, []
	for usual in (16, 8):
		found = rows.bursts(usual)
		where += [bursts.setdefault(str(found[place, use]), (f"b{len(bursts)}", found[place, use]))[0] if (place, use) in found else None for place in range(2) for use in BURST_USES]
	blocks = list(bursts.values())
	for some in (blocks[k:k + ROWS_FLY // len(BURST_FRAMES)] for k in range(0, len(blocks), ROWS_FLY // len(BURST_FRAMES))):		# beside each other: from line to line it is as far as in a room's block
		for line in range(3):
			for name, words in some:
				out += [f"{name}:"] * (not line) + ["\t.word " + ", ".join(words[line])]
			out += [f"\t.res {4 * (ROWS_FLY - len(some) * len(BURST_FRAMES))}"] * (line < 2)
	out += ['.segment "POOLREST"'] + [f"{name}:\n{text}" for text, name in names[1].items()]
	out += ["; A missile's burst, for pool_smoke_up: weapons 17 to 23 at the lower place, at the upper one; the same for rooms with small sprites", "pool_burst_rows:", "\t.word " + ", ".join(f".loword({name})" if name else "0" for name in where)]
	out += ["pool_rooms:"] + ["\t.word " + (", ".join(f".loword({name})" for name in table[n]) if n in table else "0, 0") for n in range(max(table) + 1)]
	path.write_text("\n".join(out) + "\n")
	return table, names


def main():
	parser = argparse.ArgumentParser()
	parser.add_argument("file", type=Path)
	parser.add_argument("--drawing", type=Path, default=ROOT / "src/sprites")
	options = parser.parse_args()
	table, names = write(options.file, options.drawing)
	print(f"pool: {len(table)} rooms, {len(names[0])} blocks of what flies, {len(names[1])} of the rest, {len({w for w in options.file.read_text().split() if w[0] == 'b' and w[-1] == ':'})} of a missile's burst")


if __name__ == "__main__":
	main()
