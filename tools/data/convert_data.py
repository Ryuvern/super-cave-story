#!/usr/bin/env python3
# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""Turns the original game's data (everything but pictures and sound) into the banks of the SNES ROM.

	convert_data.py --game <folder of the freeware game> --nxengine <nxengine-evo source> --out build/room/data

Writes one .bin per 64 KB bank, data.s and data.inc for the assembler, strings.en.json with every text and where it is used,
report.json with the place and size of every block, and dropped.txt with what is left out of the scripts.
formats.py holds the formats.
"""

import argparse
import json
import os

import credits
import limits
import script_code
import sleeping
import tsc
from formats import *
from layout import BANK_SIZE, Layout, far
from sources import FLAG_APPEAR, FLAG_DISAPPEAR, Game, NXEngine

FIRST_BANK = 0xC8				# where the data begin: pack.py looks for them there
EXTRA_PAGES = ("Head", "ArmsItem", "StageSelect")


def lookup(names, name):
	"""Position of a name in a list, without regard to case, as NXEngine's extractor does."""
	return [n.lower() for n in names].index(name.lower())


# ---------------------------------------------------------------------------------------------------------------------
# Scripts
# ---------------------------------------------------------------------------------------------------------------------

class Scripts:
	"""All script pages as lists of commands, dead parts removed, with the texts pulled out into numbered strings."""

	def __init__(self, game, stages, sizes):
		"""sizes: width and height of each stage's map."""
		files = [("Stage/%s.tsc" % s.file, game.read_stage(s.file + ".tsc")) for s in stages]
		files += [(n + ".tsc", game.read(n + ".tsc")) for n in EXTRA_PAGES]
		self.names = [name for name, _ in files]
		self.dropped = []
		self.strings, self.uses = {}, []
		self.pages = {}
		for page, (name, data) in enumerate(files):
			text = tsc.decrypt(data)
			events, notes = tsc.compile_nx(text)
			events, changes = tsc.as_original(os.path.basename(name)[:-4], text, events)
			events, ours = tsc.several_jars(os.path.basename(name)[:-4], events)
			changes += ours
			self.dropped += ["%s: %s" % (name, " ".join(map(str, n))) for n in notes] + ["%s %s" % (name, n) for n in changes]
			self.pages[page] = {}
			for number, script in events.items():
				script = [(op, tsc.centred(value) if op == tsc.TEXT else value) for op, value in script]
				live, dead = script_code.cut_dead_code(script)
				dead = [op for op in dead if op[0] != "END" and not script_code.is_line_ends(op)]
				if dead:
					self.dropped.append("%s #%04d: never reached: %s" % (name, number, dead))
				self.pages[page][number] = live
		limits.check_scripts(self.pages, self.names, PAGE_HEAD, sizes)
		states = script_code.box_states(self.pages, PAGE_HEAD)
		self.typed = {}			# (page, event): the text in front of its code, for the jumps that come there because their own event does not exist
		self.code = {}
		for page, events in self.pages.items():
			for number, script in events.items():
				ops = script_code.split_text(script_code.simplify(script, states[page, number]))
				self.code[page, number] = ops
				for name, value in ops:
					if name == script_code.TXT:
						self.number(value, "%s #%04d" % (self.names[page], number))
					elif name in script_code.JUMPS:
						self.jump_to_nothing(page, number, value[script_code.JUMPS[name]])

	def jump_to_nothing(self, page, number, event):
		"""A jump to an event that does not exist: the original goes on in the next one, behind the digits of its number as text."""
		place, digits = script_code.destination(self.pages, PAGE_HEAD, page, event)
		if digits is None and place[1] == event:
			return
		use = "%s #%04d" % (self.names[page], number)
		self.dropped.append("%s: jump to event %04d, which does not exist: goes on %s" % (use, event,
			"nowhere, the script ends" if digits is None else "in %04d, after its number as text" % digits))
		if digits is not None:
			self.typed[place] = script_code.encode_text([(tsc.TEXT, b"%04d" % digits)])
			self.number(self.typed[place], use + ", never seen")

	def number(self, text, use):
		"""The number of an encoded string; equal strings share one."""
		n = self.strings.setdefault(text, len(self.strings))
		if n == len(self.uses):
			self.uses.append([])
		self.uses[n].append(use)
		return n

	def build(self, base):
		"""The script block for the 16-bit address `base`: directory, event tables, code. Returns (bytes, pages)."""
		addresses, typed, at = {}, {}, base + 2 * PAGE_COUNT
		tables = {}
		for page, events in self.pages.items():
			tables[page] = at
			at += 2 + 4 * len(events)
		for key, ops in self.code.items():
			if key in self.typed:
				typed[key] = at
				at += script_code.size((script_code.TXT, ()))
			addresses[key] = at
			at += sum(map(script_code.size, ops))
		assert at <= BANK_SIZE
		out = bytearray().join(tables[p].to_bytes(2, "little") for p in range(PAGE_COUNT))
		for page, events in self.pages.items():
			numbers = sorted(events)
			out += len(numbers).to_bytes(2, "little")
			out += b"".join(n.to_bytes(2, "little") for n in numbers)
			out += b"".join(addresses[page, n].to_bytes(2, "little") for n in numbers)
		for (page, number), ops in self.code.items():
			def target(event):
				place, digits = script_code.destination(self.pages, PAGE_HEAD, page, event)
				return addresses[place] if digits is None else typed[place]
			if (page, number) in typed:
				out += script_code.encode((script_code.TXT, self.typed[page, number]), None, self.strings.__getitem__)
			assert base + len(out) == addresses[page, number]
			for op in ops:
				out += script_code.encode(op, target, self.strings.__getitem__)
		return bytes(out), tables


# ---------------------------------------------------------------------------------------------------------------------
# Texts of a language
# ---------------------------------------------------------------------------------------------------------------------

def readable(text):
	"""An encoded string as people read it: \\n for a line end, <NOD, <CLR and <NUM as in the original."""
	return "".join("<" + n if n != tsc.TEXT else v.decode("ascii").replace("\r", "\n") for n, v in script_code.decode_text(text))


def place_language(layout, code, strings, credit_commands):
	"""Texts and credits of one language in banks of their own. Returns the fields of its LANGUAGE record."""
	layout.new_bank()
	table = layout.place("text.%s.table" % code, bytes(3 * len(strings)))
	block = layout.place("text.%s.credits" % code, credits.encode(credit_commands, 0))
	layout.patch(block, credits.encode(credit_commands, block & 0xFFFF))
	addresses, pending, start = [], bytearray(), 0
	# Strings go in one block per bank: fill the current bank up, then start the next one
	for s in strings:
		bank = layout.banks[-1]
		if len(bank) + len(pending) + len(s) > BANK_SIZE:
			base = layout.place("text.%s.strings" % code, bytes(pending))
			addresses += [base + a for a in range_starts(strings[start:len(addresses) + count_of(pending)])]
			start, pending = len(addresses), bytearray()
			layout.new_bank()
			layout.banks.append(bytearray())
		pending += s
	base = layout.place("text.%s.strings" % code, bytes(pending))
	addresses += [base + a for a in range_starts(strings[start:])]
	layout.patch(table, b"".join(map(far, addresses)))
	return dict(strings=table, credits=block, encoding=ENCODING_BYTE)


def count_of(block):
	return block.count(script_code.TEXT_END)


def range_starts(strings):
	out, at = [], 0
	for s in strings:
		out.append(at)
		at += len(s)
	return out


# ---------------------------------------------------------------------------------------------------------------------
# Everything
# ---------------------------------------------------------------------------------------------------------------------

def object_records(entities):
	"""OBJECT records in the original's order, which is the order in which objects act. A row of empty entries is one word."""
	out, empty = b"", 0
	for e in entities:
		if not (e.type or e.id1 or e.id2 or e.flags):
			empty += 1
			continue
		if empty:
			out += (EMPTY + empty).to_bytes(2, "little")
			empty = 0
		condition = COND_APPEAR if e.flags & FLAG_APPEAR else COND_DISAPPEAR if e.flags & FLAG_DISAPPEAR else COND_NONE
		out += pack(OBJECT, dict(x=e.x * 16, y=e.y * 16, id1=e.id1, id2=e.id2, type=e.type | condition << 14, flags=e.flags))
	return out + b"\xFF\xFF", len(entities)		# empty ones at the end: nobody comes behind them


def type_records(engine, npcs):
	out = b""
	for number, p in enumerate(engine.object_properties(npcs)):
		sprite = engine.sprite_list[p["sprite"]]
		kind, wake_x, wake_y = sleeping.CLASSES.get(number, (sleeping.SLEEP_NEVER, 0, 0))
		out += pack(TYPE, dict(p, spawn_x=sprite.spawn[0], spawn_y=sprite.spawn[1], sleep=kind, wake_x=wake_x, wake_y=wake_y))
	return out


def weapon_table(game, engine):
	"""NXEngine's table with the experience of the original (0x493660): the Blade needs 30 and 60, not 15 and 18."""
	return [dict(w, xp=xp) for w, xp in zip(engine.weapon_table().values(), game.weapon_experience(), strict=True)]


def convert(args):
	game, engine = Game(args.game), NXEngine(args.nxengine)
	stages = game.stages()
	maps_of = [game.map(s.file) for s in stages]
	scripts = Scripts(game, stages, [(m.width, m.height) for m in maps_of])
	for s, m in zip(stages, maps_of):
		limits.check_room(s, m, game.entities(s.file))
	captions = [scripts.number(s.caption.encode("ascii") + b"\0", "name of stage %d" % i) for i, s in enumerate(stages)]
	credit_commands, rest = credits.parse(tsc.decrypt(game.read("Credit.tsc")))
	limits.check_credits(credit_commands)
	scripts.dropped.append("Credit.tsc: %d bytes after the end: %r" % (len(rest), rest))

	layout = Layout(FIRST_BANK)
	header = layout.place("header", bytes(record_size(HEADER)), 32)
	stage_table = layout.place("stages", bytes(record_size(STAGE) * len(stages)), 32)
	layout.beside["types"] = type_records(engine, game.npc_table())
	weapons = layout.place("weapons", b"".join(pack(WEAPON, dict(xp1=w["xp"][0], xp2=w["xp"][1], xp3=w["xp"][2], ammo=w["ammo"],
		fire=w["fire"], recharge=w["recharge"])) for w in weapon_table(game, engine)), 16)
	fields = ("sprite", "level", "frame", "star", "ttl", "damage", "speed", "setup", "sound")
	layout.beside["bullets"] = b"".join(pack(BULLET, dict(zip(fields, b[1:], strict=True))) for b in engine.bullet_table())
	layout.beside["tilekey"] = b"".join(v.to_bytes(2, "little") for v in engine.tilekey)
	tilesets = layout.place("tilesets", b"".join(game.read_stage(n + ".pxa") for n in engine.tilesets), 256)
	languages = layout.place("languages", bytes(record_size(LANGUAGE)), 8)

	size = len(scripts.build(0)[0])
	scripts_at = layout.place("scripts", bytes(size), BANK_SIZE)		# they begin their bank: the interpreter's X is a place in the bank, and it reads DATA_SCRIPTS,x
	block, pages = scripts.build(scripts_at & 0xFFFF)
	layout.patch(scripts_at, block)

	maps, objects = {}, {}
	for i, s in sorted(enumerate(stages), key=lambda x: -len(game.map(x[1].file).blocks)):		# largest first: fewer gaps
		if s.file.lower() not in maps:
			m = game.map(s.file)
			maps[s.file.lower()] = layout.place("map." + s.file, m.width.to_bytes(2, "little") + m.height.to_bytes(2, "little") + m.blocks)
			data, n = object_records(game.entities(s.file))
			objects[s.file.lower()] = layout.place("objects." + s.file, data), n
	table = b""
	for i, s in enumerate(stages):
		m, key = game.map(s.file), s.file.lower()
		# The boss's parts lie behind the blocks, from $41:3000
		assert not s.boss or m.width * m.height <= 0x3000, "%s: %d blocks are too many for a room with a boss" % (s.file, m.width * m.height)
		table += pack(STAGE, dict(map=maps[key], tileset=lookup(engine.tilesets, s.tileset), objects=objects[key][0],
			backdrop=lookup(engine.backdrops, s.backdrop), scripts=(scripts_at & 0xFF0000) | pages[i], scroll=s.scroll, boss=s.boss,
			npcset1=lookup(engine.npcsets, s.npcset1), npcset2=lookup(engine.npcsets, s.npcset2), width=m.width, height=m.height,
			count=objects[key][1], caption=captions[i] * script_code.TXT_STEP))
	layout.patch(stage_table, table)

	strings = list(scripts.strings)
	layout.patch(languages, pack(LANGUAGE, place_language(layout, "en", strings, credit_commands)))		# the game has one language
	layout.patch(header, pack(HEADER, dict(magic=MAGIC, stages=stage_table, tilesets=tilesets, scripts=scripts_at, languages=languages, weapons=weapons, language_count=1)))
	assert set(layout.beside) == set(BESIDE)
	return layout, scripts, engine, stages


# ---------------------------------------------------------------------------------------------------------------------
# Output
# ---------------------------------------------------------------------------------------------------------------------

def assembler_name(command):
	"""A script command as part of a name in the assembler."""
	return command.replace("+", "_ADD").replace("-", "_SUB")


def write_assembler_files(out, layout, engine):
	banks = ['; Made by tools/data/convert_data.py. One segment per 64 KB bank.']
	for i in range(len(layout.banks)):
		number = layout.first_bank + i
		banks += ['.segment "DATA_%02X"' % number, '\t.incbin "bank_%02x.bin"' % number]
	open(os.path.join(out, "data.s"), "w").write("\n".join(banks) + "\n")

	inc = ["; Made by tools/data/convert_data.py.", "", "; Where the blocks are"]
	inc += ["DATA_%-20s= $%06X" % (name.upper(), at) for name, at, _ in layout.blocks if "." not in name]
	for name, record in RECORDS.items():
		inc += ["", "; %s record" % name.capitalize()]
		inc += ["%s_%-20s= %d" % (name, field.upper(), at) for field, at in offsets(record).items()]
		inc.append("%s_%-20s= %d" % (name, "SIZE", record_size(record)))
	inc += ["", "; Script commands"] + ["OP_%-20s= %d" % (assembler_name(n), v) for n, v in script_code.OPCODES.items()]
	inc += ["", "; Bytes that each script command takes, with its number"]
	inc += ["OPSIZE_%-16s= %d" % (assembler_name(n), script_code.size((n, ()))) for n in script_code.OPCODES]
	inc += ["", "; Codes inside a text"] + ["TEXT_%-20s= %d" % (n, getattr(script_code, "TEXT_" + n)) for n in ("END", "CR", "NOD", "CLR", "NUM")]
	inc += ["", "; Commands of the credits"] + ["CREDIT_%-20s= %d" % (n, v[0]) for n, v in CREDITS.items()]
	inc += ["", "; Object conditions, bits 14-15 of the type"] + ["COND_%-20s= %d << 14" % (n, globals()["COND_" + n]) for n in ("NONE", "APPEAR", "DISAPPEAR")]
	inc += ["", "; Sleep classes"] + ["%-20s= %d" % (n, v) for n, v in vars(sleeping).items() if n.startswith("SLEEP_")]
	inc += ["", "; Object types"] + ["%-32s= %d" % x for x in sorted(engine.objects.items(), key=lambda x: x[1])]
	open(os.path.join(out, "data.inc"), "w").write("\n".join(inc) + "\n")


def main():
	p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
	p.add_argument("--game", required=True)
	p.add_argument("--nxengine", required=True)
	p.add_argument("--out", required=True)
	args = p.parse_args()
	layout, scripts, engine, stages = convert(args)
	os.makedirs(args.out, exist_ok=True)
	for i, bank in enumerate(layout.banks):
		open(os.path.join(args.out, "bank_%02x.bin" % (layout.first_bank + i)), "wb").write(bank)
	for name, table in layout.beside.items():
		open(os.path.join(args.out, name + ".bin"), "wb").write(table)
	write_assembler_files(args.out, layout, engine)
	texts = [dict(number=n, uses=scripts.uses[n], text=readable(t)) for t, n in scripts.strings.items()]
	json.dump(dict(language="en", strings=texts), open(os.path.join(args.out, "strings.en.json"), "w"), indent="\t")
	json.dump(dict(first_bank=layout.first_bank, banks=[len(b) for b in layout.banks], blocks=layout.blocks,
		tilesets=engine.tilesets, backdrops=engine.backdrops, npcsets=engine.npcsets, stages=[s.file for s in stages]),
		open(os.path.join(args.out, "report.json"), "w"), indent="\t")
	open(os.path.join(args.out, "dropped.txt"), "w").write("\n".join(scripts.dropped) + "\n")
	for i, b in enumerate(layout.banks):
		print("bank $%02X: %5d bytes" % (layout.first_bank + i, len(b)))
	print("total %d bytes, %d strings" % (sum(map(len, layout.banks)), len(scripts.strings)))


if __name__ == "__main__":
	main()
