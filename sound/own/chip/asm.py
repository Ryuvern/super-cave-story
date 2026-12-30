# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""An assembler for the sound processor (SPC700), ours, small enough to read in one sitting.

	program = asm.build('''
			org 0x0200
	start:		mov a, #low(table)
			movw 0xf2, ya
			mov a, !table+x
			bra start
	table:		dw 0x1234, start	; a comment
			db 1, 2, 'text'
			ds 16
	size = 8				; a number with a name
	''')
	program.memory		64 KB with the program in it
	program.names		{name: address or number}
	program.used		addresses that hold something, as a set of (first, behind the last)

Written from the instruction tables of Martin Korth's fullsnes and anomie's SPC700 document.

How an operand is written: `a x y ya sp psw c`, `#5` a number, `0x20` the direct page (one byte), `!0x1234` an address (two bytes), `0x20+x`,
`!0x1234+y`, `(x)`, `(x)+`, `(y)`, `[0x20+x]`, `[0x20]+y`, `[!0x1234+x]`, bits as `0x20.3`. The result always stands first.
An expression is Python: names, + - * / >> << & |, low(n), high(n). A direct page address may be written with its page (0x0123 with `setp`): one byte counts.
"""
import re

# Every instruction: operands, first byte, cycles, cycles more when a branch is taken. d = direct page, a = address, i = number, r = branch, b = bit of the direct page, m = bit of an address (13 bits)
TABLE = {}


def _add(name, form, code, cycles, more=0):
	TABLE[name, form] = (code, cycles, more)


for _name, _code in (('or', 0x00), ('and', 0x20), ('eor', 0x40), ('cmp', 0x60), ('adc', 0x80), ('sbc', 0xa0)):
	for _form, _low, _cycles in (('a,d', 4, 3), ('a,!a', 5, 4), ('a,(x)', 6, 3), ('a,[d+x]', 7, 6), ('a,#i', 8, 2), ('d,d', 9, 6), ('a,d+x', 0x14, 4), ('a,!a+x', 0x15, 5), ('a,!a+y', 0x16, 5),
			('a,[d]+y', 0x17, 6), ('d,#i', 0x18, 5), ('(x),(y)', 0x19, 5)):
		_add(_name, _form, _code + _low, _cycles)
for _name, _code in (('asl', 0x00), ('rol', 0x20), ('lsr', 0x40), ('ror', 0x60), ('dec', 0x80), ('inc', 0xa0)):
	for _form, _low, _cycles in (('d', 0x0b, 4), ('d+x', 0x1b, 5), ('!a', 0x0c, 5), ('a', 0x1c, 2)):
		_add(_name, _form, _code + _low, _cycles)
for _line in '''nop - 00 2|brk - 0f 8|clrp - 20 2|setp - 40 2|clrc - 60 2|setc - 80 2|ei - a0 3|di - c0 3|clrv - e0 2|notc - ed 3|sleep - ef 3|stop - ff 3|ret - 6f 5|reti - 7f 6
	push psw 0d 4|push a 2d 4|push x 4d 4|push y 6d 4|pop psw 8e 4|pop a ae 4|pop x ce 4|pop y ee 4|tset !a 0e 6|tclr !a 4e 6
	bpl r 10 2 2|bmi r 30 2 2|bvc r 50 2 2|bvs r 70 2 2|bcc r 90 2 2|bcs r b0 2 2|bne r d0 2 2|beq r f0 2 2|bra r 2f 4
	decw d 1a 6|incw d 3a 6|cmpw ya,d 5a 4|addw ya,d 7a 5|subw ya,d 9a 5|movw ya,d ba 5|movw d,ya da 5|inc x 3d 2|dec x 1d 2|inc y fc 2|dec y dc 2
	mov x,a 5d 2|mov a,x 7d 2|mov x,sp 9d 2|mov sp,x bd 2|mov a,y dd 2|mov y,a fd 2|cmp x,!a 1e 4|cmp x,d 3e 3|cmp x,#i c8 2|cmp y,!a 5e 4|cmp y,d 7e 3|cmp y,#i ad 2
	jmp [!a+x] 1f 6|jmp !a 5f 3|call !a 3f 8|pcall i 4f 6|cbne d,r 2e 5 2|cbne d+x,r de 6 2|dbnz d,r 6e 5 2|dbnz y,r fe 4 2
	mov y,#i 8d 2|mov x,#i cd 2|mov a,#i e8 2|mov d,#i 8f 5|div ya,x 9e 12|mul ya cf 9|xcn a 9f 5|das a be 3|daa a df 3|mov (x)+,a af 4|mov a,(x)+ bf 4
	mov d,a c4 4|mov !a,a c5 5|mov (x),a c6 4|mov [d+x],a c7 7|mov !a,x c9 5|mov d,y cb 4|mov !a,y cc 5|mov d+x,a d4 5|mov !a+x,a d5 6|mov !a+y,a d6 6|mov [d]+y,a d7 7|mov d,x d8 4|mov d+y,x d9 5|mov d+x,y db 5
	mov a,d e4 3|mov a,!a e5 4|mov a,(x) e6 3|mov a,[d+x] e7 6|mov x,!a e9 4|mov y,d eb 3|mov y,!a ec 4|mov a,d+x f4 4|mov a,!a+x f5 5|mov a,!a+y f6 5|mov a,[d]+y f7 6|mov x,d f8 3|mov x,d+y f9 4|mov d,d fa 5|mov y,d+x fb 4
	or1 c,m 0a 5|or1 c,/m 2a 5|and1 c,m 4a 4|and1 c,/m 6a 4|eor1 c,m 8a 5|mov1 c,m aa 4|mov1 m,c ca 6|not1 m ea 5'''.replace('\n', '|').split('|'):
	_words = _line.split()
	_add(_words[0], _words[1].strip('-'), int(_words[2], 16), int(_words[3]), int(_words[4]) if len(_words) > 4 else 0)
for _n in range(8):
	_add('set1', f'b{_n}', _n << 5 | 0x02, 4)
	_add('clr1', f'b{_n}', _n << 5 | 0x12, 4)
	_add('bbs', f'b{_n},r', _n << 5 | 0x03, 5, 2)
	_add('bbc', f'b{_n},r', _n << 5 | 0x13, 5, 2)
for _n in range(16):
	_add('tcall', str(_n), _n << 4 | 0x01, 8)

SIZE = {'d': 1, 'i': 1, 'r': 1, 'b': 1, 'a': 2, 'm': 2}
_fixed = {'a', 'x', 'y', 'ya', 'sp', 'psw', 'c', '(x)', '(x)+', '(y)'}


def parts(form):
	"""Returns the kinds of the bytes behind the first, in the order of the operands: 'd,#i' gives ['d', 'i']."""
	found = []
	for word in form.split(',') if form else []:
		word = word.strip('/')
		if word in _fixed or word.isdigit():
			continue
		kind = 'm' if word == 'm' else word[0] if word[0] in 'rb' else re.sub(r'[^dai]|(?<=[da])\+.', '', word.replace('+x', '').replace('+y', ''))
		found.append(kind[0])
	return found


LENGTH = {code: 1 + sum(SIZE[p] for p in parts(form)) for (_, form), (code, _, _) in TABLE.items()}


class Mistake(Exception):
	pass


def _split(text):
	"""Splits operands at the commas that are not inside brackets."""
	out, depth, now = [], 0, ''
	for c in text:
		depth += (c in '([') - (c in ')]')
		if c == ',' and not depth:
			out.append(now.strip())
			now = ''
		else:
			now += c
	return out + [now.strip()] if now.strip() or out else []


def _operand(text, name):
	"""Returns (form, expressions) of one operand; the form still has 'd' where it may also be a branch."""
	low = text.lower().replace(' ', '')
	if low in _fixed: return low, []
	if low[0] == '#': return '#i', [text[1:]]
	if low.startswith('[!') and low.endswith('+x]'): return '[!a+x]', [text.strip()[2:].rstrip(']').rsplit('+', 1)[0]]
	if low[0] == '[' and low.endswith('+x]'): return '[d+x]', [text.strip()[1:].rstrip(']').rsplit('+', 1)[0]]
	if low[0] == '[' and low.endswith(']+y'): return '[d]+y', [text.strip()[1:].rsplit(']', 1)[0]]
	wide, body = ('!a', text.strip()[1:]) if low[0] == '!' else ('d', text)
	if low.endswith(('+x', '+y')): return wide + low[-2:], [body.rsplit('+', 1)[0]]
	if low[0] == '/': return '/m', [body[1:]]
	return wide, [body]


class Program:
	"""What build() made: memory (all 64 KB of the sound chip), filled (1 where a byte was written), names {label or constant: number}."""
	def __init__(self):
		self.memory, self.names, self.filled = bytearray(65536), {}, bytearray(65536)

	@property
	def used(self):
		"""[(first address, the one behind the last)] of every stretch that was written."""
		spans, first = [], None
		for at, f in enumerate(bytes(self.filled) + b'\0'):
			if f and first is None: first = at
			if not f and first is not None:
				spans.append((first, at))
				first = None
		return spans


def build(source, **numbers):
	"""Assembles a text and returns a Program. Numbers can be given names from outside."""
	program = Program()
	names = program.names
	names.update(numbers)
	help_ = {'low': lambda n: n & 255, 'high': lambda n: n >> 8 & 255, '__builtins__': {}}
	lines = source.split('\n')

	def value(text, last, at):
		"""The number that an expression means. In the first round (last = False) a label may still be unknown: then it counts as $1234, and
		the second round puts the true number in."""
		text = re.sub(r'\$([0-9a-fA-F]+)', r'0x\1', text).replace('/', '//')
		try:
			return int(eval(text, help_, {**names, 'here': at}))
		except NameError as e:
			if last: raise Mistake(str(e))
			return 0x1234
		except SyntaxError:
			raise Mistake(f'what is "{text}"?')

	for last in (False, True):
		at = 0

		def put(data):
			"""Lays bytes down at the place where we are and goes on behind them. Only the second round writes; the first one just counts."""
			nonlocal at
			if last:
				if at + len(data) > 65536: raise Mistake('behind the end of the memory')
				if any(program.filled[at:at + len(data)]): raise Mistake(f'something is already at {at:04x}')
				program.memory[at:at + len(data)] = data
				program.filled[at:at + len(data)] = b'\1' * len(data)
			at += len(data)
		for number, line in enumerate(lines, 1):
			try:
				line = re.sub(r";.*", '', line) if "'" not in line else re.sub(r";[^']*$", '', line)
				found = re.match(r'\s*([A-Za-z_][\w.]*):', line)
				if found:
					name = found[1]
					if not last and name in names: raise Mistake(f'{name} is there twice')
					if last and names[name] != at: raise Mistake(f'{name} has moved')
					names[name] = at
					line = line[found.end():]
				found = re.match(r'\s*([A-Za-z_]\w*)\s*=\s*(.+)', line)
				if found:
					names[found[1]] = value(found[2], last, at)
					continue
				words = line.split(None, 1)
				if not words: continue
				name, rest = words[0].lower(), words[1].strip() if len(words) > 1 else ''
				if name == 'org': at = value(rest, True, at); continue
				if name == 'ds': put(bytes(value(rest, True, at))); continue
				if name in ('db', 'dw'):
					data = b''
					for item in _split(rest):
						if item[0] == "'": data += item[1:-1].encode()
						else: data += (value(item, last, at) & 0xffff).to_bytes(2, 'little')[:1 if name == 'db' else 2]
					put(data)
					continue
				operands = [_operand(o, name) for o in _split(rest)]
				if name in ('tcall',): form, numbers_ = str(value(operands[0][1][0], last, at)), []
				else:
					forms, numbers_ = [f for f, _ in operands], [e for _, es in operands for e in es]
					if name in ('set1', 'clr1', 'bbs', 'bbc'):
						numbers_[0], bit = numbers_[0].rsplit('.', 1)
						forms[0] = 'b' + bit.strip()
					if name in ('bpl', 'bmi', 'bvc', 'bvs', 'bcc', 'bcs', 'bne', 'beq', 'bra', 'cbne', 'dbnz', 'bbs', 'bbc'): forms[-1] = 'r'
					if name == 'pcall': forms[0] = 'i'
					if name in ('or1', 'and1', 'eor1', 'mov1', 'not1'): forms = [f.replace('!a', 'm').replace('d', 'm') if f != 'c' else f for f in forms]
					form = ','.join(forms)
				if (name, form) not in TABLE: raise Mistake(f'there is no "{name} {form}"')
				code = TABLE[name, form][0]
				kinds, behind = parts(form), at + LENGTH[code]
				data = []
				if len(kinds) != len(numbers_): raise Mistake('a register where a number should stand (is a label named like one?)')
				for kind, text in zip(kinds, numbers_):
					if kind == 'm':
						text, bit = text.rsplit('.', 1)
						data.append(((value(text, last, at) & 0x1fff) | int(bit) << 13).to_bytes(2, 'little'))
						continue
					n = value(text, last, at)
					if kind == 'a': data.append((n & 0xffff).to_bytes(2, 'little'))
					elif kind == 'r':
						n -= behind
						if last and not -128 <= n < 128: raise Mistake(f'the branch is too long ({n})')
						data.append(bytes([n & 255]))
					else:
						if last and kind == 'i' and not -128 <= n < 256: raise Mistake(f'{n} is no byte')
						data.append(bytes([n & 255]))
				# Two operands of the direct page, or a number for it: the chip wants the source first
				if form in ('d,d', 'd,#i'): data.reverse()
				put(bytes([code]) + b''.join(data))
			except Mistake as e:
				raise Mistake(f'line {number}: {e}: {line.strip()}') from None
	return program
