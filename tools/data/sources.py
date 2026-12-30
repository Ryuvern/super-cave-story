# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""Reads the original game's files and the tables of NXEngine that the converter needs."""

import os
import re
import struct
from collections import namedtuple

STAGE_COUNT = 95
STAGE_TABLE = 0x937B0			# in Doukutsu.exe; from NXEngine's extractstages.cpp
STAGE_RECORD = 200
PRESENTS = 0x140FE			# in the routine that writes a room's name (0x4140F0): code that puts 24 letters down one after the other, each one lower than it is
PRESENTS_NAME = "u"			# ... which stand there in the place of this name: that of the opening's room, 72
WEAPON_EXPERIENCE = 0x93660		# 0x493660 in the running program: three numbers for each weapon, what its levels need
WEAPON_COUNT = 14
NPC_COUNT = 361
SMOKE_AMOUNTS = (0, 3, 7, 12)		# smoke clouds at death for the four size codes of npc.tbl (ai.cpp)

Stage = namedtuple("Stage", "tileset file scroll backdrop npcset1 npcset2 boss caption")
Map = namedtuple("Map", "width height blocks")
Entity = namedtuple("Entity", "x y id1 id2 type flags")
Npc = namedtuple("Npc", "flags hp surf dead_sound hit_sound size xp damage hit view")
Sprite = namedtuple("Sprite", "w h sheet nframes ndirs bbox solidbox spawn block_l block_r block_u block_d")

FLAG_APPEAR = 0x0800			# object is there only while its flag is set
FLAG_DISAPPEAR = 0x4000			# object is there only while its flag is clear


def c_string(data):
	return data.split(b"\0")[0].decode("latin1")


class Game:
	"""The folder of the original freeware game."""

	def __init__(self, folder):
		self.data = os.path.join(folder, "data")
		self.stage_files = {f.lower(): f for f in os.listdir(os.path.join(self.data, "Stage"))}
		self.exe = open(os.path.join(folder, "Doukutsu.exe"), "rb").read()

	def read(self, name):
		return open(os.path.join(self.data, name), "rb").read()

	def read_stage(self, name):
		"""A file of data/Stage, found without regard to case, as on Windows."""
		return self.read(os.path.join("Stage", self.stage_files[name.lower()]))

	def stages(self):
		out = []
		for i in range(STAGE_COUNT):
			r = self.exe[STAGE_TABLE + i * STAGE_RECORD:][:STAGE_RECORD]
			out.append(Stage(c_string(r[0:32]), c_string(r[32:64]), struct.unpack("<i", r[64:68])[0],
				c_string(r[68:100]), c_string(r[100:132]), c_string(r[132:164]), r[164], self.name_shown(c_string(r[165:200]))))
		return out

	def name_shown(self, name):
		"""The name of a room as the screen has it: the table's, but for the opening, where it is "Studio Pixel presents". The blanks in front of these words, which
		move them right of the middle, are left out: ours stand in the middle by themselves."""
		if name != PRESENTS_NAME:
			return name
		code = [self.exe[PRESENTS + 4 * i:][:4] for i in range(24)]
		assert all(c[:2] == b"\xC6\x45" for c in code)		# mov byte [ebp - n], letter
		return c_string(bytes(c[3] + 1 & 0xFF for c in code)).strip()

	def weapon_experience(self):
		"""Of each weapon the experience that fills its levels 1 to 3."""
		return [struct.unpack_from("<3i", self.exe, WEAPON_EXPERIENCE + 12 * i) for i in range(WEAPON_COUNT)]

	def map(self, name):
		d = self.read_stage(name + ".pxm")
		assert d[:3] == b"PXM"
		w, h = struct.unpack("<HH", d[4:8])
		assert len(d) == 8 + w * h, name
		return Map(w, h, d[8:])

	def entities(self, name):
		d = self.read_stage(name + ".pxe")
		assert d[:3] == b"PXE"
		n = struct.unpack("<I", d[4:8])[0]
		assert len(d) == 8 + 12 * n, name
		return [Entity(*struct.unpack("<6H", d[8 + 12 * i:20 + 12 * i])) for i in range(n)]

	def npc_table(self):
		return parse_npc_table(self.read("npc.tbl"))


def parse_npc_table(d):
	"""npc.tbl holds one column after the other: 24 bytes for each of 361 types."""
	n = NPC_COUNT
	assert len(d) == n * 24
	col, pos = [], 0
	for fmt, size in (("H", 2), ("H", 2), ("B", 1), ("B", 1), ("B", 1), ("B", 1), ("I", 4), ("I", 4)):
		col.append(struct.unpack("<%d%s" % (n, fmt), d[pos:pos + n * size]))
		pos += n * size
	for _ in range(2):
		col.append([tuple(d[pos + 4 * i:pos + 4 * i + 4]) for i in range(n)])
		pos += 4 * n
	return [Npc(*row) for row in zip(*col)]


class NXEngine:
	"""Tables out of NXEngine's source: object names, sprites, and what it changes in npc.tbl."""

	def __init__(self, folder):
		self.src = os.path.join(folder, "src")
		self.objects = self._defines("object.h", "OBJ_")
		self.sprites = self._defines("autogen/sprites.h", "SPR_")
		self.sounds = {k: int(v) for k, v in re.findall(r"^\s*(SND_\w+)\s*=\s*(\d+)", self.text("sound/SoundManager.h"), re.M)}
		self.nxflags = self._defines("game.h", "NXFLAG_")
		self.flags = self._defines("game.h", "FLAG_")
		self.weapons = {k: int(v) for k, v in re.findall(r"(WPN_\w+)\s*=\s*(\d+)", self.text("p_arms.h"))}
		self.bullets = re.findall(r"\b(B_\w+),", self.text("p_arms.h"))
		names = self.text("stagedata.cpp").split("tileset_names")
		self.backdrops = re.findall(r'"(\w+)"', names[0])
		self.tilesets = re.findall(r'"(\w+)"', names[1])
		sets = self.text("extract/extractstages.cpp").split("npcsetnames[]")[1].split("NULL")[0]
		self.npcsets = re.findall(r'"(\w+)"', sets)
		self.sprite_list = self._sif(open(os.path.join(folder, "data", "sprites.sif"), "rb").read())
		self.tilekey = struct.unpack("<256I", open(os.path.join(folder, "data", "tilekey.dat"), "rb").read()[:1024])

	def text(self, name):
		return open(os.path.join(self.src, name), encoding="latin1").read()

	def _defines(self, name, prefix):
		out = {}
		for key, value in re.findall(r"^#define\s+(%s\w+)\s+(0x[0-9A-Fa-f]+|\d+)" % prefix, self.text(name), re.M):
			out[key] = int(value, 0)
		return out

	@staticmethod
	def _sif(d):
		"""Read the sprite section of sprites.sif (sectSprites.cpp). Frames are skipped."""
		for i in range(d[4]):
			kind, offset, _ = struct.unpack("<BII", d[5 + 9 * i:14 + 9 * i])
			if kind == 2:			# SIF_SECTION_SPRITES
				break
		pos = offset

		def u8():
			nonlocal pos
			pos += 1
			return d[pos - 1]

		def s16(n):
			nonlocal pos
			pos += 2 * n
			return struct.unpack("<%dh" % n, d[pos - 2 * n:pos])

		out = []
		for _ in range(s16(1)[0]):
			w, h, sheet, nframes, ndirs = u8(), u8(), u8(), u8(), u8()
			bbox = [s16(4) for _ in range(ndirs)]
			solid, spawn = s16(4), s16(2)
			points = []
			for _ in range(4):
				points.append([s16(2) for _ in range(u8())])
			for _ in range(nframes * ndirs):
				s16(2)
				while True:
					field = u8()
					if field == 0:
						break
					s16(4 if field == 4 else 2)
			out.append(Sprite(w, h, sheet, nframes, ndirs, bbox, solid, spawn, *points))
		return out

	def object_properties(self, npcs):
		"""NXEngine's objprop array after start-up, as a list of dicts, for every object number it names.

		Order as in Game::init: AssignSprites and AssignExtraSprites, then npc.tbl, then the corrections in ai_init
		and the INITFUNC blocks of the files in its src/ai. npc.tbl overwrites whatever AssignExtraSprites set in its columns, so that only holds for types above 360.
		"""
		count = max(self.objects.values()) + 1
		props = [dict(sprite=0, nxflags=0, shaketime=16, flags=0, hp=0, xp=0, damage=0, surf=0, dead_sound=0,
			hit_sound=0, smoke=0, hit=(0, 0, 0, 0), view=(0, 0, 0, 0)) for _ in range(count)]
		fields = {"sprite": "sprite", "defaultnxflags": "nxflags", "shaketime": "shaketime", "defaultflags": "flags",
			"initial_hp": "hp", "xponkill": "xp", "damage": "damage", "death_sound": "dead_sound", "hurt_sound": "hit_sound",
			"death_smoke_amt": "smoke"}
		symbols = {**self.sprites, **self.nxflags, **self.flags, **self.sounds}
		for name, sprite in re.findall(r"ASSIGN_SPRITE\((OBJ_\w+), (\w+)\)", self.text("autogen/AssignSprites.cpp")):
			props[self.objects[name]]["sprite"] = self.sprites[sprite]
		extra = self.text("game.cpp").split("void AssignExtraSprites(void)\n{")[1].split("\n}")[0].split("#ifdef DEBUG")[0]
		def assign(code):
			for name, field, op, value in re.findall(r"^\s*objprop\[(OBJ_\w+)\]\.(\w+)\s*(\|?=)\s*([^;=]+);", code, re.M):
				number = eval(value.replace("NXE::Sound::SFX::", ""), {}, _Symbols(symbols, self.text("game.h")))
				p, field = props[self.objects[name]], fields[field]
				p[field] = p[field] | number if op == "|=" else number

		assign(extra)
		for i, r in enumerate(npcs):
			props[i].update(flags=r.flags, hp=r.hp, xp=r.xp, damage=r.damage, surf=r.surf, dead_sound=r.dead_sound,
				hit_sound=r.hit_sound, smoke=SMOKE_AMOUNTS[r.size], hit=r.hit, view=r.view)
		self.changed = [self.objects[n] for n in ("OBJ_NULL", "OBJ_SKULLHEAD_CARRIED", "OBJ_POLISH")]
		null, carried, polish = self.changed
		props[null]["flags"] = 0
		props[carried].update(props[self.objects["OBJ_SKULLHEAD"]])
		props[polish].update(hp=24, dead_sound=self.sounds["SND_FUNNY_EXPLODE"])
		for folder, _, names in sorted(os.walk(os.path.join(self.src, "ai"))):
			for name in sorted(n for n in names if n.endswith(".cpp")):
				for body in re.findall(r"^INITFUNC\(AIRoutines\)\s*\{(.*?)^\}", open(os.path.join(folder, name), encoding="latin1").read(), re.M | re.S):
					assign(body)
		return props

	def bullet_table(self):
		"""bullet_table of p_arms.cpp: (name, sprite, level, frame, star, ttl, damage, speed, setup, sound)."""
		body = self.text("p_arms.cpp").split("bullet_table[] = {")[1].split("\n    {0,")[0]
		rows = []
		for row in re.findall(r"^\s*\{(SPR_[^}]+)\}", body, re.M):
			f = [x.strip() for x in row.split(",")]
			rows.append([self.sprites[f[0]]] + [int(x, 0) for x in f[1:8]] + [self.sounds[f[8].split("::")[-1]]])
		return [(n, *r) for n, r in zip([b for b in self.bullets if b != "B_LAST"], rows, strict=True)]

	def weapon_table(self):
		"""Experience per level, first ammunition, fire and recharge delays (PInitFirstTime in player.cpp)."""
		text = self.text("player.cpp")
		out = {w: dict(xp=(0, 0, 0), ammo=0, fire=(0, 0, 0), recharge=(0, 0, 0)) for w in range(self.weapons["WPN_COUNT"])}
		for name, args in re.findall(r"InitWeapon\((WPN_\w+), ([\d, ]+)\)", text):
			n = [int(x) for x in args.split(",")]
			out[self.weapons[name]].update(xp=tuple(n[:3]), ammo=n[3] if len(n) > 3 else 0)
		for name, what, args in re.findall(r"weapons\[(WPN_\w+)\]\.Set(Fire|Recharge)Rate\(([\d, ]+)\)", text):
			out[self.weapons[name]][what.lower()] = tuple(int(x) for x in args.split(","))
		return out


class _Symbols(dict):
	"""Names for eval: the given table, and macros of game.h that combine other names."""

	def __init__(self, table, header):
		super().__init__(table)
		self.header = header

	def __missing__(self, name):
		value = re.search(r"#define\s+%s\s+(\(.*\))" % name, self.header)
		if not value:
			raise KeyError(name)
		return eval(value[1], {}, self)
