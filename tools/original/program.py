# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Reads the original program as data and splits it into routines.

Nothing here runs the program. The file is opened for reading, a copy of its code section goes through objdump, and
the text that objdump gives back is kept in build/original/. objdump would lose its place after every table that lies between
the routines, so it is told where each routine and each table starts (as symbols in the copy).
"""

import bisect
import os
import re
import struct
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PROJECT = os.path.dirname(os.path.dirname(HERE))
OUTPUT = os.path.join(PROJECT, "build", "original")
SHA256 = "fa18379fe942ecb5fd69360ede81675ad6bb8b743bef2120305c4b439c732218"

OBJECT_TABLE = 0x498548
OBJECT_TYPES = 361

REGISTERS = {"eax", "ebx", "ecx", "edx", "esi", "edi", "ebp", "esp"}
LOW_BYTE = {"al": "eax", "bl": "ebx", "cl": "ecx", "dl": "edx"}
HIGH_BYTE = {"ah": "eax", "bh": "ebx", "ch": "ecx", "dh": "edx"}
LOW_WORD = {"ax": "eax", "bx": "ebx", "cx": "ecx", "dx": "edx", "si": "esi", "di": "edi"}
SIZES = {"BYTE": 1, "WORD": 2, "DWORD": 4, "QWORD": 8, "TBYTE": 10, "FWORD": 6}


def find_game():
	"""The folder with Doukutsu.exe: $CAVE_STORY, or build/original/game, where build.sh unpacks it."""
	return os.environ.get("CAVE_STORY") or os.path.join(OUTPUT, "game")


class Instruction:
	__slots__ = ("address", "op", "args", "text", "target")

	def __init__(self, address, op, args, text, target):
		self.address = address
		self.op = op
		self.args = args
		self.text = text
		self.target = target

	def __repr__(self):
		return "%06x %s" % (self.address, self.text)


class Routine:
	def __init__(self, start, end, instructions):
		self.start = start
		self.end = end
		self.instructions = instructions


def parse_number(text):
	return int(text, 16) if text.lower().startswith("0x") else int(text)


def parse_operand(text):
	"""('reg', name), ('imm', n), ('mem', size, base, index, scale, displacement) or ('other', text)."""
	text = text.strip()
	if text in REGISTERS or text in LOW_BYTE or text in HIGH_BYTE or text in LOW_WORD:
		return ("reg", text)
	if re.fullmatch(r"-?(0x[0-9a-f]+|\d+)", text):
		return ("imm", parse_number(text))
	match = re.fullmatch(r"(?:(\w+) PTR )?(?:([defgs]s):)?(0x[0-9a-f]+|\d+)", text)
	if match and match.group(2) not in ("fs", "gs"):
		return ("mem", SIZES.get(match.group(1), 4), None, None, 1, parse_number(match.group(3)))
	match = re.fullmatch(r"(?:(\w+) PTR )?(?:([defgs]s):)?\[([^\]]+)\]", text)
	if match and match.group(2) not in ("fs", "gs"):
		base = index = None
		scale = 1
		displacement = 0
		for sign, term in re.findall(r"([+-]?)([^+-]+)", match.group(3)):
			if "*" in term:
				index, factor = term.split("*")
				scale = int(factor)
			elif term in REGISTERS:
				if base is None:
					base = term
				else:
					index = term
			elif term == "eiz":
				pass
			else:
				value = parse_number(term)
				displacement += -value if sign == "-" else value
		return ("mem", SIZES.get(match.group(1), 4), base, index, scale, displacement)
	return ("other", text)


class Program:
	def __init__(self):
		self.folder = find_game()
		with open(os.path.join(self.folder, "Doukutsu.exe"), "rb") as file:
			self.image = file.read()
		import hashlib
		if hashlib.sha256(self.image).hexdigest() != SHA256:
			sys.exit("Doukutsu.exe is not the version these tools were written for (English 1.0.0.6, 1,478,656 bytes).")
		self.read_sections()
		self.starts = self.find_starts()
		self.tables = {}	# address -> 'jump' or 'index'
		self.lines = self.disassemble()
		self.routines = {}
		self.sorted_starts = sorted(self.starts)

	# --- the file ---

	def read_sections(self):
		header = struct.unpack_from("<I", self.image, 0x3C)[0]
		count = struct.unpack_from("<H", self.image, header + 6)[0]
		optional = struct.unpack_from("<H", self.image, header + 20)[0]
		self.base = struct.unpack_from("<I", self.image, header + 24 + 28)[0]
		self.sections = []
		for number in range(count):
			at = header + 24 + optional + number * 40
			name = self.image[at:at + 8].rstrip(b"\0").decode()
			virtual_size, virtual, raw_size, raw = struct.unpack_from("<IIII", self.image, at + 8)
			self.sections.append((name, self.base + virtual, virtual_size, raw, raw_size))
		self.text = next(s for s in self.sections if s[0] == ".text")
		self.imports = self.read_imports(struct.unpack_from("<I", self.image, header + 24 + 104)[0])

	def read_imports(self, directory):
		"""Address of each import slot -> name of the Windows function."""
		names = {}
		at = self.base + directory
		while self.u32(at + 12):
			lookup = self.u32(at) or self.u32(at + 16)
			slot = self.base + self.u32(at + 16)
			lookup += self.base
			while self.u32(lookup):
				value = self.u32(lookup)
				names[slot] = "ordinal_%d" % (value & 0xFFFF) if value >> 31 else self.string(self.base + value + 2)
				lookup += 4
				slot += 4
			at += 20
		return names

	def offset(self, address):
		for _, virtual, virtual_size, raw, raw_size in self.sections:
			if virtual <= address < virtual + raw_size:
				return raw + address - virtual
		return None

	def has_data(self, address, size=1):
		"""False for memory that the program fills only while it runs."""
		return self.offset(address) is not None and self.offset(address + size - 1) is not None

	def bytes(self, address, size):
		at = self.offset(address)
		return self.image[at:at + size]

	def u8(self, address):
		return self.bytes(address, 1)[0]

	def u32(self, address):
		return struct.unpack("<I", self.bytes(address, 4))[0]

	def i32(self, address):
		return struct.unpack("<i", self.bytes(address, 4))[0]

	def string(self, address, limit=200):
		raw = self.bytes(address, limit)
		return raw.split(b"\0")[0].decode("shift_jis", "replace")

	def in_text(self, address):
		return self.text[1] <= address < self.text[1] + self.text[2]

	# --- the split into routines ---

	def find_starts(self):
		"""A routine starts at 'push ebp / mov ebp,esp' after a return or padding, at the target of a call, or where a table says."""
		_, virtual, size, raw, _ = self.text
		code = self.image[raw:raw + size]
		starts = {virtual}
		for match in re.finditer(rb"\x55\x8b\xec", code):
			at = match.start()
			if at == 0 or code[at - 1] in (0xCC, 0xC3, 0x90) or at % 16 == 0:
				starts.add(virtual + at)
		for match in re.finditer(rb"\xe8", code):
			at = match.start()
			if at + 5 > size:
				continue
			target = virtual + at + 5 + struct.unpack_from("<i", code, at + 1)[0]
			inside = target - virtual
			if 0 < inside < size and code[inside - 1] in (0xCC, 0xC3) and target % 16 == 0:
				starts.add(target)
		for number in range(OBJECT_TYPES):
			starts.add(self.u32(OBJECT_TABLE + number * 4))
		return starts

	def disassemble(self):
		"""address -> objdump's text. The second pass knows the tables that the first one found."""
		cache = os.path.join(OUTPUT, "text.asm")
		if not os.path.exists(cache) or os.path.getmtime(cache) < os.path.getmtime(__file__):
			os.makedirs(OUTPUT, exist_ok=True)
			text = self.objdump()
			self.find_tables(text)
			text = self.objdump()
			fresh = "%s.%d" % (cache, os.getpid())
			with open(fresh, "w") as file:
				file.write(text)
			os.replace(fresh, cache)
		with open(cache) as file:
			text = file.read()
		self.find_tables(text)
		self.starts.update(self.call_targets(text))
		return text

	def objdump(self):
		symbols = sorted(self.starts | set(self.tables))
		copy = os.path.join(OUTPUT, "text.%d.elf" % os.getpid())		# several builds can want it at once
		command = ["objcopy", "-I", "pei-i386", "-O", "elf32-i386", "-j", ".text"]
		virtual = self.text[1]
		for address in symbols:
			command += ["--add-symbol", "r_%x=.text:0x%x,function,global" % (address, address - virtual)]
		subprocess.run(command + [os.path.join(self.folder, "Doukutsu.exe"), copy], check=True)
		result = subprocess.run(["objdump", "-d", "-M", "intel", "--no-show-raw-insn", "-j", ".text", copy],
			check=True, capture_output=True, text=True)
		os.remove(copy)		# a copy of the program's code is not needed any more
		return result.stdout

	def find_tables(self, text):
		for match in re.finditer(r"jmp +DWORD PTR \[\w+\*4\+(0x[0-9a-f]+)\]", text):
			address = int(match.group(1), 16)
			if self.in_text(address):
				self.tables[address] = "jump"
		for match in re.finditer(r"movzx +\w+,BYTE PTR \[\w+\+(0x4[0-9a-f]{5})\]", text):
			address = int(match.group(1), 16)
			if self.in_text(address):
				self.tables[address] = "index"

	def call_targets(self, text):
		found = set()
		for match in re.finditer(r"\bcall +([0-9a-f]+)", text):
			address = int(match.group(1), 16)
			if self.in_text(address):
				found.add(address)
		return found

	def index_lines(self):
		self.addresses = []
		self.texts = []
		for match in re.finditer(r"^ *([0-9a-f]+):\t(.*)$", self.lines, re.M):
			self.addresses.append(int(match.group(1), 16))
			self.texts.append(match.group(2))

	def routine_start(self, address):
		"""The start of the routine that contains the address."""
		return self.sorted_starts[bisect.bisect_right(self.sorted_starts, address) - 1]

	def routine(self, start):
		"""The routine at an address, with the instructions that can be reached from its start."""
		if start in self.routines:
			return self.routines[start]
		if not hasattr(self, "addresses"):
			self.index_lines()
		after = bisect.bisect_right(self.sorted_starts, start)
		end = self.sorted_starts[after] if after < len(self.sorted_starts) else self.text[1] + self.text[2]
		first = bisect.bisect_left(self.addresses, start)
		last = bisect.bisect_left(self.addresses, end)
		tables = sorted(t for t in self.tables if start <= t < end)
		if tables:
			last = min(last, bisect.bisect_left(self.addresses, tables[0]))
		instructions = [self.parse_line(self.addresses[n], self.texts[n]) for n in range(first, last)]
		while instructions and instructions[-1].op in ("int3", "nop"):
			instructions.pop()
		routine = Routine(start, end, instructions)
		self.routines[start] = routine
		return routine

	@staticmethod
	def parse_line(address, text):
		text = re.sub(r"\s*<[^>]*>", "", text.split("#")[0]).strip()
		text = re.sub(r"\s+", " ", text)
		op, _, rest = text.partition(" ")
		if op in ("rep", "repz", "repnz", "lock"):
			second, _, rest = rest.partition(" ")
			op += " " + second
		target = None
		args = []
		if rest and (op.startswith("j") or op == "call" or op.startswith("loop")) and re.fullmatch(r"(0x)?[0-9a-f]+", rest):
			target = int(rest, 16)
		elif rest:
			args = [parse_operand(part) for part in rest.split(",")]
		return Instruction(address, op, args, text, target)


if __name__ == "__main__":
	program = Program()
	program.index_lines()
	print("%d routines, %d tables inside the code, %d instructions" %
		(len(program.starts), len(program.tables), len(program.addresses)))
