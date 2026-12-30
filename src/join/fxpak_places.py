#!/usr/bin/env python3
# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Does anything do what the FXPak Pro does not do? Without running it: the finished cartridge, instruction by instruction.

	fxpak_places.py CARTRIDGE.dbg		the cartridge beside it (ld65 --dbgfile; src/join/build.sh makes and asks at the end of every build)

Two things stop the game on a console with an FXPak Pro: the SA-1's DMA from the ROM to on-chip RAM writes every second byte only, and an
access of 16 bits to the bit map view (banks $60 to $6F, or the window at $6000 when BMAP says so) reaches one entry. A third:
EOR (direct,x) also writes over the place that it reads. None of them may be in the game. A fourth rule is no fault yet: the windows at $6000
of both processors never show block 0, the saved games, nor block 16 and up, where a board with 128 KB shows the same bytes again.

The linker's debug file knows each instruction that the assembler made, also those out of macros and of generated files, and the cartridge has its bytes. An access
to the view has to be behind SEP #$20 and not behind REP #$20: what the last of them says before it, or an immediate operand of 8 bits, and no jump in
between. Where that cannot be told, it is a fault too. What this cannot see is an address that is only made while the game runs.
Exit code 0 only when something was looked at and nothing is wrong."""
import re
import sys
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
MNEMONICS = set("""adc and asl bcc bcs beq bge bit blt bmi bne bpl bra brk brl bvc bvs clc cld cli clv cmp cop cpa cpx cpy dea dec dex dey eor ina inc inx iny jml jmp jsl jsr lda ldx ldy lsr
	mvn mvp nop ora pea pei per pha phb phd phk php phx phy pla plb pld plp plx ply rep rol ror rti rtl rts sbc sec sed sei sep sta stp stx sty stz swa tad tas tax tay tcd tcs tda tdc trb tsa
	tsb tsc tsx txa txs txy tya tyx wai wdm xba xce""".split())
ENDS = {0x80, 0x82, 0x4C, 0x5C, 0x6C, 0x7C, 0xDC, 0x60, 0x6B, 0x40}	# nothing falls through these
BY_A = {0x09, 0x29, 0x49, 0x69, 0x89, 0xA9, 0xC9, 0xE9}			# an operand as wide as A
BY_DB = {op for op in range(256) if op & 0x1F in (0x0D, 0x1D, 0x19, 0x12, 0x11, 0x01, 0x13)} | {0x0C, 0x1C, 0x2C, 0x3C, 0x9C, 0x9E, 0x0E, 0x1E, 0x2E, 0x3E, 0x4E, 0x5E, 0x6E, 0x7E, 0xCE, 0xDE, 0xEE, 0xFE}
INDEX_BY_DB = {0x8C, 0x8E, 0xAC, 0xAE, 0xBC, 0xBE, 0xCC, 0xEC}		# stx, sty, ldx, ldy, cpx, cpy
CHANGES_A = {0xA5, 0xA9, 0xAD, 0xAF, 0xB5, 0xBD, 0xBF, 0xB9, 0xA1, 0xA3, 0xA7, 0xB1, 0xB2, 0xB3, 0xB7, 0x68, 0x8A, 0x98, 0x3B, 0x7B, 0xEB, 0x1A, 0x3A, 0x0A, 0x4A, 0x2A, 0x6A, 0x29, 0x09, 0x49, 0x69, 0xE9}
LOADS_A = {0xAD, 0xAF, 0xB9, 0xBD, 0xBF}
EOR_INDEXED_INDIRECT = 0x41
ONLY_ONE = b"\x29\x03\x00"			# AND #$0003: the FXPak's lower byte is right, and rubbish in the upper one is gone
TEXT = re.compile(r"^\s*(?:@?\w+:(?!=)|:)?\s*(\w+)\b")
DCNT, BMAP = 0x2230, 0x2225
VIEW = range(0x60, 0x70)
BLOCKS = range(1, 16)				# of 8 KB for the windows ($2224, $2225): 0 are the saved games, and with 128 KB 16 shows them once more


def long_view(op, low, high, bank):
	"""Does this address with 24 bits lead into the view? With an index one in front of it may, too (BITS - 1,x)."""
	return op & 0x0F == 0x0F and (bank in VIEW or bank == 0x5F and op & 0x10 and high >= 0x80)


class Program:
	"""Every instruction of the cartridge: self.code = [(place in the file, address, size, source line)], in the file's order."""

	def __init__(self, dbg):
		files, segments, spans, lines = {}, {}, {}, []
		for row in dbg.open():
			kind, _, rest = row.partition("\t")
			if kind == "span":
				f = rest.split(",", 4)
				spans[int(f[0][3:])] = int(f[1][4:]), int(f[2][6:]), int(f[3][5:])
			elif kind == "line":
				if ",span=" in rest:
					f = dict(part.split("=", 1) for part in rest.strip().split(","))
					lines.append((int(f.get("count", 0)), int(f["file"]), int(f["line"]), f["span"]))
			elif kind == "seg":
				f = dict(part.split("=", 1) for part in rest.strip().split(","))
				if "ooffs" in f:
					segments[int(f["id"])] = int(f["start"], 16), int(f["ooffs"])
			elif kind == "file":
				f = re.match(r'id=(\d+),name="([^"]*)"', rest)
				files[int(f[1])] = f[2]
		texts, self.files = {}, files

		def instruction(file, line):
			if file not in texts:
				path = Path(files[file])
				texts[file] = path.read_text(errors="replace").splitlines() if path.exists() and path.suffix in (".s", ".inc") else []
				if not texts[file] and path.suffix in (".s", ".inc") and not path.exists():
					sys.exit(f"BAD: {files[file]} is not there, so nobody knows what is an instruction in it")
			text = texts[file][line - 1] if line <= len(texts[file]) else ""
			found = TEXT.match(text)
			return found and found[1].lower() in MNEMONICS and text.strip()
		best = {}
		for count, file, line, places in lines:
			text = instruction(file, line)
			if not text:
				continue
			for span in map(int, places.split("+")):
				segment, start, size = spans[span]
				if segment not in segments or size > 4:
					continue
				if size < 3 and re.search(r"\bmv[np]\b", text.split(";")[0], re.I):		# with #^ in front of its banks ca65 notes it in two pieces
					if size == 2:
						continue
					size = 3
				address, offset = segments[segment]
				at = offset + start
				if at not in best or count > best[at][0]:
					best[at] = count, address + start, size, file, line, text
		self.code = [(at, *best[at][1:]) for at in sorted(best)]

	def where(self, n):
		at, address, size, file, line, text = self.code[n]
		return f"${address:06X} {self.files[file].replace(str(ROOT) + '/', '')}:{line}: {text}"


def judge(program, rom):
	"""[(what is wrong, instruction's number)], and what there was to look at"""
	code, bad, seen = program.code, [], Counter()
	wide, before = None, None		# A has 16 bits, before instruction n; None = unknown
	widths = []
	for at, address, size, *_ in code:
		op = rom[at]
		if before is not None and at != before:
			wide = None		# data in between
		widths.append(wide)
		if op == 0xE2 and rom[at + 1] & 0x20:
			wide = False
		elif op == 0xC2 and rom[at + 1] & 0x20:
			wide = True
		elif op in BY_A and size > 1:
			if wide is not None and wide != (size == 3):
				bad.append(("SEP or REP says another width than the operand has", len(widths) - 1))
			wide = size == 3
		elif op in ENDS or op == 0x28:
			wide = None
		before = at + size

	def width(n):
		"""... and where nothing in front of it says it: does something behind it, before the width may change?"""
		if widths[n] is not None:
			return widths[n]
		for m in range(n + 1, min(n + 12, len(code))):
			at, _, size, *_ = code[m]
			if at != code[m - 1][0] + code[m - 1][2] or rom[at] in (0xE2, 0xC2, 0x28):
				return None
			if rom[at] in BY_A and size > 1:
				return size == 3
			if rom[code[m - 1][0]] in ENDS:
				return None
		return None

	def stored(n):
		"""The constant that this store writes, or None"""
		op = rom[code[n][0]]
		if op in (0x9C, 0x64):
			return 0
		loads = {0x8D: 0xA9, 0x8F: 0xA9, 0x85: 0xA9, 0x8E: 0xA2, 0x86: 0xA2, 0x8C: 0xA0, 0x84: 0xA0}
		if op not in loads:
			return None
		for m in range(n - 1, max(n - 16, -1), -1):
			at, _, size, *_ = code[m]
			if rom[at] == loads[op] and size > 1:
				return int.from_bytes(rom[at + 1:at + size], "little")
			if loads[op] == 0xA9 and rom[at] in CHANGES_A or loads[op] == 0xA2 and rom[at] in (0xA6, 0xAE, 0xAA, 0xBE, 0xE8, 0xCA, 0xFA, 0xBA, 0x9B, 0xB6, 0xBB) or loads[op] == 0xA0 and rom[at] in (0xA4, 0xAC, 0xA8, 0xBC, 0xC8, 0x88, 0x7A, 0xB4, 0x9B):
				return None
		return None

	def sixteen(n, what):
		w = width(n)
		if w is True and rom[code[n][0]] in LOADS_A and rom[code[n][0] + code[n][2]:code[n][0] + code[n][2] + 3] == ONLY_ONE:
			seen["reads whose upper byte AND #$0003 takes away at once"] += 1
		elif w is not False:
			bad.append((f"{what} with 16 bits" if w else f"{what}, and it cannot be told whether with 8 bits", n))
	for n, (at, address, size, file, line, text) in enumerate(code):
		op = rom[at]
		if op == EOR_INDEXED_INDIRECT:
			bad.append(("EOR (direct,x), which writes too on the FXPak Pro", n))
		if size == 4 and long_view(op, *rom[at + 1:at + 4]):
			seen["accesses to the bit map view"] += 1
			sixteen(n, "the bit map view")
		if (op == 0xF4 and rom[at + 1] in VIEW and rom[at + 2] in VIEW and n + 1 < len(code) and rom[code[n + 1][0]] == 0xAB) or (op in (0xA9, 0xA2, 0xA0) and size == 2 and rom[at + 1] in VIEW and any(rom[code[m][0]] == 0xAB for m in range(n + 1, min(n + 4, len(code))))):
			seen["places that make the view the data bank"] += 1
			m, banks = n + 1, 0
			while m < len(code) and m < n + 60:
				other = rom[code[m][0]]
				if other == 0xAB:
					banks += 1
					if banks > (2 if op == 0xF4 else 1):
						break
				elif banks:
					if other in INDEX_BY_DB:
						bad.append(("the bit map view with an index register", m))
					elif other in BY_DB:
						seen["accesses to the bit map view"] += 1
						sixteen(m, "the bit map view as the data bank")
				m += 1
			else:
				bad.append(("the bit map view stays the data bank, or it cannot be told how long", n))
		target = int.from_bytes(rom[at + 1:at + size], "little") & 0xFFFF if op in (0x8D, 0x8F, 0x8E, 0x8C, 0x9C) and size >= 3 and (size == 3 or rom[at + 3] in (0, 0x80)) else None
		if target == DCNT or (op in (0x85, 0x86, 0x84, 0x64) and re.search(r"\bDCNT\b", text)):
			value = stored(n)
			seen["places that switch the SA-1's DMA on or off"] += 1
			if value is None:
				bad.append(("DCNT gets something, and it cannot be told what", n))
			elif value & 0xA7 == 0x80:
				bad.append(("a DMA from the ROM to on-chip RAM", n))
		if target in (BMAP, BMAP - 1):
			value = stored(n)
			seen["places that move the window at $6000"] += 1
			add = code[n - 1][0]
			if value is None and rom[add] == 0x69 and code[n - 1][2] == 3 and sum(rom[code[m][0]] == 0x4A for m in range(n - 8, n - 1)) == 5:
				value = 3 + int.from_bytes(rom[add + 1:add + 3], "little")		# the upper two bits of a record's place in the window, 0 to 3, and RECORD_BLOCK
			if value is None or (value if target == BMAP else value >> 8) & 0x80:
				bad.append(("BMAP shows the bit map view at $6000, or it cannot be told", n))
			elif value & 0x7F not in BLOCKS:
				bad.append(("the window at $6000 shows the saved games, or a block behind the 128 KB", n))
	return bad, seen


def cartridge(dbg):
	if dbg.stat().st_size == 0:
		sys.exit("BAD: the debug file is empty")
	program, rom = Program(dbg), dbg.with_suffix(".sfc").read_bytes()
	bad, seen = judge(program, rom)
	print(f"{len(program.code)} instructions: " + ", ".join(f"{count} {what}" for what, count in seen.items()))
	for (what, where), count in Counter((what, re.sub(r"^\$\w+ ", "", program.where(n))) for what, n in bad).most_common(60):
		print(f"BAD {what}, {count} times: {where}")
	least = {"accesses to the bit map view": 100, "places that switch the SA-1's DMA on or off": 4}
	poor = [what for what, count in least.items() if seen[what] < count]
	if poor:
		print(f"BAD: too few {', '.join(poor)}: is this the game?")
	return not bad and not poor and len(program.code) > 10000


def main():
	if len(sys.argv) != 2:
		raise SystemExit(__doc__)
	good = cartridge(Path(sys.argv[1]))
	print("fxpak_places: passed" if good else "fxpak_places: FAILED")
	sys.exit(0 if good else 1)


if __name__ == "__main__":
	main()
