#!/usr/bin/env python3
# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""The numbers of the shots and the pictures of shots and effects, out of the original program (tools/original), for src/weapons.

	make_tables.py FOLDER

Writes into FOLDER: shot_data.bin (SD_* of shot.inc, 32 bytes a type), pictures.inc (numbers of the first pictures), pictures.txt
(for each picture its sheet and rectangle, for make_pictures.py), picture_uses.txt (from its corner to the middle, and which weapons
need it), weapon_steps.bin (experience for each level)
and view_back.bin (how wide the smoke of an object spreads).
"""
import re
import struct
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
sys.path.insert(0, str(ROOT / "tools/original"))
LISTING = ROOT / "build/original/listing"
SHOT_TABLE = 0x48F048		# damage, hits (a byte each), lifetime, bits, box for enemies, for blocks, picture box: 44 bytes a type
WEAPON_STEPS = 0x493660		# experience for each of three levels of 14 weapons
SHOTS, OBJECTS = 46, 361
OTHER, POLAR, GUN, SNAKE, SNAKE_2, FIRE, MISSILE, SUPER, NEMESIS, SPUR, TRAIL, BUBBLE_1, BUBBLE_2, BUBBLE_3 = range(14)
FREE, BOTH_SIDES = 0x8000, 0x4000
RIGHT, LEFT, UP, DOWN = "right", "left", "up", "down"
ORIGINAL = {RIGHT: 2, LEFT: 0, UP: 1, DOWN: 3}		# directions as the original numbers them


def of(values):
	"""{(types ...): value} -> {type: value}"""
	return {number: value for numbers, value in values.items() for number in numbers}


FIRST = of({(1,): SNAKE, (2, 3): SNAKE_2, (4, 5, 6): POLAR, (7, 8, 9): FIRE, (10, 11, 12): GUN, (13, 14, 15): MISSILE, (28, 29, 30): SUPER,
	(34, 35, 36, 43): NEMESIS, (37, 38, 39): SPUR, (40, 41, 42): TRAIL, (19,): BUBBLE_1, (20,): BUBBLE_2, (21,): BUBBLE_3})
SPEED = of({(1,): 0x600, (4, 5, 6, 10, 11, 12, 34, 35, 37, 38, 39, 43): 0x1000, (36,): 0x1000 // 3, (2, 3): 0x200, (19, 20): 0x600, (25, 26, 27): 0x800})
# Top speeds for the walls: along the direction and across it, or in x and y for those that move freely
MAIN = {**SPEED, **of({(13, 14, 15): 0xA00, (28, 29, 30): 0x1400, (7, 8, 9): 0x680, (21,): 0x1080, (22,): 0x1000})}
CROSS = of({(10, 11, 12): 170, (15,): 0xA00, (30,): 0x1400, (20,): 256, (7, 8, 9): 0x600, (21,): 0x1080, (19,): 1})	# 19 goes forward and back: 1 so that it is not taken for a straight one
# Steps from the first act to the one in which the shot ends, where it is not the table's lifetime
SPREADS = {271: 255}		# the Ironhead's bricks: small and large ones, see clouds_of_it in drops.s
LIFE = {**of({(34, 35, 36, 43): 21, (19,): 40, (20,): 60, (21,): 100, (40, 41, 42): 20}), **of({tuple(range(16, 19)) + (23, 24, 27, 31, 32, 33): 0x4000})}


def frames(name):
	"""The rectangles of a routine: {"A": [(left, top, right, bottom), ...], ...}"""
	found, letter = {}, None
	for line in next(LISTING.glob(name + ".txt"), None).read_text().splitlines():
		if match := re.match(r"frames_(\w)", line):
			letter = found.setdefault(match[1], [])
		elif match := re.match(r"\s+(\d+): (-?\d+), (-?\d+), (-?\d+), (-?\d+)\s*$", line):
			assert int(match[1]) == len(letter), (name, line)
			letter.append(tuple(map(int, match.groups()[1:])))
		elif letter is not None and re.match(r"[0-9a-f]{6}", line):
			break
	return found


def shot_pictures(number):
	"""The pictures of a type in the order in which src/weapons counts them."""
	f = frames(f"shot_{number:03d}*")
	if number == 1:
		return f["A"] + f["B"] + f["A"] + f["A"]
	if number in (2, 3, 19, 20, 21):
		return f["A"]
	if number in (4, 37):
		return f["E"] + f["F"]
	if number in (5, 38):
		return f["A"] + f["B"]
	if number in (6, 39):
		return f["C"] + f["D"]
	if number == 7:
		return f["A"] + f["B"]
	if number in (8, 9):
		return f["C"] + f["D"]
	if number in (10, 11, 12, 13, 14, 15, 28, 29, 30):
		letter = {10: "C", 11: "A", 12: "B", 13: "C", 14: "A", 15: "B", 28: "B", 29: "A", 30: "B"}[number]
		if number in (28, 29, 30):
			letter = {28: "B", 29: "A", 30: "B"}[number]
		return [f[letter][ORIGINAL[way]] for way in (RIGHT, LEFT, UP, DOWN)]
	if number == 22:
		return f["B"] + f["C"] + f["A"] + f["A" if number == 22 else "D"]
	if number == 23:
		return f["A"] + f["B"]
	if number in (25, 26):
		return f["A"] + f["B"]
	if number == 27:
		return f["B"] + f["C"] + f["D"] + f["A"]
	if number in (34, 35, 36, 43):
		level = {34: 1, 35: 2, 36: 3, 43: 1}[number]
		x, y = (level - 1) % 2 * 128, (level - 1) // 2 * 32
		return [(a + x, b + y, c + x, d + y) for a, b, c, d in f["D"] + f["B"] + f["C"] + f["A"]]
	if number in (40, 41, 42):
		level, upright = {40: "EF", 41: "CD", 42: "AB"}[number]
		return f[level] + f[upright]
	return []


# Weapon * 4 + level + 1, the weapons as tools/art/fit.py orders them: sprites.idx names cells by it
GROUPS = [(1, 2, 3), (4, 5, 6), (7, 8, 9), (10, 11, 12), (13, 14, 15), (28, 29, 30), (19, 20, 21), (25, 26, 27), (34, 35, 36), (37, 38, 39)]
USE = {number: 4 * weapon + level + 1 for weapon, numbers in enumerate(GROUPS) for level, number in enumerate(numbers)}
USE.update({22: USE[21], 23: USE[27], 40: USE[37], 41: USE[38], 42: USE[39], 43: 41})		# 41: Curly's own, for which the rooms have cells (tools/art)
SHOT_VIEWS = 28			# in a row of SHOT_TABLE: front, top, back, bottom
EFFECT_VIEWS = 0x48F830		# x, y for each effect
EFFECT_NAMES = {"SPARK": 1, "SMOKE": 2, "SHIELD": 2, "SPIN": 2, "RING": 3, "STAR": 4, "ZZZ": 5, "BOOSTER": 7, "DROWNED": 8, "QUESTION": 9, "LEVEL": 10, "HIT": 11,
	"FLASH": 12, "BUMP": 13, "BURST": 14, "POP": 15, "EMPTY": 16, "PUSH": 17}
TRAIL_NAMES = {"GUN_2": (127, [USE[11]] * 20), "GUN_3": (128, [USE[12]] * 20), "SNAKE": (129, [(USE[2], USE[8])] * 9 + [(USE[3], USE[9])] * 9)}
WHIMSICAL = [(192, 0, 200, 8), (192, 8, 200, 16), (192, 16, 200, 24)]		# on the player's sheet, 0x4213B0


def view_of(number, place, views):
	"""How far the corner of the picture is left of and above the shot. Only the Nemesis is longer behind: two pictures each for right, left, up, down."""
	front, top, back, _ = views
	if front == back:
		return (front, top)
	return [(back, top), (front, top), (top, front), (top, back)][place // 2]


def effect_pictures():
	"""name -> pictures. The first one of a list may be None: nothing to see."""
	of_type = {number: frames(f"effect_{number:03d}*") for number in range(1, 18)}
	trail = {number: frames(f"object_{number}*") for number in (127, 128, 129)}
	found = {
		"SPARK": of_type[1]["B"] + of_type[1]["A"], "SMOKE": of_type[2]["C"], "SHIELD": of_type[2]["B"],
		"SPIN": of_type[2]["A"], "RING": of_type[3]["A"], "STAR": of_type[4]["A"], "ZZZ": of_type[5]["A"],
		"BOOSTER": of_type[7]["A"], "DROWNED": of_type[8]["B"] + of_type[8]["A"], "QUESTION": of_type[9]["B"] + of_type[9]["A"],
		"LEVEL": of_type[10]["B"] + of_type[10]["A"], "HIT": of_type[11]["A"], "FLASH": of_type[12]["A"], "BUMP": of_type[13]["A"][:1] + [None],
		"BURST": of_type[14]["A"], "POP": of_type[15]["A"], "EMPTY": of_type[16]["A"], "PUSH": of_type[17]["A"],
		"GUN_2": trail[127]["B"] + trail[127]["A"],
		"GUN_3": [part for letter in "BCDA" for part in [None] + trail[128][letter][1:]],		# by DIR_*: right, left, up, down
		"SNAKE": trail[129]["A"],
	}
	return found


def main():
	from program import Program
	folder = Path(sys.argv[1])
	folder.mkdir(parents=True, exist_ok=True)
	program = Program()
	table = program.bytes(SHOT_TABLE, SHOTS * 44)
	npc = (Path(program.folder) / "data/npc.tbl").read_bytes()
	assert len(npc) == OBJECTS * 24
	pictures, names, first, uses = [(0, None)], {}, {}, [(0, 0, ())]
	for number in range(1, SHOTS):
		found = shot_pictures(number)
		if number == 39 or number == 38 or number == 37:
			first[number] = first[number - 33]		# the same as the Polar Star's
			for place in range(first[number], first[number] + 2):
				uses[place] = *uses[place][:2], uses[place][2] + (USE[number],)
			continue
		if number == 9:
			first[number] = first[8]
			for place in range(first[8], first[8] + 6):
				uses[place] = *uses[place][:2], uses[place][2] + (USE[9],)
			continue
		first[number] = len(pictures) if found else 0
		pictures += [("shot", part) for part in found]
		views = struct.unpack_from("<4i", table, number * 44 + SHOT_VIEWS)
		uses += [(*view_of(number, place, views), (USE[number],)) for place in range(len(found))]
	for name, found in effect_pictures().items():
		names["PICTURE_" + name] = len(pictures)
		of_objects = name in TRAIL_NAMES
		pictures += [("effect", part) if part else (0, None) for part in found]
		if of_objects:
			number, needs = TRAIL_NAMES[name]
			front, top, back, _ = npc[OBJECTS * 20 + 4 * number:OBJECTS * 20 + 4 * number + 4]
			middle = [(back, top)] * 5 + [(4, 8)] * 5 + [(8, 4)] * 10 if number == 128 else [(front, top)] * len(found)		# its own at its first step (0x440B93), but not the one behind
			uses += [(*middle[place], need if isinstance(need, tuple) else (need,)) for place, need in enumerate(needs[:len(found)])]
		else:
			uses += [(*(value // 512 for value in struct.unpack("<2i", program.bytes(EFFECT_VIEWS + 8 * EFFECT_NAMES[name], 8))), ())] * len(found)
	names["PICTURE_WHIMSICAL"] = len(pictures)
	pictures += [("player", part) for part in WHIMSICAL]
	uses += [(4, 4, ())] * 3
	assert len(uses) == len(pictures)
	names.update(PICTURE_THORN=first[22], PICTURE_SLASH=first[23], PICTURE_BLADE_3=first[27])
	rows = []
	for number in range(SHOTS):
		damage, hits, life, bits, enemy_x, enemy_y, block_x, block_y = struct.unpack_from("<bbxx6i", table, number * 44)
		life = LIFE.get(number, life)
		speed = SPEED.get(number, 0)
		extra = (FREE if number in (7, 8, 9, 21) else 0) | (BOTH_SIDES if number in (15, 19, 30) else 0)
		reach = 8 if number == 44 else 2 if number == 26 or max(enemy_x, enemy_y, block_x, block_y) > 8 else 0		# 26 gets larger while it flies
		def pace(top):
			top = top.get(number, 0)
			return min(32767, 65536 * 256 // top) if top else 0
		rows.append(struct.pack("<16H", bits, damage & 0xFFFF, hits, enemy_x * 512, enemy_y * 512, block_x * 512, block_y * 512, 2 * ((number + 2) // 3),
			reach, pace(MAIN), pace(CROSS), 2 * FIRST.get(number, OTHER), speed, life, first.get(number, 0), extra))
	(folder / "shot_data.bin").write_bytes(b"".join(rows))
	(folder / "pictures.inc").write_text("".join(f"{name}\t= {value}\n" for name, value in names.items()) + f"PICTURES\t= {len(pictures)}\n")
	(folder / "pictures.txt").write_text("".join(f"{number} {sheet} {' '.join(map(str, part or ()))}\n" for number, (sheet, part) in enumerate(pictures)))
	(folder / "weapon_steps.bin").write_bytes(struct.pack("<42H", *struct.unpack("<42i", program.bytes(WEAPON_STEPS, 42 * 4))))
	(folder / "picture_uses.txt").write_text("".join(f"{number} {x} {y} {','.join(map(str, needs)) or 0}\n" for number, (x, y, needs) in enumerate(uses)))
	spreads = {number: npc[OBJECTS * 20 + 4 * number + 2] for number in range(OBJECTS)} | SPREADS		# picture box: front, top, back, bottom
	(folder / "view_back.bin").write_bytes(bytes(spreads.values()))


if __name__ == "__main__":
	main()
