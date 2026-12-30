# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Everything that has a routine of its own in the original: object types, bosses, shots, effects, single routines."""

import re
import struct

import names
from lift import Lifted, constant, is_local, single
from nxengine import BOSSES, SHOTS, NXEngine
from program import OBJECT_TYPES, Program
from render import Renderer


class Entry:
	def __init__(self, kind, number_, title, routines, notes=()):
		self.kind = kind
		self.number = number_
		self.title = title
		self.routines = routines	# the first is the main one
		self.notes = list(notes)

	def file_name(self):
		clean = re.sub(r"\W+", "_", self.title).strip("_").lower()
		if self.kind == "routine":
			return "routine_%06x_%s.txt" % (self.routines[0], clean) if clean else "routine_%06x.txt" % self.routines[0]
		return "%s_%03d_%s.txt" % (self.kind, self.number, clean) if clean else "%s_%03d.txt" % (self.kind, self.number)


class Catalog:
	def __init__(self):
		self.program = Program()
		self.nx = NXEngine()
		names.set_object_names(self.nx.names)
		self.read_npc_table()
		self.lifted = {}
		self.shots = None

	def read_npc_table(self):
		"""npc.tbl holds one column after the other, 361 values each; the order is that of the loading routine at 0x472400."""
		import os
		with open(os.path.join(self.program.folder, "data", "npc.tbl"), "rb") as file:
			data = file.read()
		self.npc = [{} for _ in range(OBJECT_TYPES)]
		at = 0
		for name, form in (("bits", "H"), ("hp", "H"), ("picture", "B"), ("death_sound", "B"), ("hurt_sound", "B"), ("size", "B"),
				("exp", "i"), ("damage", "i"), ("hit", "4B"), ("view", "4B")):
			size = struct.calcsize("<" + form)
			for row in self.npc:
				values = struct.unpack_from("<" + form, data, at)
				row[name] = values if len(values) > 1 else values[0]
				at += size
		assert at == len(data)

	def lift(self, start):
		if start not in self.lifted:
			lifted = Lifted(self.program, start)
			renderer = Renderer(self.program, lifted)
			lifted.tables = rect_tables(self.program, lifted)
			renderer.rect_tables = {base: name for base, name, _ in lifted.tables}
			self.lifted[start] = (lifted, renderer)
		return self.lifted[start]

	# --- entries ---

	def find(self, words):
		"""Entries for the words of a command line: 64, BAT_BLUE, boss 3, shot 4, effect 2, 0x4156C0, objects, all ..."""
		found = []
		words = list(words)
		while words:
			word = words.pop(0)
			if word in ("boss", "shot", "effect", "object") and words:
				found.append(getattr(self, word)(int(words.pop(0), 0)))
			elif word == "objects":
				found += [self.object(n) for n in range(OBJECT_TYPES)]
			elif word == "bosses":
				found += [self.boss(n) for n in range(1, names.BOSS_TYPES)]
			elif word == "shots":
				found += [self.shot(n) for n in range(1, names.SHOT_TYPES)]
			elif word == "effects":
				found += [self.effect(n) for n in range(names.EFFECT_TYPES)]
			elif word == "engine":
				found += [self.routine(start) for start in names.ROUTINE_TITLES]
			elif word == "all":
				words = ["objects", "bosses", "shots", "effects", "engine"] + words
			elif word.lower().startswith("0x") and int(word, 16) >= 0x401000:
				found.append(self.routine(self.program.routine_start(int(word, 16))))
			elif word.isdigit():
				found.append(self.object(int(word)))
			else:
				numbers = [n for n, name in self.nx.names.items() if name == word.upper().removeprefix("OBJ_") and n < OBJECT_TYPES]
				if not numbers:
					raise SystemExit("unknown: %s" % word)
				found.append(self.object(numbers[0]))
		return found

	def object(self, number_):
		start = names.object_routines(self.program)[number_]
		row = self.npc[number_]
		bits = [text for bit, text in names.FLAGS["object bits"].items() if row["bits"] & bit]
		notes = ["npc.tbl: hp %d, damage %d, exp %d, size %d, death sound %d, hurt sound %d, picture %d" %
			(row["hp"], row["damage"], row["exp"], row["size"], row["death_sound"], row["hurt_sound"], row["picture"]),
			"npc.tbl: hit box front %d, top %d, back %d, bottom %d; picture box %d, %d, %d, %d (pixels)" % (row["hit"] + row["view"]),
			"npc.tbl: bits 0x%04X %s" % (row["bits"], ", ".join(bits))]
		notes += ["NXEngine: " + line for line in self.nx.describe(number_)] or ["NXEngine: no routine for this number"]
		return Entry("object", number_, self.nx.names.get(number_, ""), [start], notes)

	def boss(self, number_):
		start = names.boss_routines(self.program)[number_]
		routines = [start]
		for at in routines:
			for target, _, _ in self.lift(at)[0].calls.values():
				if isinstance(target, int) and names.BOSS_CODE[0] <= target < names.BOSS_CODE[1] and target not in routines:
					routines.append(target)
		title, file = BOSSES.get(number_, ("none", ""))
		return Entry("boss", number_, title, routines, ["NXEngine: ai/boss/%s.cpp, class %s" % (file, title)] if file else [])

	def shot(self, number_):
		if self.shots is None:
			self.shots = self.read_shot_switch()
		if number_ not in self.shots:
			raise SystemExit("shot types go from 1 to %d" % (names.SHOT_TYPES - 1))
		start, level = self.shots[number_]
		at = names.SHOT_DATA + number_ * 44
		damage, hits = struct.unpack("<bb", self.program.bytes(at, 2))
		row = [self.program.i32(at + 4 + 4 * n) for n in range(10)]
		first = max(n for n in SHOTS if n <= number_)
		file, name = SHOTS[first]
		notes = ["table at 0x%X: damage %d, hits %d, lifetime %d, bits 0x%X" % (at, damage, hits, row[0], row[1]),
			"box for enemies %d x %d, for blocks %d x %d, picture box %d, %d, %d, %d (pixels)" % tuple(row[2:])]
		if level is not None:
			notes.append("called with level = %d" % level)
			name += ", level %d" % level
		if file:
			notes.append("NXEngine: ai/weapons/" + file)
		return Entry("shot", number_, name, [start], notes)

	def read_shot_switch(self):
		"""shot type -> (routine, level), from the switch in the routine that moves the shots."""
		lifted, _ = self.lift(names.SHOT_ROUTINE)
		result = {}
		for statement in lifted.statements():
			if statement.kind != "switch":
				continue
			for value, target in statement.cases.items():
				for inner in lifted.blocks[target].statements:
					if inner.kind == "call":
						routine, arguments, _ = lifted.calls[single(inner.value)[1]]
						result[value] = (routine, constant(arguments[1]) if len(arguments) > 1 else None)
		return result

	def effect(self, number_):
		start = names.effect_routines(self.program)[number_]
		at = 0x48F830 + number_ * 8
		notes = ["table at 0x%X: picture box left %d, top %d (1/512 pixel)" % (at, self.program.i32(at), self.program.i32(at + 4))]
		return Entry("effect", number_, names.EFFECTS.get(number_, ""), [start], notes)

	def routine(self, start):
		title = names.ROUTINE_TITLES.get(start) or names.ROUTINES.get(start, ("",))[0]
		return Entry("routine", None, title, [start])


def rect_tables(program, lifted):
	"""[(place, name, [rectangles])]: tables out of which rectangles are copied into records.

	Most stand on the stack and are filled at the start of the routine: place is the offset from the frame. The stores of one table follow
	each other directly, which tells where it ends. A few are fixed data: place is the address, and eight rectangles are shown because
	nothing says where the table ends."""
	filled = {}
	joined = set()	# places that were filled directly after the four bytes before them
	previous = None
	bases = set()
	fixed = set()
	for statement in lifted.statements():
		end = None
		if statement.kind == "store" and is_local(statement.target) and constant(statement.value) is not None:
			place = statement.target[1]
			if place not in filled and place == previous:
				joined.add(place)
			filled.setdefault(place, constant(statement.value))
			end = place + 4
		if statement.kind == "copy" and constant(statement.count):
			if is_local(statement.target) and not statement.value[2] and program.has_data(statement.value[1], constant(statement.count)):
				end = statement.target[1] + constant(statement.count)
				for place in range(statement.target[1], end, 4):
					if place not in filled and (place != statement.target[1] or place == previous):
						joined.add(place)
					filled.setdefault(place, program.i32(statement.value[1] + place - statement.target[1]))
			frame = [atom for atom, _ in statement.value[2] if atom == ("frame",)]
			if frame and constant(statement.count) == 16 and not is_local(statement.target):
				bases.add(statement.value[1])
			if not frame and constant(statement.count) == 16 and not is_local(statement.target) and \
					[factor for _, factor in statement.value[2]] == [16] and program.has_data(statement.value[1], 16):
				fixed.add(statement.value[1])
		previous = end
	tables = []
	letters = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
	for position, base in enumerate(sorted(bases)):
		rectangles = []
		at = base
		while all(at + n in (filled if at + n == base else joined) for n in (0, 4, 8, 12)) and (at == base or at not in bases):
			rectangles.append(tuple(filled[at + n] for n in (0, 4, 8, 12)))
			at += 16
		if rectangles:
			tables.append((base, "frames_%s" % (letters[position] if position < 26 else position), rectangles))
	for base in sorted(fixed):				# a table of the program's data: up to the next one, or to what is no rectangle
		rectangles = []
		at = base
		while program.has_data(at, 16) and (at == base or at not in fixed):
			left, top, right, bottom = struct.unpack("<4i", program.bytes(at, 16))
			if not (0 <= left < right <= 640 and 0 <= top < bottom <= 480):
				break
			rectangles.append((left, top, right, bottom))
			at += 16
		tables.append((base, "frames_at_%06X" % base, rectangles))
	return tables
