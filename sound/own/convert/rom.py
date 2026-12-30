# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Everything of the sound in the cartridge: records of the songs, tables, and the areas of 32 KB that hold them.

	entry = song_entry(name, made, laid, rows)			a song as a head with places for addresses, and its pieces of bytes; its strokes and its voice table are still as they are
	entries = packed(entries, folder)				the same with those packed: all songs of the cartridge together, for they share their codes (pack.py)
	size_of(bank, low)				bytes of an area: 32 KB, 16 less where the mark of a megabyte stands behind it; from `low` on, if it is the end of one that the game fills in part
	ends_of_areas()					such ends of areas, from places.txt
	Rom(...).write(folder)						areas/BB.bin, own_tables.inc, sound_data.inc, sound.s, sound.cfg, rom.json

Equal bytes stand in the cartridge once, whoever wants them. A piece never crosses a border of 32 KB, so whoever reads it needs no look at the bank. Only the strokes of a song may be
longer: such a piece begins at $BB:0000 of a bank of 64 KB ($E0 to $E7) and stays in it. The tables that the game looks things up in lie together at
the beginning of bank $E0, the records of the songs behind them, and those that find no place there at $E0:8000. Areas: BBl.bin is $BB:0000-7FFF (only in $E0 to $E7), BB.bin is $BB:8000-FFFF. AREAS are the ones that the whole game leaves free;
if one of them is taken, the game's linker stops.
"""
import collections, hashlib, json, os, pickle, struct, sys
HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path: sys.path.insert(0, HERE)
import pack, samples, share, strokes, table

AREA = 0x8000
AREAS = [(b, low) for b in range(0xe0, 0xe8) for low in (0, 0x8000)] + [(b, 0x8000) for b in (0x2a, *range(0x2c, 0x30), 0x37, *range(0x3c, 0x40), *range(0x80, 0xb8), *range(0x02, 0x20))] \
	+ [(0x29, 0x8000)]			# (bank, first address), in the order in which they are filled. $02 to $1F: the rest of megabyte 0, whose code lies in megabyte 7. In the last one the sprites' tiles would grow: only when nothing else is left
MARKED, MARK = (0x1f, 0x3f, 0x9f, 0xbf, 0xcf, 0xdf, 0xef, 0xff), 16			# the last 16 bytes of these banks say which megabyte this is (src/platform/header.s): an area ends before them
MOST = 0xffff								# bytes of such a piece
SETS, SONGS = ('original', 'snes', 'final'), 64
HEAD, LOAD = 48, 13							# bytes of a song's record, of a load in it
LONG_KINDS = 'strokes',					# what may cross the middle of a bank
PACKED = {'strokes': pack.STROKES, 'table': pack.TABLE}
UNPACKED = {'strokes': 0xffffff, 'table': 0xffff}			# bytes that they may have before they are packed: as far as the game's side counts
WHOLE = {'strokes': 16, 'table': 32}					# bits of a record's first byte: intro and round are one stretch (they fit into the work RAM together)
JINGLE = 0x0f00, 0x0800							# bytes of work RAM for the strokes and the voice table of a jingle, beside those of the song that stands
SIGNS = 0xffb0, 0x40ffb0						# places in the file where loaders look for a header


class TooBig(samples.Refused): pass


def size_of(bank, low):
	"""Bytes of the area that begins at $BB:low."""
	return AREA - (low & AREA - 1) - MARK * (bank in MARKED and low >= AREA)


def name_of(bank, low): return f'{bank:02X}' + 'l' * (low < AREA) + f'{low:04X}' * (low & AREA - 1 != 0)
PLACES = os.path.join(HERE, 'places.txt')


def ends_of_areas():
	"""[(bank, first address)]: ends of areas that the game fills only in part, which it leaves to the sound. Each reaches to the end of its half of the bank."""
	out = []
	for line in open(PLACES):
		line = line.split('#')[0].strip()
		if not line: continue
		try: bank, low = (int(x, 16) for x in line.split(':'))
		except ValueError: raise samples.Refused(f'places.txt: "{line}" is no place; they look like 2B:C200')
		if not (0x02 <= bank < 0x40 or 0x80 <= bank < 0xc0 or 0xc1 <= bank < 0xc8 or 0xd0 <= bank < 0xf0) or not 0 <= low < 0x10000 or bank < 0xc0 and low < AREA: raise samples.Refused(f'places.txt: {line} is not in the part of the ROM where sound may lie')
		if any(b == bank and x // AREA == low // AREA for b, x in [*AREAS, *out]): raise samples.Refused(f'places.txt: {line} lies in an area that the sound has already')
		out.append((bank, low))
	return out


class Entry:
	"""head: the record with its loads and long sounds; wants: [(place in the head, number of a piece, first byte in it)]; pieces: [(kind, name, bytes)]"""


def three(x):
	if not 0 <= x < 1 << 24: raise samples.Refused(f'{x} does not fit into three bytes')
	return x.to_bytes(3, 'little')


def too_long(kind, what, data, whose, packed=True):
	most = MOST if kind in LONG_KINDS else AREA
	if not packed and kind in PACKED: most = UNPACKED[kind]
	if len(data) > most: raise samples.Refused(f'{whose}: {what} has {len(data):,} bytes; a piece in the ROM has {most:,} at most' if packed else f'{whose}: {what} has {len(data):,} bytes before it is packed; {most:,} are possible')


def song_entry(name, made, laid, rows, fade=0, walk=None, jingle=0):
	"""jingle: the step at which it is over: it is played while another song stands. fade: how long one of the 50 steps of a fade is, in 1/16 of our 2 ms; 0 = 20 ms. walk: 16 rows of the echo's filter, if it walks."""
	e = Entry()
	e.name, e.pieces, e.wants = name, [], []
	def piece(kind, what, data):
		"""Puts bytes among the pieces of the song and returns their number. The same bytes get the number that they have already; no bytes:
		None."""
		if not data: return None
		too_long(kind, what, data, name, False)
		for i, p in enumerate(e.pieces):
			if p[2] == data: return i
		e.pieces.append((kind, what, data))
		return len(e.pieces) - 1
	head = bytearray(HEAD)
	def want(place, i, skip=0):
		if i is not None: e.wants.append((place, i, skip))
	head[0] = samples.FLAGS_ECHO * bool(laid.delay) | samples.FLAGS_RINGS * bool(laid.rings) | samples.FLAGS_WALK * bool(walk)
	s = laid.settings
	head[1:6] = bytes([laid.page, laid.delay, s[strokes.EFB], s[strokes.EVOL[0]], s[strokes.EVOL[1]]])
	head[6:14] = bytes(s[r] for r in strokes.FIR)
	struct.pack_into('<H', head, 14, laid.end)
	for k, (part, mine) in enumerate(((made.intro, rows[0]), (made.round, rows[1]))):
		head[28 + 3 * k:31 + 3 * k] = three(part.length)
		head[40 + 3 * k:43 + 3 * k] = three(len(part.data))
	for place, kind, what, parts in ((16, 'strokes', 'strokes', (made.intro.data, made.round.data)), (22, 'table', 'voice table', [table.pack(x) for x in rows])):
		if sum(map(len, parts)) <= pack.WINDOW[PACKED[kind]]:
			head[0] |= WHOLE[kind]
			want(place, piece(kind, what, b''.join(parts)))
		else:
			for k, data in enumerate(parts): want(place + 3 * k, piece(kind, f"{what}, {('intro', 'round')[k]}", data))
	if len(laid.loads) > 255 or len(laid.streams) > 255: raise samples.Refused(f'{name}: {len(laid.loads)} loads and {len(laid.streams)} long sounds; at most 255 of each')
	if jingle:
		plain = [sum(len(x.data) for x in (made.intro, made.round)), 4 * sum(map(len, rows))]
		if walk or laid.streams or any(n > most for n, most in zip(plain, JINGLE)) or made.intro.length + made.round.length > 0x7000: raise samples.Refused(f'{name}: a jingle has one stretch of {JINGLE[0]:,} bytes of notes and {JINGLE[1]:,} of voice table at most, 57 s and no walking filter; this one has {plain}')
		head[0] |= samples.FLAGS_JINGLE
		fade = laid.sounds_end - samples.JINGLE
	begins = made.intro.length
	head[34:40] = bytes([len(laid.loads), laid.before, laid.again, len(laid.streams), sum(x['step'] < begins for x in laid.streams), made.drums])
	struct.pack_into('<H', head, 46, fade)
	if jingle: struct.pack_into('<H', head, 37, jingle)
	for p in laid.loads:
		want(len(head) + 6, piece(p.kind, p.name, p.whole or p.data), p.skip)
		head += three(max(p.after, 0)) + three(p.must) + bytes(3) + struct.pack('<2H', p.at, len(p.data))
	for x in laid.streams:
		want(len(head) + 4, piece('long sound', x['name'], x['data']))
		ring = laid.rings[x['ring'] - 1]
		head += three(x['step']) + bytes([x['ring'] | x['voice'] << 4]) + bytes(3) + struct.pack('<3HBH', x['blocks'], 0xffff if x['on'] is None else x['on'], x['pitch'], ring['blocks'], ring['at']) + three(x['steps']) + b'\0'
	for row in walk or (): head += bytes(x & 255 for x in row)
	e.head = bytes(head)
	return e


def packed(entries, folder):
	"""entries: {key: (name, Entry)}. Returns (Codes, the same with packed strokes and tables). The last answer is kept in the folder: it takes 20 seconds for all songs."""
	plain = {kind: list(dict.fromkeys(data for _, e in entries.values() for what, _, data in e.pieces if what == kind)) for kind in PACKED}
	key = hashlib.sha1(b''.join(open(os.path.join(HERE, f), 'rb').read() for f in ('pack.py', 'pack.cpp')) + b''.join(hashlib.sha1(x).digest() for some in plain.values() for x in (*some, b'')) + repr(pack.WINDOW).encode()).hexdigest()
	file, was = os.path.join(folder, 'kept', 'packed.pickle'), None
	if os.path.exists(file):
		try: was = pickle.load(open(file, 'rb'))
		except Exception: pass			# (cut off while it was written)
	if not was or was[0] != key:
		was = key, *pack.all_(plain['strokes'], plain['table'])
		os.makedirs(os.path.dirname(file), exist_ok=True)
		pickle.dump(was, open(f'{file}.new', 'wb'))
		os.replace(f'{file}.new', file)
	small, out = {kind: dict(zip(plain[kind], was[2][PACKED[kind]])) for kind in PACKED}, {}
	for k, (name, e) in entries.items():
		new = Entry()
		new.name, new.head, new.wants, new.pieces = e.name, e.head, e.wants, [(kind, what, small[kind][data] if kind in PACKED else data) for kind, what, data in e.pieces]
		out[k] = name, new
	return was[1], out


def facts(set_, number, name, made, laid, rows, entry):
	"""What songs/<set>/<NAME>.json says: for whoever wants to know where a byte lies."""
	groups = lambda part: [[at, strokes.cost(events), b - a] for (at, events), a, b in zip(part.groups, *ends(part))]
	return {'set': set_, 'number': number, 'name': name, 'intro': made.intro.length, 'round': made.round.length, 'moved': made.moved, 'least_ms': made.least, 'drums': made.drums,
		'end': laid.end, 'room': laid.room, 'used': laid.used, 'whole': laid.whole, 'turns': laid.turns, 'echo': {'page': laid.page, 'delay': laid.delay, 'at': laid.page << 8, 'bytes': laid.end - (laid.page << 8), 'settings': {f'{r:02x}': x for r, x in laid.settings.items()}},
		'before': laid.before, 'again': laid.again,
		'memory': [{'kind': p.kind, 'name': p.name, 'at': p.at, 'bytes': len(p.data), 'must': p.must, 'after': p.after, 'again': p.again, 'read': p.spans} for p in laid.pieces],
		'sounds': [{'name': n, 'number': k, 'at': a, 'loop': b, 'blocks': c} for n, k, a, b, c in laid.sounds], 'unused': laid.unused,
		'long': [{k: v for k, v in x.items() if k != 'data'} for x in laid.streams], 'rings': laid.rings,
		'rom': told(entry), 'record': len(entry.head), 'plain': [len(made.intro.data), len(made.round.data)],
		'rows': rows, 'groups': {'intro': groups(made.intro), 'round': groups(made.round)}}		# (a group: step, cycles, bytes)


def told(entry): return [{'kind': k, 'name': n, 'bytes': len(d)} for k, n, d in entry.pieces]


def ends(part):
	"""Where the bytes of each group begin and end. (A wait of more than 255 steps makes several groups of one.)"""
	by_step, a, out = {}, 0, []
	for end, step in zip(part.ends, part.steps): by_step.setdefault(step, [a, end])[1] = end; a = end
	begins = [by_step[at][0] for at, _ in part.groups]
	return begins, [by_step[at][1] for at, _ in part.groups]


# ---- The cartridge ------------------------------------------------------------------------------------------------------

class Rom:
	"""The sound's part of the cartridge while it is filled. First everybody says what he needs (`want`), then all of it gets a place at once
	(`lay`), then the bytes are written (`put`).
	free	[[bank, first address, bytes used]], an area each		bytes	what lies in each of them
	users	{bytes: [(kind, name, whose)]}: equal bytes stand once		where	{bytes: address}, from `lay` on"""
	def __init__(self, areas=AREAS):
		self.free = [[b, low, 0] for b, low in areas]		# bank, first address, bytes used
		self.bytes, self.where, self.users = [bytearray() for _ in areas], {}, collections.defaultdict(list)

	def want(self, data, kind, name, whose):
		"""Says that somebody needs these bytes. They get their place in `lay`."""
		too_long(kind, name, data, whose)
		self.users[bytes(data)].append((kind, name, whose))

	def lay(self, first, second):
		"""The tables (`first` bytes) at the beginning of the first area, the records that found no place behind them (`second` bytes) at the beginning of the second one, then every piece, the big ones first, into the first area where it fits."""
		self.free[0][2], self.free[1][2] = first, second
		for data in sorted(self.users, key=lambda d: (-len(d), d)):
			if len(data) > AREA: place = next((i for i, (b, low, used) in enumerate(self.free[:-1]) if not low and not used and self.free[i + 1] == [b, AREA, 0] and len(data) - AREA <= size_of(b, AREA)), None)		# (both halves of a bank)
			else: place = next((i for i, (b, low, used) in enumerate(self.free) if used + len(data) <= size_of(b, low)), None)
			if place is None: raise TooBig(f'the sound does not fit into its part of the ROM: {sum(map(len, self.users)) + first + second:,} bytes for {sum(size_of(b, low) for b, low, _ in self.free):,}. Ends of areas that the game leaves can be named in places.txt')
			bank, low, used = self.free[place]
			self.where[data] = bank << 16 | low + used
			self.free[place][2] += min(len(data), AREA)
			if len(data) > AREA: self.free[place + 1][2] = len(data) - AREA

	def put(self, address, data):
		"""Writes bytes at an address of the main processor. What is longer than the rest of its half of the bank goes on in the next half."""
		if (address & 0x7fff) + len(data) > AREA:		# (the strokes of a long song)
			half = AREA - (address & 0x7fff)
			self.put(address + half, data[half:])
			data = data[:half]
		i = next(i for i, (b, low, _) in enumerate(self.free) if b == address >> 16 and low <= address & 0xffff <= low | AREA - 1)
		at = (address & 0xffff) - self.free[i][1]
		if len(self.bytes[i]) < at + len(data): self.bytes[i] += bytes(at + len(data) - len(self.bytes[i]))
		self.bytes[i][at:at + len(data)] = data

	def read(self, address, n):
		"""n bytes from an address, as `put` wrote them."""
		half = AREA - (address & 0x7fff)
		if n > half: return self.read(address, half) + self.read(address + half, n - half)
		i = next(i for i, (b, low, _) in enumerate(self.free) if b == address >> 16 and low <= address & 0xffff <= low | AREA - 1)
		at = (address & 0xffff) - self.free[i][1]
		return bytes(self.bytes[i][at:at + n])


def file_place(bank, address):
	"""Where a byte of the main processor's memory lies in the ROM's file."""
	if bank >= 0xc0: return {0xc: 7, 0xd: 4, 0xe: 5, 0xf: 6}[bank >> 4] << 20 | (bank & 15) << 16 | address
	return (bank & 0x3f if bank < 0x80 else (bank & 0x3f) + 0x40) << 15 | address & 0x7fff


def build(entries, layout, effects, folder_of_effects, folder, instead=None, house=None):
	"""entries: {(set, number): (name, Entry)}; layout: rooms.layout(effects). Writes the areas and tables; returns the Rom with .names {label: address}.
	instead: {number: number of the same soundtrack's song that stands in the table under it if there is no such song}
	house: (number, room, song, another one): in the table this number is the same soundtrack's `song`, or if it has none, the other one; only this room asks for it"""
	areas = AREAS + ends_of_areas()
	rom = Rom(areas)
	codes, entries = packed(entries, folder)
	entries = share.shared(entries, Entry, HEAD, LOAD)
	rom.entries = entries
	recordings = {int(n): open(os.path.join(folder_of_effects, e['recording']), 'rb').read() for n, e in effects['effects'].items() if e['rom']}
	for n, data in recordings.items(): rom.want(data, 'recording', effects['effects'][str(n)]['name'], 'effects')
	for b in layout.pieces: rom.want(b.data, 'effects piece', f'piece {b.number}', 'effects')
	code = samples.driver()[0]
	rom.want(code, 'driver', 'driver.bin', 'driver')
	guest = samples.guest()[1]
	rom.want(guest, 'driver', 'park.bin', 'driver')
	rom.want(codes.data(), 'codes', 'codes of the packed strokes and voice tables', 'all')
	for (set_, number), (name, e) in entries.items():
		for kind, what, data in e.pieces: rom.want(data, kind, what, f'{set_}/{name}')
	# The tables, one after the other. First only their sizes are known, then the addresses in them.
	all_ = {int(n): e for n, e in effects['effects'].items()}
	rank = {n: e['rank'] for n, e in all_.items()}
	if sorted(rank.values()) != list(range(1, len(rank) + 1)): raise samples.Refused('the ranks of the effects are not 1, 2, 3 ... each once')
	records = {}
	for key, (name, e) in sorted(entries.items(), key=lambda x: (SETS.index(x[0][0]), x[0][1])): records.setdefault(e.head + repr([(p, skip, e.pieces[i][2]) for p, i, skip in e.wants]).encode(), []).append(key)	# (a song that two sets have in the same form has one record)
	base, names = areas[0][0] << 16 | areas[0][1], {}
	at = base
	for name, size in ('SONG_TABLE', 3 * SONGS * len(SETS)), ('SFX_OF', 128), ('GUN_RIVALS', 2 * 16), ('EFFECT_TABLE', 16 * 128), ('PIECES', 8 * len(layout.pieces)), ('LISTS_GUNS', 2 * 16), ('LISTS_ROOMS', 2 * 128), ('LISTS_EFFECTS', 2 * 128):
		names[name] = at
		at += size
	texts, lists, lists_at = bytearray(), {}, at				# lists of pieces (a count, then numbers) and rows of loudness: equal ones stand once
	def listed(data):
		if data not in lists: lists[data] = lists_at + len(texts); texts.extend(data)
		return lists[data]
	some = lambda numbers: listed(bytes([len(numbers), *numbers])) if numbers else 0		# (0 = an empty list)
	names['LIST_ALWAYS'] = some(layout.always)
	of_effects = {rank[n]: some(x) for n, x in layout.effects.items()}
	lists_of = {'LISTS_GUNS': [some(layout.guns.get(w)) for w in range(16)], 'LISTS_ROOMS': [some(layout.rooms.get(i)) for i in range(128)], 'LISTS_EFFECTS': [of_effects.get(i, 0) for i in range(128)]}
	loud = {n: listed(bytes(e['loudness'][:1] if e['endless'] else e['loudness'])) for n, e in all_.items()}
	short = min(layout.pieces, key=lambda b: len(b.data))
	if len(short.data) < 3: raise samples.Refused(f'piece {short.number} of the effects has {len(short.data)} bytes; a message has three at least')
	at = lists_at + len(texts)
	places, over = {}, areas[1][0] << 16 | areas[1][1]			# (the game finds a record by three bytes, so it may lie anywhere; the tables before it must lie together)
	for key, users in records.items():
		size = len(entries[users[0]][1].head)
		if at + size - base <= AREA: here, at = at, at + size
		else: here, over = over, over + size
		for user in users: places[user] = here
	more = over - (areas[1][0] << 16 | areas[1][1])
	if at - base > AREA or more > AREA: raise samples.Refused(f'the tables and records of the sound have {at - base + more:,} bytes; they must fit into two areas of {AREA:,}')
	rom.lay(at - base, more)
	table_ = dict(places)
	for new, old in (instead or {}).items():
		for s in SETS:
			if (s, new) in places or (s, old) not in places: continue
			name, e = entries[s, old]
			end = int.from_bytes(e.head[14:16], 'little')
			if end > layout.lowest: raise samples.Refused(f'{s}: {name} plays as song {new}, too, and that one may meet any room: it must end at {layout.lowest:04x} in the sound memory, and not at {end:04x}')
			table_[s, new] = places[s, old]
	for s in SETS if house else ():
		new, room, *either = house
		there = next((k for k in either if (s, k) in places), None)
		if there is None: continue
		name, e = entries[s, there]
		end = int.from_bytes(e.head[14:16], 'little')
		if end > layout.low[room]: raise samples.Refused(f'{s}: {name} plays in room {room}, too: it must end at {layout.low[room]:04x} in the sound memory, where the effects of that room begin, and not at {end:04x}')
		table_[s, new] = places[s, there]
	rom.reprises = sum(1 << i for i, s in enumerate(SETS) if any(table_.get((s, new), 0) not in (0, table_.get((s, old), 0)) for new, old in (instead or {}).items()))
	rom.put(names['SONG_TABLE'], b''.join(three(table_.get((s, k), 0)) for s in SETS for k in range(SONGS)))
	rom.put(names['SFX_OF'], bytes(rank[n] ^ 0xff if n in rank else 0 for n in range(128)))
	rom.put(names['GUN_RIVALS'], struct.pack('<16H', *(sum(1 << v for v in layout.rivals.get(w, ())) for w in range(16))))
	rows = bytearray(16 * 128)
	for n, e in all_.items():
		row, scores = bytearray(16), layout.scores.get(n, [])
		row[0] = 0x80 | e['rom'] | e['endless'] << 1 | e['uncut'] << 2 | (len(scores) > 1) << 3 | e['noise'] << 4
		row[1:4] = bytes([12 * e['need'], *e['volumes']])
		struct.pack_into('<2H', row, 4, 0xffff if e['endless'] else e['steps'], 0xffff if e['endless'] else e['body'])
		if e['rom']:
			struct.pack_into('<H', row, 8, len(recordings[n]) // 9)
			row[10:13] = three(rom.where[recordings[n]])
		else:
			struct.pack_into('<H', row, 8, scores[0])
			if len(scores) > 1: struct.pack_into('<HB', row, 10, scores[1], scores[2] - scores[1])
		struct.pack_into('<H', row, 13, loud[n] & 0xffff)
		row[15] = -(-e['second_steps'] // 16)
		rows[16 * rank[n]:16 * rank[n] + 16] = row
	rom.put(names['EFFECT_TABLE'], bytes(rows))
	rom.put(names['PIECES'], b''.join(three(rom.where[b.data]) + struct.pack('<2HB', b.at, len(b.data), 0) for b in layout.pieces))
	for name, list_ in lists_of.items(): rom.put(names[name], struct.pack(f'<{len(list_)}H', *(x & 0xffff for x in list_)))
	rom.put(lists_at, bytes(texts))
	for users in records.values():
		e = entries[users[0]][1]
		head = bytearray(e.head)
		for place, i, skip in e.wants: head[place:place + 3] = three(rom.where[e.pieces[i][2]] + skip)
		rom.put(places[users[0]], bytes(head))
	for data, address in rom.where.items(): rom.put(address, data)
	names['DRIVER'], names['CODES'], names['GUEST'] = rom.where[code], rom.where[codes.data()], rom.where[guest]
	rom.put(names['CODES'], codes.data(names['CODES'] & 0xffff))		# (they begin with the addresses of their tables)
	rom.names, rom.places, rom.tables, rom.more, rom.house = names, places, at - base, more, house[0] if house else 0
	for bank, low_, used in rom.free:
		a = file_place(bank, low_)
		for sign in SIGNS:
			if a <= sign + 79 and sign < a + used and any(rom.read(bank << 16 | low_ + max(sign - a, 0), 80)): raise samples.Refused(f'the bytes at ${sign:06x} of the file belong to the sound; a loader may take them for a header')
	write(rom, entries, layout, effects, folder, rank)
	return rom


def write(rom, entries, layout, effects, folder, rank):
	"""Writes what the game takes from here: the areas, the tables' addresses for the assembler, the linker's lines, and rom.json,
	which says what lies where and whose it is."""
	os.makedirs(os.path.join(folder, 'areas'), exist_ok=True)
	made = []
	for (bank, low, used), data in zip(rom.free, rom.bytes):
		name = name_of(bank, low)
		path = os.path.join(folder, 'areas', name + '.bin')
		if used: open(path, 'wb').write(bytes(data).ljust(size_of(bank, low), b'\0')); made.append((name, bank, low, used))
	for f in os.listdir(os.path.join(folder, 'areas')):		# (what is left from the last time, with another list of areas too)
		if f[:-4] not in [n for n, _, _, _ in made]: os.remove(os.path.join(folder, 'areas', f))
	inc = ['; Made by sound/own/convert/build.py: where the tables of the sound lie', *(f'{k}\t= ${v:06x}' for k, v in rom.names.items()), '']
	inc += [f'PIECES_COUNT\t= {len(layout.pieces)}', f'PIECES_ALWAYS\t= {len(layout.always)}\t; so many of the first ones are always there and share their bytes with nobody', f'SOUND_SONGS\t= {SONGS}', f'SOUND_SETS\t= {len(SETS)}', f'SOUND_THERE\t= {sum(1 << i for i, s in enumerate(SETS) if any(s == of for of, _ in rom.places))}\t; the soundtracks that have songs, bit 0 = Original', f'SOUND_REPRISES\t= {rom.reprises}\t; ... and those whose song 42 is not song 1 again', f'SONG_HOUSE_ROW\t= {rom.house}\t; the song of Cthulhu\'s Abode, 0 = the table has none', f'SOUND_EFFECTS\t= {len(rank)}', f'EFFECTS_FROM\t= ${layout.lowest:04x}\t; below it nothing of the effects ever lies', '']
	inc += [f"SFX_{n}\t= {rank[n]}\t; {effects['effects'][str(n)]['name']}" for n in sorted(rank)]
	open(os.path.join(folder, 'own_tables.inc'), 'w').write('\n'.join(inc) + '\n')
	# For the whole game's build script: the areas, each in a segment of its own, and for its linker's file where those lie. The memories are those of src/platform/platform.cfg, which has $E0 to $EF as whole banks; what lies in one memory stands there in the order of its addresses, or the linker finds no place for it
	line = '; Made by sound/own/convert/build.py\n'
	open(os.path.join(folder, 'sound.s'), 'w').write(line + ''.join(f'.segment "OWN{name.upper()}"\n\t.incbin "areas/{name}.bin"\n' for name, *_ in made))
	open(os.path.join(folder, 'sound.cfg'), 'w').write('\t# The sound: made by sound/own/convert/build.py\n' + ''.join(f"\tOWN{name.upper()}: load = {f'SOUND{bank & 15:X}' if bank >= 0xe0 else f'PICTURES{bank & 15:X}' if bank >= 0xd4 else 'SPRITES' if bank >= 0xd0 else f'CODE{bank & 15:X}' if bank >= 0xc1 else f'SMALL{bank:02X}'}, start = ${bank:02X}{low:04X}, type = ro;\n" for name, bank, low, _ in sorted(made, key=lambda x: x[1:3])))
	open(os.path.join(folder, 'sound_data.inc'), 'w').write(line + '.include "own_tables.inc"\n')
	open(os.path.join(folder, 'driver.inc'), 'w').write(samples.driver_tool().include(*samples.driver()))
	pieces = [{'kind': users[0][0], 'name': users[0][1], 'bank': a >> 16, 'address': a & 0xffff, 'bytes': len(d), 'whose': sorted({w for _, _, w in users})} for d, users in rom.users.items() for a in [rom.where[d]]]
	for name, k, size in ('tables and records', 0, rom.tables), ('more records', 1, rom.more):
		if size: pieces.append({'kind': 'tables', 'name': name, 'bank': rom.free[k][0], 'address': rom.free[k][1], 'bytes': size, 'whose': ['all']})
	json.dump({'pieces': sorted(pieces, key=lambda p: (p['bank'], p['address'])), 'areas': [{'name': n, 'bank': b, 'address': low, 'bytes': u} for n, b, low, u in made], 'names': rom.names,
		'songs': {f'{s}/{entries[s, k][0]}': {'number': k, 'record': a} for (s, k), a in rom.places.items()},
		'effects': {'marks': layout.marks, 'lowest': layout.lowest, 'pieces': [{'number': b.number, 'at': b.at, 'bytes': b.size, 'parts': b.parts} for b in layout.pieces], 'always': layout.always, 'rooms': layout.rooms, 'guns': layout.guns, 'of': layout.effects, 'numbers': layout.numbers}}, open(os.path.join(folder, 'rom.json'), 'w'), indent=1)
