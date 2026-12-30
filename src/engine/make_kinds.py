#!/usr/bin/env python3
# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""Makes kinds.bin: for each type of object the 128 bytes that a new one starts with, from the original's npc.tbl. All in the folder
of kinds.bin it also makes

	whole_steps.bin		1 for each type whose speeds are the original's own (after.s)
	sine.bin, tan.bin	the original's tables for angles (random.s, helpers.s)
	smoke*.bin, thrown*.bin, cloud*.bin, fan*.bin, apart*.bin, * = 50 or 60	for the pool of small things (src/pools)
	kinds_made.inc, objects_made.inc, shared_made.inc, objects.json	the lists of the objects' routines (make_objects.py)

Usage: make_kinds.py <npc.tbl as a plain table of 24 bytes a type> <kinds.bin>    the unit of positions comes from time.inc

The table belongs to the original game, so the result goes into build/ only. record.inc explains the bits of `shape`.
"""
import math
import random
import re
import struct
import sys
from pathlib import Path

sys.dont_write_bytecode = True
import make_objects

HERE = Path(__file__).resolve().parent
KINDS, RECORD, ROW = 361, 128, 24


def offsets():
	"""Field -> (distance, bytes) from record.inc."""
	at, found = 0, {}
	for name, size in re.findall(r'^FIELD "(\w+)",\s*(\d+)', (HERE / "record.inc").read_text(), re.M):
		found[name] = (at, int(size))
		at += int(size)
	return found


def constant(name, file):
	"""The number that a line `NAME = value` of a file of the engine gives, decimal or with $."""
	return int(re.search(rf"^{name}\s*=\s*\$?(\w+)", (HERE / file).read_text(), re.M).group(1), 16 if re.search(rf"^{name}\s*=\s*\$", (HERE / file).read_text(), re.M) else 10)


def shape(front, top, back, bottom, size):
	"""The bits SHAPE_* of a hit box in pixels: which quick ways do not hold for it. The same rules as object_hit_box in list.s."""
	bits = 0
	if size >= 3:
		bits |= constant("SHAPE_BIG", "record.inc")
	# A flat floor: the object may sink in by 3 pixels before the sides of the tiles count, and one of the two or three tiles below has to
	# catch it wherever it stands (back > 3). Its middle has to be in the row that the original tests together with the floor.
	if back <= 3 or not (3 <= bottom <= 16 if size >= 3 else bottom <= 8):
		bits |= constant("SHAPE_NO_FLOOR", "record.inc")
	# Water all around: one of the tiles has to count wherever it is
	if min(back, top, bottom) <= 2:
		bits |= constant("SHAPE_NO_WATER", "record.inc")
	if top + bottom > 63 or max(top, bottom) > 48 or max(front, back) > 32:
		bits |= constant("SHAPE_VAST", "record.inc")
	if max(front, back) > constant("NARROW_X", "engine.inc") or max(top, bottom) > constant("NARROW_Y", "engine.inc"):
		bits |= constant("SHAPE_BROAD", "record.inc")
	if (min(back, top, bottom) < 4 or max(back, bottom) > 16) if size >= 3 else max(back, top, bottom) > 8:
		bits |= constant("SHAPE_LONG", "record.inc")
	return bits


def template(kind, row, fields, unit, sprites):
	"""The 128 bytes that a new object of the type `kind` starts with. row = its 24 bytes of npc.tbl, fields = offsets(), unit = parts of a pixel.
	Fields that are not named here begin as 0; `act` is the type's place in the table of routines."""
	bits, hp, picture, hurt, death, size, exp, damage = struct.unpack_from("<HHBBBBii", row)
	front, top, back, bottom = row[16:20]
	form = shape(front, top, back, bottom, size)
	side = unit // 256 if form & constant("SHAPE_VAST", "record.inc") else unit		# such a box does not fit in 16 bits
	values = {
		"act": 2 * kind, "type": kind, "bits": bits, "hp": hp, "damage": damage, "exp": exp, "size": size, "sounds": hurt | death << 8,
		"pics": 2 * sprites[kind], "behind": constant("NOT_DRAWN", "record.inc"), "hit_front": front * side, "hit_top": top * side, "hit_back": back * side, "hit_bottom": bottom * side,
		"span_x": (front + back + 4) * unit - 1, "span_y": (top + bottom + 4) * unit - 1, "shape": form,
	}
	record = bytearray(RECORD)
	for name, value in values.items():
		at, length = fields[name]
		record[at:at + length] = (value & (1 << 8 * length) - 1).to_bytes(length, "little")
	return bytes(record)


def main(source, target, unit=None):
	"""Writes kinds.bin and what belongs beside it (see the top)."""
	table = Path(source).read_bytes()
	if len(table) != KINDS * ROW:
		raise SystemExit(f"{source}: {len(table)} bytes, not {KINDS * ROW}")
	fields = offsets()
	unit = unit or constant("UNIT", "time.inc")
	# The lists of the objects' routines, from the heads of their files
	try:
		files = make_objects.make(Path(target).parent)
	except make_objects.Wrong as problem:
		raise SystemExit(f"make_kinds.py: {problem}") from None
	sprites = make_objects.sprites(files)
	Path(target).write_bytes(b"".join(template(kind, table[ROW * kind:ROW * kind + ROW], fields, unit, sprites) for kind in range(KINDS)))
	# 1 for each type whose speeds are the original's own and not 5/6 of them (`; BETWEEN`, objects/shared_between.inc): who stands on it goes along by 5/6 (after.s)
	whole = {kind for one in files if any(line.startswith("; BETWEEN ") and "states=" not in line for line in (make_objects.OBJECTS / one["file"]).read_text().splitlines()) for kind in one["types"]}
	Path(target).with_name("whole_steps.bin").write_bytes(bytes(kind in whole for kind in range(KINDS)) + b"\0")
	# The original writes 2 pi as 6.2832, so its largest value is 511
	sine = [int(math.sin(angle * 6.2832 / 256) * 512) for angle in range(256)]
	Path(target).with_name("sine.bin").write_bytes(struct.pack("<256h", *sine))
	# ... and its table for the angle of a direction (0x4258E0): 8192 * tangent of the first 33 angles
	tangent = [int(math.tan(angle * 6.2832 / 256) * 8192) for angle in range(33)]
	Path(target).with_name("tan.bin").write_bytes(struct.pack("<33h", *tangent))
	# For src/pools: how far smoke has come after n frames, in 1/128 of its first speed. It loses 3121 / 65536 of its speed in a step of
	# 50 and 2612 / 65536 in one of 60 (objects/004_smoke.inc), and moves behind that
	for steps, loses in ((50, 3121), (60, 2612)):
		way, total = [], 0.0
		for _ in range(64):
			way.append(round(total * 128))
			total = (total + 1) * (1 - loses / 65536)
		Path(target).with_name(f"smoke{steps}.bin").write_bytes(struct.pack("<64H", *way))
		small_things(Path(target).parent, steps)


def small_things(folder, steps):
	"""How the pool's new things fly apart (src/pools/pools.s): all that the original draws with several random numbers and multiplies, worked out here,
	so that one random number names it. The values are the original's formulas with its ranges, each angle, speed and picture as often as the others."""
	dice = random.Random(4)
	def speed(number):			# SPEED in time.inc
		return number if steps == 50 else (number * 10 + 6) // 12
	def sine(angle):
		return int(math.sin((angle & 255) * 6.2832 / 256) * 512)
	# Smoke (4): 1,024 ways: each of the 256 angles four times, with two speeds from 0x200 to 0x5FF, one from each quarter of that range
	ways = []
	for angle in range(256):
		across, down = (dice.sample(range(4), 4) for _ in range(2))
		for one, other in zip(across, down):
			ways.append(struct.pack("<hh", *(int(wave * speed(0x200 + 0x100 * quarter + dice.randrange(0x100)) / 512) for wave, quarter in ((sine(angle + 64), one), (sine(angle), other)))))
	random.Random(5).shuffle(ways)			# in no order: pool_burst takes a cloud's place from the same bits
	(folder / f"thrown{steps}.bin").write_bytes(b"".join(ways))
	# After how many frames a cloud's side is in the next tile, 2 * m to 2 * m + 2 pixels away, when it flies 128 * n to 128 * n + 128 and slows down: doubled, at most 127
	left = (20 / 21) ** (50 / steps)
	times = []
	for n in range(16):
		for m in range(8):
			flown, frame, fast = 0.0, 0, (128 * n + 64) / 512
			while flown < 2 * m + 1 and frame < 63:
				flown, fast, frame = flown + fast, fast * left, frame + 1
			times.append(2 * max(frame, 1))
	(folder / f"cloud{steps}.bin").write_bytes(bytes(times))
	# A drop in a current (199): a speed from 4 to 8 times 0x100, and 4 * the picture, 0 to 2
	fan = [(speed(0x100) * fast, 4 * picture) for fast in range(4, 9) for picture in range(3)]
	(folder / f"fan{steps}.bin").write_bytes(b"".join(struct.pack("<hH", *one) for one in fan))
	# The Undead Core's smoke (287): a speed from -4 to 4 times 0x200
	(folder / f"apart{steps}.bin").write_bytes(b"".join(struct.pack("<h", speed(0x200) * n) for n in range(-4, 5)))


if __name__ == "__main__":
	main(*sys.argv[1:3], *(int(value) for value in sys.argv[3:]))
