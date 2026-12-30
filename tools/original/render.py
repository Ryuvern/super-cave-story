# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Writes the statements of lift.py as text, with the names from names.py."""

import names
from lift import NEGATED, combine, constant, contains, is_local, number, of, single

HEX_KINDS = {"position", "speed", "flags"}


def low_byte(expression):
	"""The new byte, when only the lowest byte of a register was set: all that a byte argument or a true/false result needs."""
	atom = single(expression)
	return atom[2][1] if atom and atom[:2] == ("op", "low byte replaced") else expression


class Renderer:
	def __init__(self, program, lifted):
		self.program = program
		self.lifted = lifted
		self.arguments = names.arguments_of(program, lifted.start)
		self.rect_tables = {}	# frame offset of the first number -> name; filled by listing.py
		self.pointers = {}	# frame offset of a local -> record it points to
		self.find_pointers()

	def find_pointers(self):
		"""A local that only ever receives pointers to one kind of record is such a pointer."""
		for _ in range(2):
			found = {}
			for statement in self.lifted.statements():
				if statement.kind == "store" and is_local(statement.target) and statement.value:
					found.setdefault(statement.target[1], set()).add(self.points_to(statement.value))
			for offset, records in found.items():
				records.discard("zero")
				if len(records) == 1 and None not in records:
					self.pointers[offset] = next(iter(records))

	# --- what an address means ---

	def points_to(self, expression):
		"""The record that this value points to the start of, or None."""
		if constant(expression) == 0:
			return "zero"
		atom = single(expression)
		if atom:
			atom = atom[1] if atom[0] == "old" else atom
			if atom[0] == "mem" and atom[1] == 4:
				if is_local(atom[2]):
					offset = atom[2][1]
					if offset >= 8:
						return self.arguments.get((offset - 8) // 4, (None, None))[1]
					return self.pointers.get(offset)
				record, field = self.field(atom[2])
				if record and field in names.RECORDS[record]["fields"]:
					return names.RECORDS[record]["pointers"].get(field)
		array = self.array(expression)
		if array and array[2] == 0 and not array[3]:
			return array[0]["record"]
		return None

	def array(self, address):
		"""(array, index sum, offset inside the element, rest of the sum) for an address inside a known array."""
		for array in names.ARRAYS:
			size = names.RECORDS[array["record"]]["size"]
			if not array["base"] <= address[1] < array["base"] + array["count"] * size:
				continue
			index = number((address[1] - array["base"]) // size)
			offset = (address[1] - array["base"]) % size
			rest = number(0)
			for atom, factor in address[2]:
				if factor % size == 0:
					index = combine(index, of(atom), factor // size)
				else:
					rest = combine(rest, of(atom), factor)
			return array, index, offset, rest if rest[2] else None
		return None

	def field(self, address):
		"""(record, offset) when the address is a pointer to a known record plus a constant."""
		pointers = [(atom, factor) for atom, factor in address[2] if factor == 1 and self.points_to(of(atom)) not in (None, "zero")]
		if len(pointers) == 1 and len(address[2]) == 1:
			return self.points_to(of(pointers[0][0])), address[1]
		array = self.array(address)
		if array and not array[3]:
			return array[0]["record"], array[2]
		return None, None

	def kind(self, atom):
		"""What sort of number an atom is: position, speed, count ..."""
		if atom[0] in ("old", "signed"):
			return self.kind(atom[-1])
		if atom[0] != "mem":
			return None
		record, offset = self.field(atom[2])
		if record:
			return names.RECORDS[record]["fields"].get(offset, (None, None))[1]
		if not atom[2][2]:
			return names.GLOBALS.get(atom[2][1], (None, None))[1]
		return None

	def kind_of_sum(self, expression):
		kinds = [self.kind(atom) for atom, _ in expression[2]]
		for wanted in ("position", "speed", "flags"):
			if wanted in kinds:
				return wanted
		for atom, _ in expression[2]:
			if atom[0] == "op":
				for part in atom[2]:
					inner = self.kind_of_sum(part)
					if inner:
						return inner
		return next((k for k in kinds if k), None)

	# --- text ---

	def number(self, value, kind=None):
		if value == 0x3F800000:
			return "1.0"	# the bits of a float
		if kind == "position" and abs(value) >= 0x200:
			sign = "-" if value < 0 else ""
			pixels = abs(value) / 512
			return "%s0x%X{%s%s px}" % (sign, abs(value), sign, ("%.2f" % pixels).rstrip("0").rstrip("."))
		if kind in HEX_KINDS and abs(value) > 9:
			return "%s0x%X" % ("-" if value < 0 else "", abs(value))
		if kind is None and abs(value) >= 1000:
			return "%s0x%X" % ("-" if value < 0 else "", abs(value))
		return str(value)

	def sum(self, expression, kind=None, brackets=False):
		kind = self.kind_of_sum(expression) or kind
		if not expression[2]:
			return self.number(expression[1], kind)
		text = ""
		for atom, factor in expression[2]:
			body = self.atom(atom, kind)
			if atom[0] == "op" and atom[1] in NEGATED and atom[1] not in ("and", "or") and (factor != 1 or len(expression[2]) > 1 or expression[1]):
				body = "(" + body + ")"
			if abs(factor) != 1:
				body = "%s * %d" % (body, abs(factor))
			if not text:
				text = "-" + body if factor < 0 else body
			else:
				text += (" - " if factor < 0 else " + ") + body
		if expression[1]:
			text += (" - " if expression[1] < 0 else " + ") + self.number(abs(expression[1]), kind)
		if brackets and (len(expression[2]) > 1 or expression[1] or abs(expression[2][0][1]) != 1):
			return "(" + text + ")"
		return text

	def atom(self, atom, kind=None):
		what = atom[0]
		if what == "mem":
			return self.place(atom[2], atom[1])
		if what == "old":
			return "old(%s)" % self.atom(atom[1])
		if what == "signed":
			return "signed(%s)" % self.atom(atom[2])
		if what == "reg":
			return atom[1].replace(" ", "_") + "?"
		if what == "frame":
			return "frame"
		if what == "call":
			return self.lifted.results.get(atom[1]) or self.call(atom[1])
		name, args = atom[1], atom[2]
		if name in ("and", "or"):
			return "(" + (" && " if name == "and" else " || ").join(self.sum(a) for a in args) + ")"
		if len(args) == 2 and name[0] in "<>=!&|^*/%":
			kind = self.kind_of_sum(args[0]) or self.kind_of_sum(args[1]) or kind
			if name in ("&", "|", "^"):
				kind = "flags"
				if constant(args[1]) is not None:
					return "(%s %s %s)" % (self.sum(args[0], kind, True), name, self.flags(args[0], args[1][1]))
			if name in ("/", "%"):
				right = self.sum(args[1], "count", True)
			else:
				right = self.sum(args[1], kind, True)
			text = "%s %s %s" % (self.sum(args[0], kind, True), name, right)
			return text if name in NEGATED else "(" + text + ")"
		if name == "not":
			return "!(%s)" % self.sum(args[0])
		return "%s(%s)" % (name.replace(" ", "_"), ", ".join(self.sum(a) for a in args))

	def flags(self, expression, value):
		"""A number of single bits, with the meaning of each bit when the memory it belongs to is known."""
		if value < 0:	# a mask that takes bits away
			return "~" + self.flags(expression, ~value)
		known = {}
		for atom, _ in expression[2]:
			while atom[0] == "old" or (atom[0] == "op" and atom[1] in ("&", "|", "byte", "word") and single(atom[2][0])):
				atom = atom[1] if atom[0] == "old" else single(atom[2][0])
			if atom[0] == "mem":
				record, offset = self.field(atom[2])
				if record:
					known = names.FLAGS.get("%s %s" % (record, self.field_name(record, offset)), {})
				elif not atom[2][2]:
					known = names.FLAGS.get(names.GLOBALS.get(atom[2][1], ("", ""))[0], {})
		text = "0x%X" % value
		meanings = [known[1 << bit] for bit in range(20) if value >> bit & 1 and 1 << bit in known]
		return text + "{" + ", ".join(meanings) + "}" if meanings else text

	def place(self, address, size=4):
		"""The memory at an address, as a name."""
		if is_local(address):
			return self.local(address[1])
		if not address[2] and address[1] in names.GLOBALS:
			return names.GLOBALS[address[1]][0]
		array = self.array(address)
		if array:
			known, index, offset, rest = array
			text = "%s[%s].%s" % (known["name"], self.sum(index), self.field_name(known["record"], offset))
			return text + ("+[%s]" % self.sum(rest) if rest else "")
		record, offset = self.field(address)
		if record:
			pointer = single(combine(address, number(-offset)))
			return "%s.%s" % (self.atom(pointer), self.field_name(record, offset))
		frame = [f for a, f in address[2] if a == ("frame",)]
		if frame:
			rest = ("sum", 0, tuple(t for t in address[2] if t[0] != ("frame",)))
			return "%s[%s]" % (self.local(address[1]), self.sum(rest))
		if not address[2]:
			return "g_%06x" % address[1]
		if self.program.base < address[1] < 0x4C0000:
			rest = ("sum", 0, address[2])
			known = names.GLOBALS.get(address[1])
			return "%s[%s]" % (known[0] if known else "table_%06x" % address[1], self.sum(rest))
		return "mem%d[%s]" % (size * 8, self.sum(address))

	def rect(self, address):
		"""Four numbers copied together: a frame rectangle, usually out of a table on the stack."""
		if address[1] in self.rect_tables and [atom for atom, _ in address[2] if atom != ("frame",)]:
			index = number(0)
			for atom, factor in address[2]:
				if atom != ("frame",):
					index = combine(index, of(atom), factor // 16)
			return "%s[%s]" % (self.rect_tables[address[1]], self.sum(index))
		return self.place(address)

	def field_name(self, record, offset):
		field = names.RECORDS[record]["fields"].get(offset)
		return field[0] if field else "unknown_%02x" % (offset & 0xFFFFFFFF)

	def local(self, offset):
		if offset >= 8:
			known = self.arguments.get((offset - 8) // 4)
			if known and offset % 4 == 0:
				return known[0]
			return "arg_%d" % ((offset - 8) // 4)
		if offset in self.rect_tables:
			return self.rect_tables[offset]
		return "local_%x" % -offset

	def address(self, expression):
		"""The value of an expression that is a pointer."""
		if constant(expression) is not None and expression[1] in names.GLOBALS:
			return "&" + names.GLOBALS[expression[1]][0]
		if any(atom == ("frame",) for atom, _ in expression[2]):
			return "&" + self.place(expression)
		array = self.array(expression)
		if array:
			if array[2] == 0 and not array[3]:
				return "&%s[%s]" % (array[0]["name"], self.sum(array[1]))
			return "&" + self.place(expression)
		return self.sum(expression)

	def call(self, number_of_call):
		target, arguments, _ = self.lifted.calls[number_of_call]
		if not isinstance(target, int):
			atom = single(target)
			if atom and atom[0] == "mem" and not atom[2][2] and atom[2][1] in self.program.imports:
				return "windows.%s(...)" % self.program.imports[atom[2][1]]
			return "(*%s)(%s)" % (self.sum(target), ", ".join(self.address(a) for a in arguments))
		known = names.ROUTINES.get(target)
		if not known:
			title = names.ROUTINE_TITLES.get(target)
			return "sub_%06x%s(%s)" % (target, "{%s}" % title if title else "", ", ".join(self.address(a) for a in arguments))
		texts = []
		for position, argument in enumerate(arguments):
			kind = known[1][position] if position < len(known[1]) else None
			texts.append(self.argument(argument, kind))
		return "%s(%s)" % (known[0], ", ".join(texts))

	def argument(self, value, kind):
		plain = constant(value)
		label = kind.split(":")[0] if kind else None
		style = kind.split(":")[1] if kind and ":" in kind else None
		if plain is not None and style == "object type":
			return ("type %d %s" % (plain, names.object_name(plain))).strip()
		if plain is not None and label == "effect" and plain in names.EFFECTS:
			return "effect %d{%s}" % (plain, names.EFFECTS[plain])
		if style == "object type":
			label = "type"
		if style == "sound":
			style = "count"
		if style == "byte":
			value = low_byte(value)
			label = None
		text = self.address(value) if style in (None, "pointer") else self.sum(value, style)
		return "%s %s" % (label, text) if label else text

	def statement(self, statement):
		"""One line of text for a statement that is not a jump."""
		if statement.kind == "store":
			return self.store(statement)
		if statement.kind == "call":
			number_of_call = single(statement.value)[1]
			name = self.lifted.results.get(number_of_call)
			return (name + " = " if name else "") + self.call(number_of_call)
		if statement.kind == "result":
			return "result = " + self.sum(low_byte(statement.value))
		if statement.kind == "return":
			return "return" + (" " + self.sum(statement.value) if statement.value else "")
		if statement.kind == "copy" and constant(statement.count) == 16:
			target = self.place(statement.target)
			target = target[:-5] if target.endswith("rect.left") else target
			return "%s = %s" % (target, self.rect(statement.value))
		if statement.kind in ("copy", "fill"):
			return "%s %s from %s, %s bytes" % (statement.kind, self.address(statement.target),
				self.address(statement.value), self.sum(statement.count))
		if statement.kind == "raw":
			return "machine: " + statement.text
		return statement.kind

	def store(self, statement):
		target = ("mem", statement.size, statement.target)
		name = self.place(statement.target, statement.size)
		kind = self.kind(target)
		value = self.unwrapped(statement)
		change = combine(value, of(target), -1)
		if value[2] and any(atom == target and factor == 1 for atom, factor in value[2]) and \
				not contains(change, lambda atom: atom == target):
			if not change[2]:
				text = "%s %s= %s" % (name, "-" if change[1] < 0 else "+", self.number(abs(change[1]), kind))
			else:
				text = "%s += %s" % (name, self.sum(change, kind))
			return text if statement.size == 4 else text + "   (%d bits)" % (statement.size * 8)
		atom = single(value)
		if atom and atom[0] == "op" and atom[1] in ("&", "|", "^") and target in (single(atom[2][0]), single(atom[2][1])):
			other = atom[2][1] if single(atom[2][0]) == target else atom[2][0]
			text = self.flags(of(target), other[1]) if constant(other) is not None else self.sum(other, "flags")
			return "%s %s= %s" % (name, atom[1], text)
		if constant(value) is not None and kind == "flags" and value[1]:
			return "%s = %s" % (name, self.flags(of(target), value[1]))
		value = statement.value
		record = self.points_to(value)
		if (record and record != "zero") or any(a == ("frame",) for a, _ in value[2]):
			return "%s = %s" % (name, self.address(value))
		return "%s = %s" % (name, self.sum(value, kind))

	@staticmethod
	def unwrapped(statement):
		"""The value without the cut to 8 or 16 bits that the store makes anyway."""
		value = statement.value
		atom = single(value)
		while atom and atom[0] == "op" and atom[1] == {1: "byte", 2: "word"}.get(statement.size):
			value = atom[2][0]
			atom = single(value)
		return value
