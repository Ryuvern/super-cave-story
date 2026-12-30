# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""The layouts of all data records, in one place: the converter and the assembler files use these.

A record is a list of (field, format). Formats: b = byte, w = word, z = signed word, f = 24-bit address,
B2/B3/B4 = that many bytes, _N = N unused bytes. Everything is low byte first.
"""

STAGE = [					# one of 95, index = stage number * 32
	("map", "f"),				# width word, height word, then one block number per cell
	("tileset", "b"),
	("objects", "f"),			# OBJECT records and words EMPTY + n, up to a word of $FFFF
	("backdrop", "b"),
	("scripts", "f"),			# the page of the stage in the script bank
	("scroll", "b"),			# how the backdrop moves
	("boss", "b"),
	("npcset1", "b"),			# numbers of the two sheets of creature graphics
	("npcset2", "b"),
	("_", "_1"),
	("width", "w"),
	("height", "w"),
	("count", "w"),				# places in the original's list of objects: records and empty ones
	("caption", "w"),			# name shown on entry: string number * 3
	("_", "_8"),
]
OBJECT = [
	("x", "w"),				# pixels
	("y", "w"),
	("id1", "w"),				# story flag
	("id2", "w"),				# event, or a value for the object's behaviour
	("type", "w"),				# bits 0-13 type, bits 14-15 condition (COND_...)
	("flags", "w"),				# or-ed with the flags of the type
]
TYPE = [					# one of 513, index = type * 32
	("flags", "w"),
	("hp", "w"),
	("xp", "w"),
	("sprite", "w"),			# NXEngine's sprite number
	("damage", "b"),
	("surf", "b"),				# which sheet the original draws it from
	("dead_sound", "b"),
	("hit_sound", "b"),
	("smoke", "b"),				# number of clouds when it dies
	("nxflags", "b"),			# NXEngine's own flags
	("shaketime", "b"),
	("sleep", "b"),				# SLEEP_...
	("hit", "B4"),				# distances from the position: left, top, right, bottom
	("view", "B4"),
	("spawn_x", "z"),			# NXEngine puts this point of the sprite on the cell's corner
	("spawn_y", "z"),
	("wake_x", "w"),			# asleep beyond this distance to the player, in pixels
	("wake_y", "w"),
]
WEAPON = [
	("xp1", "w"), ("xp2", "w"), ("xp3", "w"),	# experience to fill levels 1 to 3
	("ammo", "b"),				# ammunition that comes with it
	("fire", "B3"),				# steps between two shots with the button held, per level
	("recharge", "B3"),			# steps per unit of ammunition that comes back, per level
	("_", "_3"),
]
BULLET = [
	("sprite", "w"),
	("level", "b"),
	("frame", "b"),
	("star", "b"),				# makes a star at the muzzle
	("ttl", "b"),				# steps
	("damage", "b"),
	("setup", "b"),				# NXEngine's makes_blockhit flag
	("speed", "w"),				# 1/512 pixel per step
	("sound", "b"),
	("_", "_5"),
]
LANGUAGE = [
	("strings", "f"),			# table of 24-bit addresses
	("credits", "f"),
	("encoding", "b"),			# ENCODING_...
	("_", "_1"),
]
HEADER = [					# the first bytes of the first data bank
	("magic", "B4"),
	("stages", "f"), ("tilesets", "f"), ("scripts", "f"), ("languages", "f"), ("weapons", "f"),
	("language_count", "b"),
	("_", "_12"),
]
RECORDS = {"STAGE": STAGE, "OBJECT": OBJECT, "TYPE": TYPE, "WEAPON": WEAPON, "BULLET": BULLET, "LANGUAGE": LANGUAGE, "HEADER": HEADER}
MAGIC = b"CSD2"
# Tables that nobody in the game reads: files beside the banks. The engine has numbers of its own for the types (src/engine/make_kinds.py)
BESIDE = "types", "bullets", "tilekey"
EMPTY = 0x8000				# in a list of objects: + n = the next n places belong to nobody. They still count, because the order of the
						# places is the order in which objects act, and new objects take the free ones

COND_NONE, COND_APPEAR, COND_DISAPPEAR = 0, 1, 2	# object exists always / while its flag is set / while it is clear
ENCODING_BYTE, ENCODING_WIDE = 0, 1		# text codes: one byte each / two bytes from $80 on

PAGE_HEAD, PAGE_ITEMS, PAGE_STAGESELECT = 95, 96, 97	# script pages after those of the 95 stages
PAGE_COUNT = 98

# Credits: command -> code, kinds of its parameters. A text ends with a 0 byte.
CREDITS = {"END": (0, ""), "TEXT": (2, "bt"), "XOFF": (4, "w"), "SPACE": (6, "w"), "JUMP": (8, "e"), "FLAGJUMP": (10, "we"),
	"MUSIC": (12, "b"), "FADE": (14, "")}


def width(fmt):
	return int(fmt[1:]) if len(fmt) > 1 else {"b": 1, "w": 2, "z": 2, "f": 3}[fmt]


def record_size(record):
	return sum(width(f) for _, f in record)


def offsets(record):
	out, at = {}, 0
	for name, fmt in record:
		if name != "_":
			out[name] = at
		at += width(fmt)
	return out


def pack(record, values):
	"""Bytes of a record from a dict. A value that does not fit raises an error."""
	out = bytearray()
	for name, fmt in record:
		if name == "_":
			out += bytes(width(fmt))
		elif fmt[0] == "B":
			v = bytes(values[name])
			assert len(v) == width(fmt), name
			out += v
		else:
			out += values[name].to_bytes(width(fmt), "little", signed=fmt == "z")
	return bytes(out)


def unpack(record, data):
	out, at = {}, 0
	for name, fmt in record:
		n = width(fmt)
		if name != "_":
			raw = data[at:at + n]
			out[name] = tuple(raw) if fmt[0] == "B" else int.from_bytes(raw, "little", signed=fmt == "z")
		at += n
	return out
