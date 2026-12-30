# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""The packed form in which strokes and voice tables lie in the ROM. The main processor unpacks them while it sends them.

	codes, packed = pack.all_(strokes, tables)	strokes, tables: lists of stretches (bytes). codes: Codes, for all of them together; packed: ([bytes, ...], [bytes, ...])
	codes.data(address) -> bytes			the codes as they lie in the ROM, if they begin at this address of their bank
	unpack(packed, length, kind, codes) -> bytes	`length` bytes come out; stops with a Broken if the packed bytes do not say exactly that. kind: STROKES or TABLE

THE FORM. Bits, the highest of each byte first; the last byte is filled up with zeros. A stretch is a row of symbols. Which code a symbol is written in depends on what stands at this place (its CONTEXT), and no code is
longer than 8 bits: so 256 entries of 16 bits say it all, and one look at the next 8 bits finds the symbol. An entry: bits 0 to 7 its value; bits 9 to 12 how many bits it takes; bit 14 a copy; bit 15 the next 8 bits
are the value (rare ones have no code of their own).
	value 0 to 255			this byte; where a volume stands (register 0 or 1 of a voice) it is added to what this register got last, 0 at the beginning
	copy 0 to 20			LENGTHS[c] bytes from as far back as the last copy
	copy 21 to 41			LENGTHS[c - 21] bytes from a new distance: a symbol of the code FAR = (distance - 1) / 256, then 8 bits (distance - 1) AND 255; if the first is 0, a symbol of the code NEAR instead of those 8 bits
A length has a base and some bits behind it, in front of the distance. A copy may read what it has just written. There is no end mark.

CONTEXTS of strokes: the first byte of a stroke 0 to 4 (behind WAIT or at the beginning, a run, OFF, ON, EON or ROOM), its order 5 + the low half of the first byte, the value of a register 21 + register, the last byte
of ON 29, of ROOM 30. Of the voice table: 1 if the byte before is not 0. The codes are made anew in every build, from the songs that are in it (pack.cpp); contexts that are much alike share one."""
import functools, hashlib, os, struct, subprocess
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.realpath(os.path.join(HERE, '..', '..', '..'))
STROKES, TABLE = 0, 1
WINDOW = {STROKES: 0xc000, TABLE: 0x4000}		# bytes of work RAM: so far back a copy may reach. A song that fits in with its intro and its round is unpacked once and stays there
CONTEXTS = {STROKES: 31, TABLE: 2}
BASE = 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 12, 14, 18, 22, 30, 38, 54, 70, 102, 134, 198
EXTRA = 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6
NEW = len(BASE)
COPY, PLAIN = 0x4000, 0x8000


class Broken(Exception):
	"""Packed bytes that nothing can be made of."""


class Codes:
	"""of[kind]: for each context of this kind, then for FAR and NEAR, the number of its table; tables: 256 entries each."""
	def __init__(self): self.of, self.tables = {}, []

	def add(self, kind, of, tables):
		n = len(self.tables)
		self.of[kind] = [n + i for i in (*of, len(tables) - 2, len(tables) - 1)]
		self.tables += tables

	def data(self, address=0):
		"""First for each context of the strokes, FAR, NEAR, then the same for the table, the address of its table in the bank; then the tables."""
		order = [i for kind in (STROKES, TABLE) for i in self.of[kind]]
		begin = address + 2 * len(order)
		return struct.pack(f'<{len(order)}H', *(begin + 512 * i for i in order)) + b''.join(struct.pack('<256H', *t) for t in self.tables)


@functools.lru_cache(None)
def program():
	source = os.path.join(HERE, 'pack.cpp')
	made = os.path.join(ROOT, 'build', 'own', 'pack', hashlib.sha1(open(source, 'rb').read()).hexdigest()[:12])
	if not os.path.exists(made):
		os.makedirs(os.path.dirname(made), exist_ok=True)
		new = f'{made}.{os.getpid()}'
		subprocess.run([os.environ.get('CXX', 'g++'), '-O2', '-std=c++17', '-pthread', '-o', new, source], check=True)
		os.replace(new, made)
	return made


def some(kind, stretches):
	"""(the numbers of the contexts' tables, the tables, the packed stretches)"""
	if not any(stretches): return [0] * CONTEXTS[kind], [[2 << 8] * 256] * 3, [b''] * len(stretches)
	word = lambda *x: struct.pack(f'<{len(x)}I', *x)
	out = subprocess.run([program()], input=word(kind, WINDOW[kind], CONTEXTS[kind], len(stretches), *map(len, stretches)) + b''.join(stretches), stdout=subprocess.PIPE, check=True).stdout
	at = 0
	def words(n):
		nonlocal at
		at += 4 * n
		return struct.unpack_from(f'<{n}I', out, at - 4 * n)
	many = words(1)[0]
	of, tables = words(CONTEXTS[kind]), []
	for _ in range(many): tables.append(list(struct.unpack_from('<256H', out, at))); at += 512
	packed = []
	sizes = words(len(stretches))
	for n in sizes: packed.append(out[at:at + n]); at += n
	assert at == len(out)
	return list(of), tables, packed


def all_(strokes, tables):
	codes, packed = Codes(), []
	for kind, stretches in ((STROKES, strokes), (TABLE, tables)):
		of, made, small = some(kind, stretches)
		codes.add(kind, of, made)
		packed.append(small)
		for a, b in zip(stretches, small):
			if unpack(b, len(a), kind, codes) != a: raise Broken('pack.cpp and pack.py do not say the same')
	return codes, packed


class Bits:
	"""Bits of a row of bytes."""
	def __init__(self, data): self.data, self.at = data + bytes(2), 0

	def look(self):
		i = self.at >> 3
		return (self.data[i] << 8 | self.data[i + 1]) >> 8 - (self.at & 7) & 255 if i + 1 < len(self.data) else 0

	def take(self, n):
		if not n: return 0
		x = self.look() >> 8 - n
		self.at += n
		if self.at > 8 * (len(self.data) - 2): raise Broken('it ends too early')
		return x

	def rest(self): return len(self.data) - 2 - (self.at + 7 >> 3)


def unpack(packed, length, kind, codes):
	bits, out, back = Bits(packed), bytearray(), 0
	of, tables = codes.of[kind], codes.tables
	have, state, x, left, before = [0] * 128, 0, 0, 0, 0			# state: 0 the first byte of a stroke, 1 its order, 2 values of registers, 3 one more byte
	def symbol(context):
		entry = tables[of[context]][bits.look()]
		n = entry >> 9 & 15
		if not n: raise Broken('no symbol has this code')
		bits.take(n)
		return (0, bits.take(8)) if entry & PLAIN else (entry & COPY, entry & 255)
	while len(out) < length:
		less = 0
		if kind == TABLE: context = int(bool(out and out[-1]))
		elif state == 0: context = before
		elif state == 1: context = 5 + (x & 15)
		elif state == 2:
			context = 21 + (x & 7)
			if x & 7 < 2: less = have[x]
		else: context = 26 + before					# (29 or 30)
		copy, value = symbol(context)
		if not copy: new = bytes([value + less & 255])
		else:
			if value >= 2 * NEW: raise Broken(f'a copy of the kind {value}')
			many = BASE[value % NEW] + bits.take(EXTRA[value % NEW])
			if value >= NEW:
				back = symbol(CONTEXTS[kind])[1]
				back = 1 + (back << 8 | bits.take(8) if back else symbol(CONTEXTS[kind] + 1)[1])
			if not 0 < back <= min(len(out), WINDOW[kind]): raise Broken(f'a copy from {back} bytes back, there are {len(out)}')
			new = bytes(out[-back:]) if back <= many else bytes(out[-back:len(out) - back + many])
			new = (new * (many // len(new) + 1))[:many]
		out += new
		if kind == STROKES:
			for b in new:
				if state == 0: x, state = b, 1
				elif state == 1:
					if b < 16: left, state, x = b // 2 + 1, 2, x & 127
					else: before, state = {18: 2, 20: 3, 22: 4, 24: 4}.get(b, 0), 3 if b in (20, 24) else 0
				elif state == 2:
					have[x], x, left = b, x + 1 & 127, left - 1
					if not left: before, state = 1, 0
				else: state = 0
	if len(out) != length or bits.rest(): raise Broken(f'{len(out)} bytes for {length}, {bits.rest()} packed ones left')
	return bytes(out)
