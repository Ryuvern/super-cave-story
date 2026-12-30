# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Turns the machine instructions of one routine into statements.

The original was compiled without optimisation: each statement loads its values into registers, calculates and stores
the result, and hardly anything stays in a register between statements. So it is enough to follow the registers through each run of
instructions without a jump and to write down one statement at each store, call and conditional jump.

An expression is always a sum: ("sum", constant, ((atom, factor), ...)). An atom is a tuple:
	("reg", name, address)     value of a register that nobody knows here
	("frame",)                 the routine's stack frame (ebp)
	("mem", size, sum)         memory
	("old", atom)              the value the atom had before it was changed
	("signed", size, atom)     a byte or word read with its sign
	("op", name, (sum, ...))   anything else; comparisons are ops too
	("call", number)           result of a call, see Lifted.calls
"""

from names import PURE_ROUTINES


def number(value):
	value &= 0xFFFFFFFF
	return ("sum", value - 0x100000000 if value >> 31 else value, ())


def of(atom):
	return ("sum", 0, ((atom, 1),))


def constant(expression):
	return expression[1] if not expression[2] else None


def single(expression):
	"""The atom, when the expression is nothing else."""
	if expression[1] == 0 and len(expression[2]) == 1 and expression[2][0][1] == 1:
		return expression[2][0][0]
	return None


def combine(left, right, factor=1):
	terms = dict(left[2])
	for atom, count in right[2]:
		terms[atom] = terms.get(atom, 0) + count * factor
	order = [atom for atom, _ in left[2]] + [atom for atom, _ in right[2] if atom not in dict(left[2])]
	kept = tuple((atom, terms[atom]) for atom in order if terms[atom])
	return ("sum", number(left[1] + right[1] * factor)[1], kept)


def times(expression, factor):
	if factor == 0:
		return number(0)
	return ("sum", number(expression[1] * factor)[1], tuple((atom, count * factor) for atom, count in expression[2]))


def op(name, *args):
	return of(("op", name, tuple(args)))


def contains(expression, test):
	"""True when any atom in the expression, at any depth, passes the test."""
	for atom, _ in expression[2]:
		if test(atom):
			return True
		if atom[0] == "mem" and contains(atom[2], test):
			return True
		if atom[0] in ("old", "signed") and contains(of(atom[-1]), test):
			return True
		if atom[0] == "op" and any(contains(arg, test) for arg in atom[2]):
			return True
	return False


def replace(expression, change):
	"""The expression with change(atom) in place of each atom; change returns None to leave an atom alone."""
	result = number(expression[1])
	for atom, factor in expression[2]:
		result = combine(result, replace_atom(atom, change), factor)
	return result


def replace_atom(atom, change):
	new = change(atom)
	if new is not None:
		return new
	if atom[0] == "mem":
		return of(("mem", atom[1], replace(atom[2], change)))
	if atom[0] == "signed":
		inner = single(replace_atom(atom[2], change))
		return of(("signed", atom[1], inner)) if inner else of(atom)
	if atom[0] == "op":
		return of(("op", atom[1], tuple(replace(arg, change) for arg in atom[2])))
	return of(atom)


NEGATED = {"==": "!=", "!=": "==", "<": ">=", ">=": "<", "<=": ">", ">": "<=",
	"<u": ">=u", ">=u": "<u", "<=u": ">u", ">u": "<=u", "and": "or", "or": "and"}
JUMPS = {"je": "==", "jne": "!=", "jl": "<", "jge": ">=", "jle": "<=", "jg": ">",
	"jb": "<u", "jae": ">=u", "jbe": "<=u", "ja": ">u"}
SETS = {"set" + name[1:]: sign for name, sign in JUMPS.items()}


def negate(condition):
	atom = single(condition)
	if atom and atom[0] == "op" and atom[1] in NEGATED:
		if atom[1] in ("and", "or"):
			return op(NEGATED[atom[1]], *[negate(part) for part in atom[2]])
		return op(NEGATED[atom[1]], *atom[2])
	if atom and atom[0] == "op" and atom[1] == "not":
		return atom[2][0]
	return op("not", condition)


class Statement:
	"""kind is 'store' (target, value), 'call' (value), 'if' (value, goto), 'goto', 'switch' (value, cases), 'return', 'raw' (text)."""

	def __init__(self, kind, address, **values):
		self.kind = kind
		self.address = address
		self.target = self.value = self.goto = self.text = None
		self.size = 4
		self.cases = {}
		self.default = None
		self.chooses = False	# part of a 'switch'
		self.__dict__.update(values)


class Block:
	def __init__(self, start):
		self.start = start
		self.instructions = []
		self.statements = []
		self.before = []	# blocks that lead here
		self.falls = None	# block that follows without a jump
		self.registers = {}
		self.loaded = False


class Lifted:
	def __init__(self, program, start):
		self.program = program
		self.routine = program.routine(start)
		self.start = start
		self.calls = {}		# number -> (target sum or address, arguments, address of the call)
		self.results = {}	# number of a call whose result is used more than once -> name of the result
		self.raw = []		# instructions that this module does not understand
		self.absorbed = set()	# instructions that became part of a 'switch'
		self.choices = []	# (address where a choice copies its value to a local, that local)
		self.instructions = self.fold_modulo(self.routine.instructions)
		self.split()
		self.returns = self.find_return_size()
		for block in self.order:
			self.lift(block)
		self.find_results()
		self.resolve_switch_locals()
		for block in self.order:
			self.place_calls(block)
			self.join_copies(block)
		self.join_switches()
		self.join_conditions()

	# --- blocks ---

	@staticmethod
	def fold_modulo(instructions):
		"""'x % 2^n' of a signed number is five instructions with a jump; make it one."""
		result = []
		at = 0
		while at < len(instructions):
			group = instructions[at:at + 5]
			if [i.op for i in group] == ["and", "jns", "dec", "or", "inc"] and group[0].args[1][0] == "imm" \
					and group[0].args[1][1] & 0x80000000:
				first = group[0]
				first.op = "modulo"
				first.args = [first.args[0], ("imm", (first.args[1][1] & 0x7FFFFFFF) + 1)]
				result.append(first)
				at += 5
			else:
				result.append(instructions[at])
				at += 1
		return result

	def split(self):
		starts = {self.start}
		addresses = {i.address for i in self.instructions}
		self.switches = {}
		for position, instruction in enumerate(self.instructions):
			ends = instruction.op.startswith("j") or instruction.op == "ret"
			if ends and position + 1 < len(self.instructions):
				starts.add(self.instructions[position + 1].address)
			if instruction.target in addresses and instruction.op != "call":
				starts.add(instruction.target)
			if instruction.op == "jmp" and instruction.target is None:
				targets = self.read_switch(position)
				self.switches[instruction.address] = targets
				starts.update(t for t in targets.values() if t in addresses)
		self.blocks = {}
		current = None
		for instruction in self.instructions:
			if instruction.address in starts:
				block = Block(instruction.address)
				self.blocks[block.start] = block
				if current and current.instructions[-1].op not in ("jmp", "ret"):
					current.falls = block
					block.before.append(current)
				current = block
			current.instructions.append(instruction)
		self.order = [self.blocks[start] for start in sorted(self.blocks)]
		for block in self.order:
			last = block.instructions[-1]
			targets = set(self.switches.get(last.address, {}).values())
			if last.op.startswith("j") and last.target:
				targets.add(last.target)
			for target in targets:
				if target in self.blocks:
					self.blocks[target].before.append(block)

	def read_switch(self, position):
		"""index -> address, from the jump table, its byte table when there is one, and the 'cmp' that guards it."""
		jump = self.instructions[position]
		if not jump.args or jump.args[0][0] != "mem" or jump.args[0][4] != 4 or not self.program.in_text(jump.args[0][5]):
			return {}
		table = jump.args[0][5]
		bound = index_table = None
		for instruction in reversed(self.instructions[max(0, position - 8):position]):
			if instruction.op == "movzx" and instruction.args[1][0] == "mem" and self.program.in_text(instruction.args[1][5]):
				index_table = instruction.args[1][5]
			if instruction.op == "cmp" and instruction.args[1][0] == "imm":
				bound = instruction.args[1][1]
				break
		if bound is None:
			return {}
		result = {}
		for index in range(bound + 1):
			entry = self.program.u8(index_table + index) if index_table else index
			result[index] = self.program.u32(table + entry * 4)
		return result

	def find_return_size(self):
		"""Bytes of arguments that the routine itself removes ('ret n')."""
		for instruction in reversed(self.instructions):
			if instruction.op == "ret":
				return instruction.args[0][1] if instruction.args else 0
		return 0

	# --- one block ---

	def lift(self, block):
		self.block = block
		self.registers = {}
		if block.start == self.start:
			self.registers["ebp"] = of(("reg", "ebp", self.start))
		elif len(block.before) == 1 and block.before[0].start < block.start:
			self.registers = dict(block.before[0].registers)
			self.stack = list(block.before[0].stack)
		else:
			known = [b.registers for b in block.before if b.registers and b.start < block.start]
			if known and len(known) == len(block.before):
				self.registers = {name: value for name, value in known[0].items() if all(k.get(name) == value for k in known)}
			self.stack = []
		if block.start == self.start:
			self.stack = []
		self.flags = None
		self.floats = []
		self.float_flags = None
		self.byte = {}
		self.loaded = False	# eax holds something that no statement of this block has used
		for position, instruction in enumerate(block.instructions):
			self.following = block.instructions[position + 1] if position + 1 < len(block.instructions) else None
			self.step(instruction)
		block.registers = self.registers
		block.stack = self.stack
		block.loaded = self.loaded

	def find_results(self):
		"""'return x' loads x into eax and leaves; an eax that no later statement of the block has used is such a result."""
		for block in self.order:
			last = block.statements[-1] if block.statements else None
			if last and last.kind not in ("goto", "return"):
				last = None
			following = self.blocks.get(last.goto) if last and last.kind == "goto" else (None if last else block.falls)
			while following and not following.statements and following.falls and not following.loaded:
				following = following.falls
			leaves = last and last.kind == "return" or (following and len(following.statements) == 1 and
				following.statements[0].kind == "return" and not following.loaded)
			if not leaves or not block.loaded:
				continue
			value = block.registers["eax"]
			atom = single(value)
			if atom and atom[0] == "call":
				continue
			if last and last.kind == "return":
				last.value = value
			else:
				place = len(block.statements) - (1 if last else 0)
				block.statements.insert(place, Statement("result", block.instructions[-1].address, value=value))

	def emit(self, kind, address, **values):
		self.block.statements.append(Statement(kind, address, **values))
		if kind not in ("goto", "return"):
			self.loaded = False

	def register(self, name):
		if name in REGISTER_NAMES:
			if name not in self.registers:
				self.registers[name] = of(("frame",)) if name == "ebp" else of(("reg", name, self.block.start))
			return self.registers[name]
		full, kind = PARTS[name]
		if kind == "low" and full in self.byte:
			return self.byte[full]
		value = self.register(full)
		if constant(value) is not None:
			whole = constant(value) & 0xFFFFFFFF
			return number({"low": whole & 0xFF, "high": whole >> 8 & 0xFF, "word": whole & 0xFFFF}[kind])
		atom = single(value)
		if atom and atom[0] == "mem" and atom[1] == {"low": 1, "word": 2}.get(kind):
			return value
		if kind == "high":
			return op("high byte", value)
		return op("byte" if kind == "low" else "word", value)

	def set_register(self, name, value):
		if name in ("eax", "al", "ax"):
			self.loaded = True
		if name in REGISTER_NAMES:
			self.registers[name] = value
			self.byte.pop(name, None)
			return
		full, kind = PARTS[name]
		if kind == "low":
			self.byte[full] = value
			self.registers[full] = op("low byte replaced", self.register(full), value)
		else:
			self.registers[full] = value if kind == "word" else op("high byte replaced", self.register(full), value)

	def address_of(self, operand):
		_, _, base, index, scale, displacement = operand
		result = number(displacement)
		if index:
			result = combine(result, self.register(index), scale)
		if base:
			result = combine(self.register(base), result)
		return result

	def read(self, operand):
		if operand[0] == "reg":
			return self.register(operand[1])
		if operand[0] == "imm":
			return number(operand[1])
		if operand[0] == "mem":
			return of(("mem", operand[1], self.address_of(operand)))
		return of(("op", "asm " + operand[1], ()))

	def write(self, operand, value, address):
		if operand[0] == "reg":
			self.set_register(operand[1], value)
			return
		if operand[0] != "mem":
			self.emit("raw", address, text=str(operand))
			return
		target = self.address_of(operand)
		self.emit("store", address, target=target, value=value, size=operand[1])
		self.forget(target, value)

	def forget(self, target, value):
		"""After a store, registers that hold the stored-to memory hold its old value."""
		def changed(atom):
			return of(("old", atom)) if atom[0] == "mem" and may_overlap(atom[2], target) else (of(atom) if atom[0] == "old" else None)
		for name in list(self.registers):
			held = self.registers[name]
			if held == value and not contains(held, lambda a: a[0] == "mem" and may_overlap(a[2], target)):
				continue
			self.registers[name] = replace(held, changed)
		self.stack = [replace(held, changed) for held in self.stack]
		if self.flags:
			self.flags = tuple(replace(part, changed) if isinstance(part, tuple) else part for part in self.flags)

	def condition(self, sign):
		if not self.flags:
			return op("flags " + sign)
		left, right = self.flags
		if sign in ("==", "!=") and constant(right) == 0:
			atom = single(left)
			if atom and atom[0] == "op" and atom[1] in NEGATED:
				return left if sign == "!=" else negate(left)
		return op(sign, left, right)

	def step(self, instruction):
		name = instruction.op
		args = instruction.args
		address = instruction.address
		if name == "nop" or (name == "mov" and args[0] == args[1]):
			return
		if name == "mov" and args[0] == ("reg", "ebp") and args[1] == ("reg", "esp"):
			self.registers["ebp"] = of(("frame",))
		elif name == "mov":
			value = self.read(args[1])
			if args[0][0] == "mem" and args[1][0] == "imm" and args[0][1] < 4:
				value = number(args[1][1] & (0xFF if args[0][1] == 1 else 0xFFFF))
			self.write(args[0], value, address)
		elif name == "movzx":
			value = self.read(args[1])
			atom = single(value)
			if constant(value) is None and not (atom and (atom[0] == "mem" or (atom[0] == "op" and atom[1] in ("byte", "word")))):
				value = op("byte" if args[1][1] in PARTS and PARTS[args[1][1]][1] != "word" else "word", value)
			self.write(args[0], value, address)
		elif name == "movsx":
			value = self.read(args[1])
			size = args[1][1] if args[1][0] == "mem" else {"word": 2}.get(PARTS.get(args[1][1], ("", ""))[1], 1)
			atom = single(value)
			if constant(value) is None:
				value = of(("signed", size, atom)) if atom else op("signed byte" if size == 1 else "signed word", value)
			self.write(args[0], value, address)
		elif name == "lea":
			self.write(args[0], self.address_of(args[1]), address)
		elif name in ("push", "pop") and args[0] == ("reg", "ebp"):
			pass		# the frame pointer of the caller, never an argument
		elif name == "push":
			self.stack.append(self.read(args[0]))
		elif name == "pop":
			value = self.stack.pop() if self.stack else of(("reg", "popped", address))
			self.write(args[0], value, address)
		elif name in ("add", "sub") and args[0] == ("reg", "esp"):
			pass
		elif name in ("inc", "dec"):
			self.arithmetic(args[0], combine(self.read(args[0]), number(1 if name == "inc" else -1)), address)
		elif name in ("add", "sub"):
			left, right = self.read(args[0]), self.read(args[1])
			if name == "sub":
				before = (left, right)
			self.arithmetic(args[0], combine(left, right, 1 if name == "add" else -1), address)
			if name == "sub" and args[0][0] == "reg":
				self.flags = before
		elif name == "neg":
			self.arithmetic(args[0], times(self.read(args[0]), -1), address)
		elif name in ("and", "or", "xor"):
			left, right = self.read(args[0]), self.read(args[1])
			if name == "xor" and args[0] == args[1]:
				value = number(0)
			elif constant(left) is not None and constant(right) is not None:
				value = number({"and": left[1] & right[1], "or": left[1] | right[1], "xor": left[1] ^ right[1]}[name])
			elif name == "and" and constant(right) == 0:
				value = number(0)
			elif name == "or" and constant(right) == -1:
				value = number(-1)
			else:
				value = op({"and": "&", "or": "|", "xor": "^"}[name], left, right)
			self.arithmetic(args[0], value, address)
		elif name == "not":
			self.write(args[0], op("~", self.read(args[0])), address)
		elif name in ("shl", "sal") and args[1][0] == "imm":
			self.arithmetic(args[0], times(self.read(args[0]), 1 << args[1][1]), address)
		elif name in ("sar", "shr", "shl"):
			self.arithmetic(args[0], self.shift(name, self.read(args[0]), self.read(args[1])), address)
		elif name == "imul" and len(args) >= 2:
			left = self.read(args[-2])
			right = self.read(args[-1])
			if constant(right) is not None:
				value = times(left, constant(right))
			elif constant(left) is not None:
				value = times(right, constant(left))
			else:
				value = op("*", left, right)
			self.arithmetic(args[0], value, address)
		elif name == "cdq":
			value = self.register("eax")
			self.set_register("edx", number(-1 if constant(value) < 0 else 0) if constant(value) is not None else op("sign", value))
		elif name in ("idiv", "div"):
			left, right = self.register("eax"), self.read(args[0])
			mark = "" if name == "idiv" else "u"
			self.set_register("eax", op("/" + mark, left, right))
			self.set_register("edx", op("%" + mark, left, right))
		elif name == "modulo":
			self.arithmetic(args[0], op("%", self.read(args[0]), number(args[1][1])), address)
		elif name == "cmp":
			self.flags = (self.read(args[0]), self.read(args[1]))
		elif name == "test":
			left, right = self.read(args[0]), self.read(args[1])
			self.flags = (left if left == right else op("&", left, right), number(0))
		elif name in SETS:
			self.write(args[0], self.condition(SETS[name]), address)
		elif name == "call":
			self.call(instruction)
		elif name == "ret":
			self.emit("return", address)
		elif name == "leave":
			pass
		elif name == "jmp":
			if address in self.switches and self.switches[address]:
				self.switch(instruction)
			else:
				self.emit("goto", address, goto=instruction.target)
		elif name in JUMPS:
			self.emit("if", address, value=self.condition(JUMPS[name]), goto=instruction.target)
		elif name in ("fild", "fld", "fdiv", "fstp", "fucompp", "fcompp", "fnstsw", "jp") and self.float_step(instruction):
			pass
		elif name == "sbb" and args[0] == args[1] and self.flags:
			# After 'neg x': all bits set when x was not 0.
			self.write(args[0], times(op("!=", times(self.flags[0], -1), number(0)), -1), address)
		elif name in ("jns", "js"):
			left = self.flags[0] if self.flags else op("flags")
			self.emit("if", address, value=op(">=" if name == "jns" else "<", left, number(0)), goto=instruction.target)
		elif name in ("rep movs", "rep stos"):
			size = args[0][1] if args[0][0] == "mem" else 4
			count = times(self.register("ecx"), size)
			source = self.register("esi") if name == "rep movs" else self.register("eax")
			self.emit("copy" if name == "rep movs" else "fill", address, target=self.register("edi"), value=source, count=count)
			for register in ("ecx", "esi", "edi"):
				self.registers[register] = of(("reg", register + " after copy", address))
		elif name in ("movs", "stos"):
			size = args[0][1] if args[0][0] == "mem" else 4
			source = self.register("esi") if name == "movs" else self.register("eax")
			target = self.register("edi")
			self.emit("copy" if name == "movs" else "fill", address, target=target, value=source, count=number(size))
			self.registers["edi"] = combine(target, number(size))
			if name == "movs":
				self.registers["esi"] = combine(source, number(size))
		else:
			self.raw.append(instruction)
			self.emit("raw", address, text=instruction.text)
			if args and args[0][0] == "reg":
				self.set_register(args[0][1], of(("reg", args[0][1], address)))
			self.flags = None

	def float_step(self, instruction):
		"""The few float instructions in the test against hard solid objects. False when it is not one of those."""
		name, args, stack = instruction.op, instruction.args, self.floats
		if name in ("fild", "fld", "fdiv", "fstp") and not (args and args[0][0] == "mem" and args[0][1] == 4):
			return False
		if name == "fild":
			stack.append(op("float", self.read(args[0])))
		elif name == "fld":
			stack.append(self.read(args[0]))
		elif name == "fdiv" and stack:
			stack[-1] = op("fraction", stack[-1], self.read(args[0]))
		elif name == "fstp" and stack:
			self.write(args[0], stack.pop(), instruction.address)
		elif name in ("fucompp", "fcompp") and len(stack) >= 2:
			top = stack.pop()
			self.float_flags = (top, stack.pop())
		elif name == "fnstsw":
			return bool(self.float_flags)
		elif name == "jp" and self.float_flags and self.flags and constant(self.flags[1]) == 0:
			# 'test ah,mask' looks at the result of the comparison; the jump is taken when not exactly one of the bits is set.
			atom = single(self.flags[0])
			mask = constant(atom[2][1]) if atom and atom[0] == "op" and atom[1] == "&" else None
			sign = {0x44: "!=", 0x05: ">="}.get(mask)
			if not sign:
				return False
			self.emit("if", instruction.address, value=op(sign, *self.float_flags), goto=instruction.target)
		else:
			return False
		return True

	def arithmetic(self, operand, value, address):
		self.flags = (value, number(0))
		self.write(operand, value, address)
		if operand[0] == "mem":
			self.flags = (self.read(operand), number(0))

	@staticmethod
	def shift(name, left, right):
		count = constant(right)
		if count is None:
			return op({"sar": ">>", "shr": ">>u", "shl": "<<"}[name], left, right)
		if name == "sar":
			# The compiler divides by 2^n as (x + (sign(x) & (2^n - 1))) >> n, which rounds toward zero.
			for atom, factor in left[2]:
				rest = combine(left, of(atom), -factor)
				if factor == -1 and count == 1 and atom[:2] == ("op", "sign") and atom[2][0] == rest:
					return op("/", rest, number(2))
				if factor == 1 and atom[:2] == ("op", "&") and constant(atom[2][1]) == (1 << count) - 1:
					sign = single(atom[2][0])
					if sign and sign[:2] == ("op", "sign") and sign[2][0] == rest:
						return op("/", rest, number(1 << count))
		return op(">>" if name == "sar" else ">>u", left, right)

	def call(self, instruction):
		if instruction.target:
			target = instruction.target
			callee = self.program.routine(target) if self.program.in_text(target) else None
		else:
			target = self.read(instruction.args[0])
			callee = None
		pushed = 0
		after = self.following
		if after and after.op == "add" and after.args[0] == ("reg", "esp"):
			pushed = after.args[1][1] // 4
		elif after and after.op == "pop" and after.args[0] == ("reg", "ecx"):
			pushed = 1
		elif callee:
			returns = [i for i in callee.instructions if i.op == "ret"]
			pushed = returns[-1].args[0][1] // 4 if returns and returns[-1].args else 0
		else:
			pushed = len(self.stack)
		arguments = []
		for _ in range(min(pushed, len(self.stack))):
			arguments.append(self.stack.pop())
		result = instruction.address
		self.calls[result] = (target, arguments, instruction.address)
		self.emit("call", instruction.address, value=of(("call", result)))
		pure = target in PURE_ROUTINES
		def lost(atom):
			return of(("old", atom)) if atom[0] == "mem" and not is_local(atom[2]) else (of(atom) if atom[0] == "old" else None)
		for name in ("ebx", "esi", "edi"):
			if name in self.registers and not pure:
				self.registers[name] = replace(self.registers[name], lost)
		for name in ("ecx", "edx"):
			self.registers[name] = of(("reg", name, instruction.address))
		self.byte = {}
		self.registers["eax"] = of(("call", result))
		self.flags = None

	def switch(self, instruction):
		"""The value that chooses, and value -> address."""
		table = self.switches[instruction.address]
		index = self.address_of(instruction.args[0])
		index = combine(index, number(instruction.args[0][5]), -1)
		atom = index[2][0][0] if index[2] else None
		if atom and atom[0] == "mem" and atom[1] == 1:	# through the byte table
			for start, kind in self.program.tables.items():
				if kind == "index" and combine(atom[2], number(start), -1)[1] == 0:
					index = combine(atom[2], number(start), -1)
					atom = None
					break
		if atom:
			index = ("sum", index[1] // 4, tuple((a, f // 4) for a, f in index[2]))
		self.emit("switch", instruction.address, value=index, cases=dict(table))

	# --- the whole routine ---

	def resolve_switch_locals(self):
		"""'switch (x)' first copies x to a local that is used for nothing else. Put x back where the local is read.

		The copy stands at the end of its block, and the blocks that read it do nothing but choose. Without this rule the first value of a
		loop counter would be lost, and a value could be shown that something between has changed.
		"""
		stores = {}
		readers = {}	# local -> blocks that compare it
		for block in self.order:
			for statement in block.statements:
				if statement.kind == "store" and is_local(statement.target):
					stores.setdefault(statement.target[1], []).append(statement)
		compared = set()
		used = set()
		def note(place, block=None):
			def visit(atom):
				if atom[0] == "mem" and is_local(atom[2]):
					place.add(atom[2][1])
					if block:
						readers.setdefault(atom[2][1], []).append(block)
				return False
			return visit
		for block in self.order:
			for statement in block.statements:
				if statement.kind == "if":
					atom = single(statement.value)
					if atom and atom[0] == "op" and len(atom[2]) == 2 and constant(atom[2][1]) is not None:
						contains(atom[2][0], note(compared, block))
						continue
				if statement.kind == "switch":
					contains(statement.value, note(compared, block))
					continue
				if statement.kind == "store" and is_local(statement.target) and len(statement.value[2]) == 1 and \
						statement.value[2][0] == (("mem", 4, statement.target), 1):
					continue	# 'x -= 1'
				for value in (statement.value, statement.target):
					if value:
						contains(value, note(used))
		for _, arguments, _ in self.calls.values():
			for value in arguments:
				contains(value, note(used))
		meaning = {}	# (block, local) -> what the local is there
		for offset, found in stores.items():
			if offset not in compared or offset in used or offset >= 0 or constant(found[0].value) is not None:
				continue
			places = self.follow_choice(found, readers[offset])
			if places is None:
				continue
			for block, value in places:
				meaning[block.start, offset] = value
			self.choices.append((found[0].address, offset))
			for statement in found:
				statement.kind = "dropped"
				self.absorbed.add(statement.address)
		for block in self.order:
			def put_back(atom):
				if atom[0] == "mem" and is_local(atom[2]):
					return meaning.get((block.start, atom[2][1]))
				return None
			block.statements = [s for s in block.statements if s.kind != "dropped"]
			for statement in block.statements:
				if statement.kind not in ("if", "switch"):
					continue
				chosen = replace(statement.value, put_back)
				statement.chooses = chosen != statement.value or statement.kind == "switch"
				statement.value = chosen
				atom = single(statement.value)
				if statement.kind == "if" and atom and atom[0] == "op" and atom[1] in NEGATED and len(atom[2]) == 2 and \
						constant(atom[2][1]) is not None and atom[2][0][1] and len(atom[2][0][2]) == 1 and atom[1] in ("==", "!="):
					offset = atom[2][0][1]
					statement.value = op(atom[1], combine(atom[2][0], number(-offset)), number(constant(atom[2][1]) - offset))
				if statement.kind == "switch":
					offset = statement.value[1]
					statement.cases = {index - offset: target for index, target in statement.cases.items()}
					statement.value = combine(statement.value, number(-offset))

	def follow_choice(self, found, readers):
		"""[(block, value of the local there)] for the blocks that choose by a local, or None when the local is something else.

		found has the stores to the local. The first one is the copy. The others subtract the lowest case of a jump table: at once, when the
		whole choice is one table, or in a block of their own for each table, and then only the comparisons after them see the smaller value.
		"""
		def work(block):
			return [s for s in block.statements if s.kind not in ("if", "switch", "goto")]
		homes = [next(block for block in self.order if statement in block.statements) for statement in found]
		values = [found[0].value]
		for statement in found[1:]:
			difference = combine(statement.value, of(("mem", 4, found[0].target)), -1)
			if difference[2]:
				return None
			values.append(combine(values[0], number(difference[1])))
		if len(found) == 2 and homes[0] is homes[1]:
			if work(homes[0])[-2:] != found:
				return None
			homes, values = homes[:1], values[1:]
		elif work(homes[0])[-1] is not found[0] or any(work(home) != [statement] for home, statement in zip(homes[1:], found[1:])):
			return None
		places = []
		for home, value in zip(homes, values):
			blocks = [home]
			for block in blocks:
				blocks += [b for b in self.next_blocks(block) if b in readers and b not in blocks and b not in homes]
			if home is not homes[0] and any(b not in first for b in home.before):
				return None
			first = first if home is not homes[0] else blocks
			places += [(block, value) for block in blocks]
		inside = [block for block, _ in places]
		if len(set(inside)) != len(inside) or any(block not in inside for block in readers):
			return None
		for block in inside:
			if block is not homes[0] and (any(b not in inside for b in block.before) or (block not in homes and work(block))):
				return None
		return places

	def next_blocks(self, block):
		"""The blocks that can come after a block."""
		last = block.statements[-1] if block.statements else None
		starts = []
		if last and last.kind in ("if", "goto"):
			starts.append(last.goto)
		if last and last.kind == "switch":
			starts += last.cases.values()
		found = [self.blocks[start] for start in starts if start in self.blocks]
		return found + ([block.falls] if block.falls else [])

	def place_calls(self, block):
		"""A call whose result is used once, later in the same block, belongs into that expression."""
		uses = {}
		for position, statement in enumerate(block.statements):
			def note(atom):
				if atom[0] == "call":
					uses.setdefault(atom[1], []).append(position)
				return False
			for value in (statement.value, statement.target):
				if value and not (statement.kind == "call" and value is statement.value):
					contains(value, note)
			if statement.kind == "call":
				for argument in self.calls[single(statement.value)[1]][1]:
					contains(argument, note)
		kept = []
		for position, statement in enumerate(block.statements):
			if statement.kind == "call":
				name = single(statement.value)[1]
				places = uses.get(name, [])
				if len(places) == 1 and places[0] > position:
					continue
				if places:
					self.results[name] = "result_%d" % (len(self.results) + 1)
			kept.append(statement)
		block.statements = kept

	@staticmethod
	def join_copies(block):
		"""Several copies that follow each other in memory (a frame rectangle is four numbers) become one 'copy'."""
		joined = []
		for statement in block.statements:
			source = None
			if statement.kind == "store" and statement.size == 4:
				atom = single(statement.value)
				if atom and atom[0] == "mem" and atom[1] == 4:
					source, count = atom[2], 4
					pieces = [statement]
			elif statement.kind == "copy" and constant(statement.count):
				source, count = statement.value, constant(statement.count)
				pieces = [statement]
			last = joined[-1] if joined else None
			if source and last and last.kind == "copy" and constant(last.count) and \
					combine(statement.target, last.target, -1) == last.count and combine(source, last.value, -1) == last.count:
				last.count = number(constant(last.count) + count)
				last.pieces += pieces
				continue
			if source:
				statement = Statement("copy", statement.address, target=statement.target, value=source, count=number(count), pieces=pieces)
			joined.append(statement)
		block.statements = []
		for statement in joined:
			small = statement.kind == "copy" and hasattr(statement, "pieces") and constant(statement.count) < 16
			block.statements += statement.pieces if small else [statement]

	def join_switches(self):
		"""Makes one 'switch' out of the comparisons and jump tables that choose a case."""
		for first in list(self.order):
			if first.start not in self.blocks or not first.statements or not first.statements[-1].chooses:
				continue
			choice = self.chosen_value(first.statements[-1])
			members = {first.start: first.statements[-1]}
			queue = [first]
			limits = set()
			while queue:
				block = queue.pop()
				statement = block.statements[-1] if block.statements else None
				if statement.kind == "if":
					left, right = single(statement.value)[2]
					limits.add(constant(right) - left[1])
				else:
					limits.update(statement.cases)
				following = [self.blocks.get(statement.goto), block.falls]
				for other in following:
					if other and other.start not in members and len(other.statements) == 1 and \
							all(b.start in members for b in other.before):
						inner = other.statements[0]
						if inner.chooses and self.chosen_value(inner) == choice:
							members[other.start] = inner
							queue.append(other)
						elif inner.kind == "goto" and inner.goto and statement.kind == "if" and other is block.falls:
							members[other.start] = inner
			def follow(value):
				at = first.start
				while at in members:
					statement = members[at]
					if statement.kind == "goto":
						at = statement.goto
					elif statement.kind == "switch":
						at = statement.cases.get(value)
					else:
						sign, (left, right) = single(statement.value)[1:]
						at = statement.goto if compare(sign, value + left[1], constant(right)) else self.blocks[at].falls.start
				return at
			if not limits or max(limits) - min(limits) > 5000:
				continue
			self.absorbed.update(members[start].address for start in members)
			default = follow(max(limits) + 1)
			cases = {value: follow(value) for value in range(min(limits), max(limits) + 1)}
			cases = {value: target for value, target in cases.items() if target != default and target is not None}
			first.statements[-1] = Statement("switch", first.statements[-1].address, value=choice, cases=cases, default=default)
			first.falls = None
			for start in members:
				if start != first.start:
					self.order.remove(self.blocks[start])
					del self.blocks[start]
			for target in set(cases.values()) | {default}:
				if target in self.blocks:
					block = self.blocks[target]
					block.before = [b for b in block.before if b.start not in members]
					block.before.append(first)

	@staticmethod
	def chosen_value(statement):
		value = statement.value if statement.kind == "switch" else single(statement.value)[2][0]
		return ("sum", 0, value[2])

	def join_conditions(self):
		"""Makes one condition out of the jumps for 'a && b' and 'a || b'."""
		again = True
		while again:
			again = False
			for first in list(self.order):
				second = first.falls
				if first.start not in self.blocks:
					continue	# already joined to the one before it
				if not second or len(second.before) != 1 or len(second.statements) != 1 or second.statements[0].kind != "if":
					continue
				if not first.statements or first.statements[-1].kind != "if":
					continue
				one, two = first.statements[-1], second.statements[0]
				if one.goto == two.goto:
					one.value = op("or", *(parts(one.value, "or") + parts(two.value, "or")))
				elif second.falls and one.goto == second.falls.start:
					one.value = op("and", *(parts(negate(one.value), "and") + parts(two.value, "and")))
					one.goto = two.goto
					second.falls.before.remove(first)
				else:
					continue
				first.falls = second.falls
				if second.falls:
					second.falls.before = [first if b is second else b for b in second.falls.before]
				if two.goto in self.blocks:
					target = self.blocks[two.goto]
					target.before = [b for b in target.before if b is not second]
					if first not in target.before:
						target.before.append(first)
				self.order.remove(second)
				del self.blocks[second.start]
				again = True

	def statements(self):
		for block in self.order:
			yield from block.statements


def compare(sign, left, right):
	if sign.endswith("u"):
		left, right, sign = left & 0xFFFFFFFF, right & 0xFFFFFFFF, sign[:-1]
	return {"==": left == right, "!=": left != right, "<": left < right, ">=": left >= right,
		"<=": left <= right, ">": left > right}[sign]


REGISTER_NAMES = {"eax", "ebx", "ecx", "edx", "esi", "edi", "ebp", "esp"}
PARTS = {"al": ("eax", "low"), "bl": ("ebx", "low"), "cl": ("ecx", "low"), "dl": ("edx", "low"),
	"ah": ("eax", "high"), "bh": ("ebx", "high"), "ch": ("ecx", "high"), "dh": ("edx", "high"),
	"ax": ("eax", "word"), "bx": ("ebx", "word"), "cx": ("ecx", "word"), "dx": ("edx", "word"),
	"si": ("esi", "word"), "di": ("edi", "word")}


def parts(condition, name):
	atom = single(condition)
	return list(atom[2]) if atom and atom[:2] == ("op", name) else [condition]


def is_local(address):
	"""A plain variable on the stack: frame + constant."""
	return len(address[2]) == 1 and address[2][0] == (("frame",), 1)


def may_overlap(one, other):
	"""False only when both addresses have the same variable part, or one is a plain local, and they are not the same place."""
	if one[2] == other[2]:
		return one[1] == other[1]
	if is_local(one) or is_local(other):
		return False
	# Different pointers: the same field of the same kind of record could be the same memory.
	return one[1] == other[1]
