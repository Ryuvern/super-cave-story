# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""The highest numbers that a script and a room's list of objects may name. The interpreter (src/script) and the engine check nothing: a flag
from 8000 on lands in somebody else's memory. The converter stops at such a number instead, once and for nothing. The game's own files pass.

check_scripts, check_room and check_credits raise BadNumber with the file and the event or the command.
"""

import os

import script_code
from formats import CREDITS
from tsc import FLAG_COUNT, SKIP_FLAG_COUNT

ROOMS = 95
MAPS_SEEN = 128			# bits behind <MP+
WEAPONS = 14			# rows of DATA_WEAPONS
ITEMS = 40			# pictures of items, 0 = none
ITEM_PICTURES = 1000		# <GIT1007 is the picture of item 7, <GIT0007 that of weapon 7
PLACES = 8			# of the teleporter. The original writes behind its list when all are used, ours does nothing
FACES = 30
SONGS = 42
SOUNDS = 160
TYPES = 361			# kinds of objects
BOSS_PARTS = 20
PICTURES = 19			# of the credits: numbers of <SIL
MAP_BYTES = 18944		# a room's map in memory with its rim: MAP_SPACE of src/engine/memory.inc
MAP_EDGE = 2, 4			# columns and rows that belong to it beside the room's own (walls.py); one more byte ends it
MAP_BYTES_BOSS = 12288		# block numbers in a boss's room, whose parts lie behind them
OBJECTS = 255			# records of the engine


class BadNumber(ValueError):
	pass


def below(limit, what):
	return lambda v: None if v < limit else "%s %d: the highest is %d" % (what, v, limit - 1)


def between(low, limit, what):
	return lambda v: None if low <= v < limit else "%s %d: only %d to %d" % (what, v, low, limit - 1)


def picture(v):
	if v < WEAPONS or ITEM_PICTURES <= v < ITEM_PICTURES + ITEMS:
		return None
	return "picture %d: weapons below %d, items from %d to %d" % (v, WEAPONS, ITEM_PICTURES, ITEM_PICTURES + ITEMS - 1)


flag = below(FLAG_COUNT, "story flag")
skip = below(SKIP_FLAG_COUNT, "skip flag")
weapon = between(1, WEAPONS, "weapon")
item = between(1, ITEMS, "item")
kind = below(TYPES, "type of object")
divisor = between(1, 0x8000, "speed of the camera")
any_number = None
HIGHEST = {"b": 0xFF}		# by the parameter's kind; all others are words
# One entry for each number of the command; what is not here may be anything that fits its width (HIGHEST)
ASKED = item, between(72, 74, "question about jars")		# tsc.several_jars
LIMITS = {
	"FL+": (flag,), "FL-": (flag,), "FLJ": (flag, any_number), "SK+": (skip,), "SK-": (skip,), "SKJ": (skip, any_number),
	"AM+": (weapon, any_number), "AM-": (weapon,), "AMJ": (weapon, any_number), "TAM": (weapon, weapon, any_number),
	"IT+": (item,), "IT-": (item,), "ITJ": (lambda v: ASKED[v > ITEMS](v), any_number), "GIT": (picture,), "FAC": (below(FACES, "face"),),
	"MP+": (below(MAPS_SEEN, "room"),), "PS+": (between(1, PLACES, "place of the teleporter"), any_number),
	"CMU": (below(SONGS, "song"),), "SOU": (below(SOUNDS, "sound"),), "SIL": (below(PICTURES, "picture of the credits"),),
	"CNP": (any_number, kind, any_number), "DNA": (kind,), "NCJ": (kind, any_number),
	"FOM": (divisor,), "FON": (any_number, divisor), "FOB": (below(BOSS_PARTS, "part of the boss"), divisor),
	"UNI": (below(3, "way to move"),), "XX1": (below(2, "island"),), "FAI": (below(5, "direction of the fade"),), "FAO": (below(5, "direction of the fade"),),
	"TRA": (below(ROOMS, "room"), any_number, any_number, any_number),
}
# Column and row of these commands must lie in the room: position of the column among the numbers. <CMP and <SMP write there.
CELLS = {"CMP": 0, "SMP": 0, "MOV": 0, "TRA": 2}
# The game's own file breaks the rule here: three blocks far outside the room. No object and no script starts this event
NEVER_STARTED = {("Drain", 330)}
CREDIT_LIMITS = {"FLAGJUMP": (flag, any_number), "MUSIC": (below(SONGS, "song"),)}
NOT_BUILT = ("ACH", "ECJ", "INP", "SNP", "UNJ")		# src/script/never.s: they would stop the game with a message


def check_scripts(pages, names, head, sizes):
	"""pages: {page: {event: script}}, sizes: (width, height) of each room's map, by page. Scripts that all rooms share have no size."""
	for page, events in pages.items():
		for event, script in events.items():
			for name, value in script:
				if name in script_code.KINDS and (name_of(names[page]), event) not in NEVER_STARTED and (wrong := wrong_number(name, value, page, sizes)):
					raise BadNumber("%s #%04d: <%s%s: %s" % (names[page], event, name, ":".join("%04d" % v for v in value), wrong))


def name_of(file):
	return os.path.basename(file).removesuffix(".tsc")


def wrong_number(name, value, page, sizes):
	"""What is wrong with a command, or None."""
	if name in NOT_BUILT:
		return "the interpreter does not have this command"
	for check, number in zip(LIMITS.get(name, ()), value):
		if check and (wrong := check(number)):
			return wrong
	if wrong := too_wide(script_code.KINDS[name], value):
		return wrong
	if name in CELLS:
		column, row = value[CELLS[name]:][:2]
		room = value[0] if name == "TRA" else page
		if room < len(sizes) and not (column < sizes[room][0] and row < sizes[room][1]):
			return "column %d, row %d: the room has %d columns and %d rows" % (column, row, *sizes[room])
	return None


def too_wide(kinds, value):
	return next(("%d does not fit: the highest is %d" % (v, HIGHEST.get(kind, 0xFFFF)) for kind, v in zip(kinds, value) if kind != "t" and v > HIGHEST.get(kind, 0xFFFF)), None)


def check_credits(commands):
	"""commands: credits.parse. A jump must have its label: without one it would lead to the start of the bank."""
	labels = {value[0] for name, value in commands if name == "LABEL"}
	for number, (name, value) in enumerate(commands):
		wrong = next((w for check, v in zip(CREDIT_LIMITS.get(name, ()), value) if check and (w := check(v))), None) or too_wide(CREDITS.get(name, (0, ""))[1], value)
		if name in ("JUMP", "FLAGJUMP") and value[-1] not in labels:
			wrong = wrong or "no label %d" % value[-1]
		if wrong:
			raise BadNumber("Credit.tsc, command %d, %s %s: %s" % (number, name, value, wrong))


def check_room(stage, room, entities):
	cells, with_edge = room.width * room.height, (room.width + MAP_EDGE[0]) * (room.height + MAP_EDGE[1]) + 1
	if with_edge > MAP_BYTES or stage.boss and cells > MAP_BYTES_BOSS:
		raise BadNumber("%s: %d x %d blocks do not fit: %d bytes with their edge, %d in a boss's room" % (stage.file, room.width, room.height, MAP_BYTES, MAP_BYTES_BOSS))
	used = sum(1 for e in entities if any(e[2:]))
	if used > OBJECTS:
		raise BadNumber("%s: %d objects, the most is %d" % (stage.file, used, OBJECTS))
	for number, e in enumerate(entities):
		for check, value in ((flag, e.id1), (kind, e.type)):
			if wrong := check(value):
				raise BadNumber("%s, object %d: %s" % (stage.file, number, wrong))
