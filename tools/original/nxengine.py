# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Finds in NXEngine's source which routine belongs to an object type, and where it is written."""

import glob
import os
import re

KINDS = ("ONTICK", "AFTERMOVE", "ONSPAWN", "ONDEATH")
MACROS = {"GENERIC_NPC": "ai_generic_npc", "GENERIC_NPC_NOFACEPLAYER": "ai_generic_npc_nofaceplayer"}	# ai/stdai.h
BOSSES = {1: ("OmegaBoss", "omega"), 2: ("BalfrogBoss", "balfrog"), 3: ("XBoss", "x"), 4: ("CoreBoss", "core"),
	5: ("IronheadBoss", "ironhead"), 6: ("SistersBoss", "sisters"), 7: ("UDCoreBoss", "undead_core"), 8: ("HeavyPress", "heavypress"),
	9: ("BallosBoss", "ballos")}	# stageboss.h and stageboss.cpp
SHOTS = {1: ("snake.cpp", "Snake"), 4: ("polar_mgun.cpp", "Polar Star"), 7: ("fireball.cpp", "Fireball"), 10: ("polar_mgun.cpp", "Machine Gun"),
	13: ("missile.cpp", "Missile Launcher"), 16: ("missile.cpp", "missile explosion"), 19: ("bubbler.cpp", "Bubbler"),
	22: ("bubbler.cpp", "Bubbler thorn"), 23: ("blade.cpp", "Blade slash"), 24: ("", "falling spike that hurts objects"),
	25: ("blade.cpp", "Blade"), 28: ("missile.cpp", "Super Missile Launcher"), 31: ("missile.cpp", "super missile explosion"),
	34: ("nemesis.cpp", "Nemesis"), 37: ("spur.cpp", "Spur"), 40: ("spur.cpp", "Spur trail"), 43: ("nemesis.cpp", "Curly's Nemesis"),
	44: ("", "hits everything on the screen"), 45: ("whimstar.cpp", "Whimsical Star")}


def source_folder():
	"""$NXENGINE: the folder src of nxengine-evo. None without it: then nothing here knows NXEngine's names."""
	folder = os.environ.get("NXENGINE", "")
	return folder if folder and os.path.exists(os.path.join(folder, "object.h")) else None


def without_comments(text):
	return re.sub(r"/\*.*?\*/|//[^\n]*", lambda m: re.sub(r"[^\n]", " ", m.group(0)), text, flags=re.S)


class NXEngine:
	def __init__(self):
		self.folder = source_folder()
		self.names = {}		# number -> name without OBJ_
		self.routines = {}	# number -> [(kind, routine, file, line of the assignment)]
		self.places = {}	# routine -> (file, line)
		if self.folder:
			self.read()

	def read(self):
		numbers = {}
		with open(os.path.join(self.folder, "object.h")) as file:
			for name, number in re.findall(r"^#define OBJ_(\w+)\s+(\d+)", file.read(), re.M):
				numbers["OBJ_" + name] = int(number)
				self.names.setdefault(int(number), name)
		for path in sorted(glob.glob(os.path.join(self.folder, "ai", "**", "*.cpp"), recursive=True)):
			with open(path, encoding="utf-8", errors="replace") as file:
				text = without_comments(file.read())
			short = os.path.relpath(path, self.folder)
			for match in re.finditer(r"\b(%s)\(\s*(\w+)\s*,\s*(\w+)\s*\)" % "|".join(KINDS), text):
				number = numbers.get(match.group(2))
				if number is not None:
					self.routines.setdefault(number, []).append((match.group(1), match.group(3), short, text.count("\n", 0, match.start()) + 1))
			for match in re.finditer(r"\b(%s)\(\s*(\w+)\s*\)" % "|".join(MACROS), text):
				number = numbers.get(match.group(2))
				if number is not None:
					line = text.count("\n", 0, match.start()) + 1
					self.routines.setdefault(number, []).append(("ONTICK", MACROS[match.group(1)], short, line))
					self.routines[number].append(("ONSPAWN", "onspawn_generic_npc", short, line))
			for match in re.finditer(r"^(?:static )?(?:void|bool|int|Object \*|Object\*) ?([\w:]+)\(([^;{)]*)\)\s*\{", text, re.M):
				self.places.setdefault(match.group(1), (short, text.count("\n", 0, match.start()) + 1))

	def describe(self, number):
		"""One line for each routine of the object type."""
		lines = []
		for kind, routine, short, line in self.routines.get(number, []):
			place = self.places.get(routine)
			where = "%s:%d" % place if place else "definition not found"
			lines.append("%s %s, %s (assigned at %s:%d)" % (kind.lower(), routine, where, short, line))
		if not lines and number in self.names:
			lines.append("no routine; the name OBJ_%s stands in %s" % (self.names[number], ", ".join(self.mentions(number)) or "no other file"))
		return lines

	def mentions(self, number):
		"""Files that name an object type without a routine: credits, scenery, code outside ai/."""
		if not hasattr(self, "texts"):
			self.texts = {}
			for path in sorted(glob.glob(os.path.join(self.folder, "**", "*.cpp"), recursive=True)):
				with open(path, encoding="utf-8", errors="replace") as file:
					self.texts[os.path.relpath(path, self.folder)] = without_comments(file.read())
		word = re.compile(r"\bOBJ_%s\b" % self.names[number])
		return [short for short, text in self.texts.items() if not short.startswith("autogen") and word.search(text)]
