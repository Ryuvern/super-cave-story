#!/usr/bin/env python3
# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""The save data in battery memory: layout, check sums, and conversion from and to the original's profile.dat.

	savegame.py from-profile <profile.dat> <slot 1-3> <file.srm>		put an original save into a slot
	savegame.py to-profile <file.srm> <slot 1-3> <profile.dat>		and back
	savegame.py layout							the layout as constants for the assembler

The area is 8 KB: two copies of a settings block and of three slots.
"""

import struct
import sys

AREA_SIZE = 0x2000
SETTINGS_SIZE = 0x100			# two copies at 0 and $100
SLOT_SIZE = 0x500			# six blocks from $200: slot 1 copy A, slot 1 copy B, slot 2 copy A, ...
SLOT_START = 0x200
SLOT_COUNT = 3
VERSION = 1
MAGIC = 0x5343				# "CS"
FLAG_COUNT = 8000

# Every block starts with these. The sums run over everything after them, up to the end of the block.
HEAD = [("magic", 2, 1), ("sum1", 2, 1), ("sum2", 2, 1), ("version", 2, 1), ("counter", 2, 1)]
SUMMED = 6				# offset of the first byte in the sums
SLOT = HEAD + [				# (name, bytes per value, number of values)
	("stage", 2, 1),
	("song", 2, 1),
	("x", 4, 1),			# 1/512 pixel
	("y", 4, 1),
	("direction", 2, 1),		# 0 = left, 2 = right
	("max_health", 2, 1),
	("whimstars", 2, 1),
	("health", 2, 1),
	("weapon", 2, 1),		# slot in use, 0-7
	("equipment", 2, 1),		# <EQ+ bits
	("time", 4, 1),			# steps played (NXEngine writes 0)
	("item", 1, 1),			# selected in the inventory, 0-31 (NXEngine writes 0)
	("jars_more", 1, 1),		# ours: jars of Jellyfish Juice besides the one in the inventory, 0-3
	("movement", 2, 1),		# <UNI: 0 = normal, 1 = floating, 2 = none (NXEngine writes 0)
	("weapon_type", 2, 8),		# 0 ends the list
	("weapon_level", 2, 8),		# 1-3
	("weapon_xp", 2, 8),
	("weapon_max_ammo", 2, 8),
	("weapon_ammo", 2, 8),
	("inventory", 2, 32),		# 0 ends the list
	("teleporter", 2, 16),		# eight pairs: slot, event
	("seen_maps", 1, 16),		# one bit per stage, for <MPJ
	("flags", 1, FLAG_COUNT // 8),	# bit n & 7 of byte n >> 3
]
SETTINGS = HEAD + [
	("last_slot", 2, 1),
	("soundtrack", 2, 1),		# 0 = Original, 1 = Retro, 2 = Modern
	("colour_effects", 2, 1),	# the water's tint: 0 = off, 1 = on
	("language", 2, 1),
	("buttons", 2, 8),		# the layout, 0 to 3; the buttons of the player's own: jump, shoot, items, map, weapon before, after; the last is an option, several jars
	("best_time", 4, 1),		# of the counter item, in steps (the original's 290.rec); 0 = none
]					# the game keeps more words behind these (src/ui/settings.s)


def offsets(record):
	out, at = {}, 0
	for name, size, count in record:
		out[name] = at
		at += size * count
	return out, at


def sums(data):
	"""Two 16-bit sums over words: of the words, and of the first sum after each word. Finds swapped words as well."""
	a = b = 0
	for (word,) in struct.iter_unpack("<H", data):
		a = a + word & 0xFFFF
		b = b + a & 0xFFFF
	return a, b


def pack(record, values, size, counter):
	head = offsets(HEAD)[1]
	body = b""
	for name, width, count in record[len(HEAD):]:
		v = values.get(name, 0) if name == "jars_more" else values[name]
		for n in v if count > 1 else [v]:
			body += n.to_bytes(width, "little")
		assert count == 1 or len(v) == count, name
	body = body.ljust(size - head, b"\0")
	assert len(body) == size - head
	body = struct.pack("<2H", VERSION, counter & 0xFFFF) + body
	return struct.pack("<3H", MAGIC, *sums(body)) + body


def unpack(record, data):
	"""The values of a block, or None when it was never written or is damaged."""
	head = offsets(HEAD)[1]
	magic, *check, version, counter = struct.unpack("<5H", data[:head])
	if magic != MAGIC or version != VERSION or tuple(check) != sums(data[SUMMED:]):
		return None
	out, at = {"counter": counter}, head
	for name, width, count in record[len(HEAD):]:
		v = [int.from_bytes(data[at + width * i:at + width * (i + 1)], "little") for i in range(count)]
		out[name] = v if count > 1 else v[0]
		at += width * count
	return out


def place(kind, slot, copy):
	"""Offset of a block in the area."""
	return copy * SETTINGS_SIZE if kind is SETTINGS else SLOT_START + (2 * slot + copy) * SLOT_SIZE


def copies(area, kind, slot):
	"""What the two copies of a block hold: values, or None for one that is damaged."""
	size = SETTINGS_SIZE if kind is SETTINGS else SLOT_SIZE
	return [unpack(kind, area[p:p + size]) for p in (place(kind, slot, 0), place(kind, slot, 1))]


def newer(found):
	"""Number of the copy that counts, or None. The counter may wrap: compare the difference as signed."""
	if None not in found:
		return 1 if 0 < (found[1]["counter"] - found[0]["counter"]) & 0xFFFF < 0x8000 else 0
	return next((i for i in (0, 1) if found[i]), None)


def load(area, kind, slot=0):
	"""The newer of the two copies that is whole, or None."""
	found = copies(area, kind, slot)
	best = newer(found)
	return None if best is None else found[best]


def writes(area, kind, values, slot=0):
	"""The two blocks that saving writes, in this order: [(offset, bytes)].

	First over the copy that does not count: the damaged or the older one. So at every moment one copy is whole, however
	often the power fails, and nothing has to be repaired before.
	"""
	size = SETTINGS_SIZE if kind is SETTINGS else SLOT_SIZE
	found = copies(area, kind, slot)
	best = newer(found)
	data = pack(kind, values, size, found[best]["counter"] + 1 if best is not None else 1)
	first = 1 if best == 0 else 0
	return [(place(kind, slot, copy), data) for copy in (first, 1 - first)]


def save(area, kind, values, slot=0):
	for at, data in writes(area, kind, values, slot):
		area[at:at + len(data)] = data


# Single values of 32 bits in profile.dat
LONG_FIELDS = ((0x24, "weapon"), (0x28, "item"), (0x2C, "equipment"), (0x30, "movement"), (0x34, "time"))


def from_profile(d):
	"""The original's profile.dat (1,540 bytes, also NXEngine's) as slot values: every field that the original writes (0x41D040)."""
	assert len(d) == 0x604 and d[:8] == b"Do041220" and d[0x218:0x21C] == b"FLAG"
	def longs(at, n):
		return list(struct.unpack_from("<%dI" % n, d, at))
	out = dict(zip(("stage", "song", "x", "y", "direction"), longs(8, 5)))
	out["jars_more"] = 0			# the original has one jar at most
	out["max_health"], out["whimstars"], out["health"] = struct.unpack_from("<3H", d, 0x1C)
	for at, name in LONG_FIELDS:
		out[name] = longs(at, 1)[0]
	rows = [longs(0x38 + 20 * i, 5) for i in range(8)]
	for i, name in enumerate(("type", "level", "xp", "max_ammo", "ammo")):
		out["weapon_" + name] = [r[i] for r in rows]
	out["inventory"] = longs(0xD8, 32)
	out["teleporter"] = longs(0x158, 16)
	out["seen_maps"] = [sum(bool(d[0x198 + 8 * i + b]) << b for b in range(8)) for i in range(16)]
	out["flags"] = list(d[0x21C:0x604])
	return out


def to_profile(v):
	d = bytearray(0x604)
	d[:8], d[0x218:0x21C] = b"Do041220", b"FLAG"
	struct.pack_into("<5I", d, 8, *(v[k] for k in ("stage", "song", "x", "y", "direction")))
	struct.pack_into("<3H", d, 0x1C, v["max_health"], v["whimstars"], v["health"])
	for at, name in LONG_FIELDS:
		struct.pack_into("<I", d, at, v[name])
	for i in range(8):
		struct.pack_into("<5I", d, 0x38 + 20 * i, *(v["weapon_" + k][i] for k in ("type", "level", "xp", "max_ammo", "ammo")))
	struct.pack_into("<32I", d, 0xD8, *v["inventory"])
	struct.pack_into("<16I", d, 0x158, *v["teleporter"])
	for i in range(128):
		d[0x198 + i] = v["seen_maps"][i >> 3] >> (i & 7) & 1
	d[0x21C:0x604] = bytes(v["flags"])
	return bytes(d)


def layout():
	print("; Made by tools/data/savegame.py layout.")
	for name, record, size in (("SAVE", SLOT, SLOT_SIZE), ("SETTINGS", SETTINGS, SETTINGS_SIZE)):
		at, used = offsets(record)
		for field, offset in at.items():
			print("%s_%-20s= $%03X" % (name, field.upper(), offset))
		print("%s_%-20s= $%03X\t\t; %d bytes used\n" % (name, "SIZE", size, used))
	print("SAVE_AREA_SIZE           = $%04X\nSAVE_SLOTS               = %d\nSAVE_FIRST               = $%03X\nSAVE_SUMMED              = $%03X\nSAVE_MAGIC_VALUE         = $%04X\nSAVE_VERSION_VALUE       = %d"
		% (AREA_SIZE, SLOT_COUNT, SLOT_START, SUMMED, MAGIC, VERSION))


def main():
	mode = sys.argv[1] if len(sys.argv) > 1 else ""
	if mode == "layout":
		layout()
	elif mode == "from-profile":
		try:
			area = bytearray(open(sys.argv[4], "rb").read())
		except FileNotFoundError:
			area = bytearray(AREA_SIZE)
		save(area, SLOT, from_profile(open(sys.argv[2], "rb").read()), int(sys.argv[3]) - 1)
		open(sys.argv[4], "wb").write(area)
	elif mode == "to-profile":
		values = load(open(sys.argv[2], "rb").read(), SLOT, int(sys.argv[3]) - 1)
		if values is None:
			sys.exit("slot %s is empty or damaged" % sys.argv[3])
		open(sys.argv[4], "wb").write(to_profile(values))
	else:
		sys.exit(__doc__)


if __name__ == "__main__":
	main()
