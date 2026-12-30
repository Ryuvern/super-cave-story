# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""The sounds of a song as the chip wants them, and their places in the sound memory.

	data, loop = encode(sound)			a sound of a neutral song as blocks of 9 bytes, checked; loop: the first looped sample or None
	laid = place(song, made, mark)			where everything lies and what has to be loaded when. mark: the first byte that is not the song's

Every sound has an even number (strokes.py gives it) and 8 bytes in the list of samples: from its beginning, from its loop. A sound whose loop begins with a block that predicts may say with "back" where a note
begins that comes back behind a sound effect: there the chip starts anew, and a block that predicts would go on from the effect's last samples. If it says nothing, `bridge` makes a block for the way back; these blocks lie behind the list. What is equal lies there once, also if it is only the end of another sound,
or the end of both (`endings`). A song with "bundle": 900 has its short sounds loaded together, up to so many bytes at a time (`bundled`).
Every sound has one place for the whole song. If they do not all fit side by side, those that only a part of the song needs take turns in the same place (`turns`): then the one that comes back is loaded
again in every round. `laid.loads` says from which step on a piece may be written and at which it must be there; the steps are those of the song's first pass.
"""
import functools, importlib.util, os, struct, sys
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.realpath(os.path.join(HERE, '..', '..', '..'))
if HERE not in sys.path: sys.path.insert(0, HERE)
import strokes, turns

LIST, SONGS = 0x0a00, 0x0b18			# the list of samples; what a song brings begins behind its first 70 entries
JINGLE = 0x0e00					# where the sounds of a jingle begin: in front of them lie its list and what puts the song aside that stands meanwhile (../driver/park.asm). Over a song they lie elsewhere (src/sound/own/jingles.s)
JINGLE_MOST = 0x6000				# bytes that they may have
SENT = 44					# bytes a step that surely go through beside a playing song: a picture sends 600, a recording of an effect takes 200 of them and the notes up to 30; its first blocks come within EARLY
EARLY = 25					# steps that a sample is complete before its first note
LEFT = 10					# steps for which nobody may write over a sound that a voice has left (20 ms)
RELEASE = 5					# steps until a voice is silent when its key goes up
GOES_ON = 16					# steps for which a voice may still read the old sound when a held note goes over to another one
turns.SENT, turns.LEFT = SENT, LEFT
FLAGS_ECHO, FLAGS_RINGS, FLAGS_JINGLE, FLAGS_WALK = 1, 2, 4, 8


class Refused(strokes.Refused): pass


# ---- One sound ---------------------------------------------------------------------------------------------------

def encode(sound, folder=''):
	"""(blocks, first looped sample or None) of a neutral song's sound. It has its blocks already ("brr" as hex, or "file"), or a "wave" with "loop": those are encoded here by our own encoder."""
	name = sound['name']
	if 'brr' in sound:
		try: data = bytes.fromhex(sound['brr'])
		except (TypeError, ValueError): raise Refused(f'the sound "{name}": its "brr" is no row of bytes in hexadecimal digits') from None
	elif 'wave' in sound: data = coded(sound['wave'], sound['loop'])
	elif 'file' not in sound: raise Refused(f'the sound "{name}" has neither "brr" nor "wave" nor "file"')
	else:
		path = os.path.join(folder, sound['file'])
		if not os.path.exists(path): raise Refused(f'the sound "{name}" is missing: there is no {path}')
		data = open(path, 'rb').read()
	loop = sound['loop']
	if not data or len(data) % 9: raise Refused(f'the sound "{name}" has {len(data)} bytes: that is no whole number of blocks of 9')
	if data[0] & 12: raise Refused(f'the sound "{name}" begins with a block of filter {data[0] >> 2 & 3}: it would go on from what the voice has played before. The first block of a sound has filter 0')
	if (odd := next((i for i in range(0, len(data), 9) if data[i] >> 4 > 12), None)) is not None: raise Refused(f'the sound "{name}": block {odd // 9 + 1} has the range {data[odd] >> 4}; the chip knows 0 to 12')
	ends = [i for i in range(0, len(data), 9) if data[i] & 1]
	if not sound.get('stream'):
		if ends != [len(data) - 9]: raise Refused(f'the sound "{name}" has {len(data) // 9} blocks and says that it ends in block {ends[0] // 9 + 1 if ends else "... never"}')
		if (loop is not None) != bool(data[-9] & 2): raise Refused(f'the sound "{name}" {"should go round, but its last block says that it ends" if loop is not None else "should end, but its last block says that it goes round"}')
	if loop is not None and (loop % 16 or not 0 <= loop < len(data) // 9 * 16): raise Refused(f'the loop of the sound "{name}" begins at sample {loop}: it must be a multiple of 16 inside its {len(data) // 9 * 16} samples')
	back = sound.get('back')
	if back is not None:
		if loop is None or back % 16 or not 0 <= back <= loop: raise Refused(f'the sound "{name}": a held note shall come back at sample {back}; that must be a multiple of 16 up to its loop' + (f' at {loop}' if loop is not None else ', and it has none'))
		if data[back // 16 * 9] & 12: raise Refused(f'the sound "{name}": a held note shall come back at sample {back}, where a block of filter {data[back // 16 * 9] >> 2 & 3} stands: it would go on from what the voice has played before')
	return data, loop


def heard(data, loop, n, last=(0, 0)):
	"""The first n samples of a sound, as the chip decodes them. last: the two samples that the voice has played before, the newer one first."""
	out, (p1, p2), i = [], last, 0
	while len(out) < n:
		head = data[i]
		shift, filter_ = head >> 4, head >> 2 & 3
		for byte in data[i + 1:i + 9]:
			for x in byte >> 4, byte & 15:
				s = (x - 16 * (x > 7) << shift) >> 1
				if filter_ == 1: s += p1 + (-p1 >> 4)
				elif filter_ == 2: s += 2 * p1 + (-3 * p1 >> 5) - p2 + (p2 >> 4)
				elif filter_ == 3: s += 2 * p1 + (-13 * p1 >> 6) - p2 + (3 * p2 >> 4)
				p1, p2 = ((max(-32768, min(s, 32767)) + 16384 & 32767) - 16384), p1		# (the chip keeps 15 bits: what is too loud comes out at the other end)
				out.append(p1)
		i = loop // 16 * 9 if head & 1 else i + 9
	return out[:n]


@functools.lru_cache(None)
def bridge(data, loop):
	"""One more block for the way back into a sound's round, or None if the round begins with a block that stands alone.

	A held note that comes back behind an effect begins at the round. If the round's first block predicts, the chip works it out from the voice's last samples, and those are the effect's. Often the round is right again
	after some milliseconds. But if the effect ended in a steep wave, the chip's 15 bits run over, and many a round is noise from then on, until its note ends (HELL's bass: in two of three cases). This block stands alone and
	sounds like the round's last one, so the round goes on from what it knows."""
	first, n = data[loop // 16 * 9:], 384			# (so many samples of the round are looked at: 12 ms at 32 kHz)
	if not first[0] & 12: return None
	true = heard(data, loop, loop + n)[loop:]
	want = heard(data, loop, len(data) // 9 * 16)[-16:]
	least = next(shift for shift in range(13) if shift == 12 or all(-8 << shift <= 2 * x <= 7 << shift for x in want))
	found = []
	for shift in range(least, min(least + 2, 13)):
		row = [max(-8, min(round(2 * x / (1 << shift)), 7)) for x in want]
		for a in range(max(row[14] - 2, -8), min(row[14] + 2, 7) + 1):
			for b in range(max(row[15] - 2, -8), min(row[15] + 2, 7) + 1):
				mine = [*row[:14], a, b]
				wrong = sum(abs(x - y) for x, y in zip(heard(first, 0, n, ((b << shift) >> 1, (a << shift) >> 1)), true))
				found.append((wrong + sum(abs((x << shift >> 1) - y) for x, y in zip(mine, want)), shift, mine))
	_, shift, row = min(found)
	return bytes([shift << 4 | 3] + [(a & 15) << 4 | b & 15 for a, b in zip(row[::2], row[1::2])])			# (3: over, go on where the list says)


def coded(wave, loop):
	"""Encodes samples (-1 to 1) with the project's own encoder (music/native)."""
	sys.path.insert(0, os.path.join(ROOT, 'music'))
	import native, numpy as np
	return bytes(native.brr_encode(np.array(wave, float), loop)[0])


@functools.lru_cache(None)
def driver_tool():
	"""sound/own/driver/build.py as a module. (By its path: this folder has a build.py of its own.)"""
	path = os.path.join(ROOT, 'sound', 'own', 'driver', 'build.py')
	spec = importlib.util.spec_from_file_location('own_driver_build', path)
	module = importlib.util.module_from_spec(spec)
	spec.loader.exec_module(module)
	return module


@functools.lru_cache(None)
def driver():
	"""The driver as sound/own/driver/build.py makes it: (its bytes, {name: address})."""
	return driver_tool().driver()


def names(): return driver()[1]


def guest():
	"""What puts a song aside for a jingle (../driver/park.asm): (its address, its bytes, the first address behind the place that it needs)."""
	at, data, end = driver_tool().guest()
	assert SONGS <= at and end <= JINGLE
	return at, data, end


# ---- When which sound is read ------------------------------------------------------------------------------------

def uses(made, passes=2):
	"""{number: [[from, to], ...]} in steps from the song's beginning, through the intro and so many rounds: between them a voice reads this sound. Taken from the strokes themselves, so it holds for everything they do."""
	out, number, since, base = {}, [0] * 8, [None] * 8, 0
	def left(v, step):
		if since[v] is not None and step > since[v]: out.setdefault(number[v], []).append([since[v], step])
		since[v] = None
	for part in (made.intro, *[made.round] * passes):
		for at, events in part.groups:
			step = base + at
			keys = next((e[1] for e in events if e[0] == 'on'), 0)
			before = list(number)
			for what, *x in events:
				if what == 'set' and x[0] & 15 <= 4 < (x[0] & 15) + len(x[1]): number[x[0] >> 4] = x[1][4 - (x[0] & 15)]
			for v in range(8):
				new, number[v] = number[v], before[v]
				if keys >> v & 1: left(v, step); since[v] = step
				elif new != before[v] and since[v] is not None: left(v, step + GOES_ON); since[v] = step
				number[v] = new
			for what, *x in events:
				if what == 'off':
					for v in range(8):
						if x[0] >> v & 1 and not keys >> v & 1: left(v, step + RELEASE)
		base += part.length
	for v in range(8): left(v, base)
	return {n: together(spans) for n, spans in out.items()}


def together(spans, gap=0):
	"""Spans in order; those that touch become one."""
	out = []
	for a, b in sorted(spans):
		if out and a <= out[-1][1] + gap: out[-1][1] = max(out[-1][1], b)
		else: out.append([a, b])
	return out


# ---- The sound memory --------------------------------------------------------------------------------------------

class Piece:
	"""Bytes at a place. name: for people; at: address; data; spans: when they are read (steps); must: the step at which they must be there; after: the step from which on they may be written; again: in every round; whole, skip: the recording of which it is a part, so that it stands in the ROM once, and how far in; twice: a load of every round that the first round brings before as well, early."""
	def __init__(self, name, data, spans=(), kind='sample'): self.name, self.data, self.spans, self.kind, self.at, self.must, self.after, self.again, self.whole, self.skip, self.twice = name, data, list(spans), kind, None, 0, 0, False, None, 0, False


class Laid:
	"""pieces [Piece]; loads [Piece] in the order in which they must be there, first those that come once, from `again` on those of every round; before: so many of them before the first note; end: the first free byte;
	page, delay: the echo unit's memory (its page, 2 KB pieces); settings {register: value}; sounds [(name, number, place, place of its loop, blocks)]; used, room: bytes; unused: sounds that no note plays; streams [...] see `long_sounds`"""


def distinct(sounds, played, spots=None):
	"""[(bytes, [(number in `sounds`, where it begins in them), ...]), ...]: each different sound once; one that is only the end of another lies in that one. spots: {number: which of its places} for the sounds that
	have several (seats.py): only those with the same one are the same."""
	spots = spots or {}
	order = sorted(played, key=lambda i: (-len(sounds[i][0]), i))
	out = []
	for i in order:
		data = sounds[i][0]
		for whole, mine in out:
			if whole.endswith(data) and spots.get(i) == spots.get(mine[0][0]): mine.append((i, len(whole) - len(data))); break
		else: out.append((data, [(i, 0)]))
	return out


def bundled(groups, sounds, begins, most):
	"""Short looped sounds that are first needed one after the other become one piece of up to `most` bytes: each piece costs 13 bytes in the song's record, and all records must fit into one area with the tables."""
	small = [g for g in groups if len(g[0]) <= most // 3 and all(sounds[i][1] is not None for i, _ in g[1])]
	out, open_ = [g for g in groups if not any(g is x for x in small)], None
	for data, mine in sorted(small, key=lambda g: min(begins[i] for i, _ in g[1])):
		if open_ and len(open_[0]) + len(data) <= most: open_[1].extend((i, len(open_[0]) + at) for i, at in mine); open_[0] += data
		else: open_ = [data, list(mine)]; out.append(open_)
	return [tuple(g) for g in out]


SHARED = 6						# blocks that two endings must have in common


def endings(datas, loops):
	"""Drums recorded together with another one end like the plain drum. {number: (number of the other, blocks of its own)}: such a sound keeps only its beginning, whose last block says "go round", and its loop lies
	in the other sound, right where that one is as far: the chip goes on there. datas: the different sounds; loops: whether each goes round."""
	def common(a, b):
		n = 0
		while n < min(len(a), len(b)) and a[len(a) - n - 9:len(a) - n] == b[len(b) - n - 9:len(b) - n]: n += 9
		return n
	out, rest = {}, [i for i, l in enumerate(loops) if not l]
	alike = {}
	for i in rest: alike.setdefault(datas[i][-9 * SHARED:], []).append(i)
	for mine in alike.values():
		if len(mine) < 2: continue
		def left(whole): return sum(max(9, len(datas[i]) - common(datas[i], datas[whole])) for i in mine if i != whole) + len(datas[whole])
		whole = min(mine, key=lambda i: (left(i), i))
		for i in mine:
			own = max(9, len(datas[i]) - common(datas[i], datas[whole])) if i != whole else 0
			if own and len(datas[i]) - own >= 9 * SHARED: out[i] = whole, own // 9
	return out


def beginnings(song, sounds, played):
	"""A sound may say that from some block on it is the end of another one ("into": [number of the other, its block]; a head that a song's maker has joined to a tone that goes round, or to a drum). Then only its
	beginning is kept, its last block says "go on where the list says", and the list names that block of the other sound: the chip plays the other one to its end from there, and round from that same block if it
	goes round. {number of the sound: (number of the other, blocks of its own, the block of the other)}. What the sound says is held against the bytes. It is left whole if the other one is not played or is itself
	only a beginning."""
	said = {i: s['into'] for i, s in enumerate(song['sounds']) if s.get('into') and not s.get('stream')}
	out = {}
	for i, (other, block) in said.items():
		if i not in played or other not in played or other in said: continue
		(data, loop), rest = sounds[i], sounds[other][0][9 * block:]
		own = len(data) - len(rest)
		if not rest or own < 9 or data[own:] != rest: raise Refused(f"{song['name']}: the sound \"{song['sounds'][i]['name']}\" says that it goes on in block {block} of \"{song['sounds'][other]['name']}\", but its last {len(rest) // 9} blocks are not that one's")
		if (loop is None) != (sounds[other][1] is None) or loop not in (None, own // 9 * 16): raise Refused(f"{song['name']}: the sound \"{song['sounds'][i]['name']}\" goes on in \"{song['sounds'][other]['name']}\": then it goes round from there on (sample {own // 9 * 16}) if that one goes round, and ends if that one ends")
		out[i] = other, own // 9, block
	return out


def place(song, made, mark, folder='', least=False, jingle=False):
	"""Lays a song down below `mark`. If it is too big, sounds that are never needed together take turns in one place (turns.py); least: they do so in any case, for as few bytes as possible. jingle: it is played while another song stands. Stops with a Refused that says how much is too much."""
	name, sounds = song['name'], [encode(s, folder) for s in song['sounds']]
	when, silence = uses(made), names()['silence']
	short = [i for i, s in enumerate(song['sounds']) if not s.get('stream')]
	of = {made.numbers[i]: i for i in short}
	strange = [n for n in when if n not in of and n not in (2, 4)]
	if strange: raise Refused(f'{name}: notes play the sounds number {strange}, which the song does not have')
	laid = Laid()
	laid.unused = [song['sounds'][i]['name'] for i in short if made.numbers[i] not in when]
	long = long_sounds(song, made, sounds)
	length = 4 * max((made.numbers[i] + 2 for i in short), default=strokes.FIRST) - 4 * strokes.FIRST
	spots = {i: song['sounds'][i]['place'] for i in short if 'place' in song['sounds'][i]}
	for i in spots: when.setdefault(made.numbers[i], [])		# (one that only goes on what others have begun)
	played = [i for i in short if made.numbers[i] in when]
	ways = {i: bridge(*sounds[i]) for i in played if sounds[i][1] is not None and song['sounds'][i].get('back') is None}
	bridges = list(dict.fromkeys(x for x in ways.values() if x))
	entries, length = length, length + 9 * len(bridges)
	keeps, stored = beginnings(song, sounds, set(played)), list(sounds)
	for i, (_, blocks, _) in keeps.items():			# (of a beginning that goes on in another sound, only its own blocks lie in the memory; its last block: over, go on where the list says)
		data = bytearray(sounds[i][0][:9 * blocks])
		data[-9] |= 3
		stored[i] = bytes(data), sounds[i][1]
	groups = distinct(stored, played, spots)
	if song.get('bundle'): groups = bundled(groups, stored, {i: when[made.numbers[i]][0][0] for i in played}, song['bundle'])
	pieces = [Piece(' = '.join(dict.fromkeys(song['sounds'][i]['name'] for i, _ in mine)), data, together([list(x) for i, _ in mine for x in when[made.numbers[i]]])) for data, mine in groups]
	group = {i: k for k, (_, mine) in enumerate(groups) for i, _ in mine}
	joined = {group[i] for i in keeps} | {group[other] for other, *_ in keeps.values()}			# (these stay as they are: a sound in which another one goes on is whole)
	ends = endings([data for data, _ in groups], [k in joined or any(sounds[i][1] is not None or spots.get(i) for i, _ in mine) for k, (_, mine) in enumerate(groups)])
	ends = {i: (whole, blocks) for i, (whole, blocks) in ends.items() if all(at < 9 * blocks for _, at in groups[i][1])}
	for i, (whole, blocks) in ends.items():
		data = bytearray(pieces[i].data[:9 * blocks])
		data[-9] |= 3						# (its last block: over, go on where the list says)
		pieces[i].data, pieces[whole].spans = bytes(data), together([list(x) for x in pieces[whole].spans + pieces[i].spans])
	for i, (other, *_) in keeps.items(): pieces[group[other]].spans = together([list(x) for x in pieces[group[other]].spans + when[made.numbers[i]]])		# (while a beginning sounds, the sound in which it goes on must be there)
	rings = [Piece(f'ring {k + 1}', bytes(9 * r['blocks']), kind='ring') for k, r in enumerate(long['rings'])]
	echo = song['echo']
	delay = echo['ms'] // 16 if echo else 0
	if delay > 15: raise Refused(f'{name}: an echo of {echo["ms"]} ms; the chip has 240 at most')
	size = max(2048 * delay, 4)
	if jingle and SONGS + length > guest()[0]: raise Refused(f'{name}: a jingle has {(guest()[0] - SONGS) // 8} sounds at most, this one {entries // 8}')
	begin, top = JINGLE if jingle else SONGS + length, (mark - size) // 256 * 256		# the echo's memory begins at a multiple of 256, as high as it goes; the sounds lie below it
	all_ = sum(len(p.data) for p in pieces + rings)
	fits = begin + all_ <= top
	laid.room, laid.turns, first_, wide = top - begin + length, False, made.intro.length, made.round.length
	at, found = begin, None
	for p in rings: p.at = at; at += len(p.data)
	if pieces and (least or not fits):
		longer = uses(made, turns.PASSES)
		for p, (_, mine) in zip(pieces, groups): p.spans = together([list(x) for i, _ in mine for x in longer.get(made.numbers[i], ())])
		for i, (whole, _) in ends.items(): pieces[whole].spans = together([list(x) for x in pieces[whole].spans + pieces[i].spans])
		for i, (other, *_) in keeps.items(): pieces[group[other]].spans = together([list(x) for x in pieces[group[other]].spans + longer[made.numbers[i]]])
		found = turns.share(pieces, first_, wide, at, top, least) if not spots else None
		seats = {p: song['seats'].get(song['sounds'][next(i for i, inside in mine if not inside)]['name']) for p, (_, mine) in zip(pieces, groups)} if song.get('seats') else {}
		if not found and seats and None not in seats.values(): found = turns.seated(pieces, first_, wide, {p: at + x for p, x in seats.items()}, top)		# (the plan of the song's maker, if it holds here too)
	if found:
		for p in pieces: p.at = found.at[p]
		at, laid.turns = found.end, True
	elif fits:
		for p in sorted(pieces, key=lambda p: p.spans[0][0]): p.at = at; at += len(p.data)
	else:
		small = turns.share(pieces, first_, wide, at, begin + all_, True) if pieces else None
		over, big = (small.end if small else begin + all_) - top, sorted(pieces, key=lambda p: -len(p.data))[:3]
		no = Refused(f"{name}: {over:,} bytes too much: its sounds have {all_:,} bytes" + (f' ({small.end - begin:,} if those that are never needed together take turns in one place)' if small and small.end < begin + all_ else '') +
			f", its list {length:,}, the echo {size:,}, and there is room for {mark - SONGS:,} in all. The biggest sounds: " + ', '.join(f'"{p.name}" {len(p.data):,}' for p in big))
		no.big = {'pieces': pieces, 'members': [[i for i, _ in mine] for _, mine in groups], 'group': group, 'keeps': keeps, 'fixed': {*ends, *(whole for whole, _ in ends.values())}, 'begin': at, 'top': top, 'first': first_, 'wide': wide}		# (for seats.py)
		raise no
	page, laid.sounds_end = (at + 255) // 256, at
	if jingle and (rings or laid.turns or at > JINGLE + JINGLE_MOST): raise Refused(f'{name}: a jingle has no long sounds, and {JINGLE_MOST:,} bytes of samples at most; this one has {all_:,}')
	for p in pieces: p.must = p.spans[0][0]
	table = bytearray(entries) + b''.join(bridges)
	where, goes_on = {}, {}
	for k, (p, (whole, mine)) in enumerate(zip(pieces, groups)):
		for i, offset in mine:
			where[i] = p.at + offset
			if k in ends: goes_on[i] = pieces[ends[k][0]].at + len(groups[ends[k][0]][0]) - (len(whole) - 9 * ends[k][1])
	for i, (other, _, block) in keeps.items(): goes_on[i] = where[other] + 9 * block
	laid.sounds = []
	for i in short:
		n, (data, loop) = made.numbers[i], sounds[i]
		start = where.get(i, silence)
		round_ = goes_on[i] if i in goes_on else silence if loop is None or i not in where else start + loop // 16 * 9
		back = round_ if song['sounds'][i].get('back') is None or i not in where or i in goes_on else start + song['sounds'][i]['back'] // 16 * 9		# (number + 1: where a held note begins again)
		if ways.get(i): back = SONGS + entries + 9 * bridges.index(ways[i])
		struct.pack_into('<4H', table, 4 * (n - strokes.FIRST), start, round_, back, round_)
		laid.sounds.append((song['sounds'][i]['name'], n, start, round_, len(data) // 9))
	list_ = Piece('list of samples', bytes(table), [[0, made.intro.length + 2 * made.round.length]], 'list')
	list_.at = SONGS
	once = [list_] if table else []
	for r, facts in zip(rings, long['rings']): facts['at'] = r.at		# (entries 2 to 5 of the list say where the next long sound lies: the main processor writes them before each one)
	sent = max(SENT - sum(9 * max(x['pitch'] for x in long['sounds'] if x['ring'] == k + 1) / 1024 for k in range(len(rings))), 8)		# (long sounds take their part)
	if laid.turns:
		def load(event, again, twice=()):
			must, after, p, span = event
			q = Piece(p.name, p.data, [list(span)])
			q.at, q.must, q.after, q.again, q.twice = p.at, max(must + turns.EARLY, 0), after, again, p in twice
			return q
		ways = []
		for events, twice in (found.once, ()), turns.sooner(found, pieces, first_, wide) or (None, ()):
			if events is None: continue
			again = [load(e, True, twice) for e in found.again]
			line = in_parts([*once, *[load(e, False) for e in events]], made, table, sent, again)
			try: n = first(line, sent, again)
			except Refused:
				if events is not found.once: continue
				raise
			ways.append((sum(len(p.data) for p in line[:n]), len(ways), line, n, again))
		_, _, once, laid.before, again = min(ways)
	else:
		once, again = in_parts([*once, *sorted(pieces, key=lambda p: (p.must, p.at))], made, table, sent), []
		laid.before = first(once, sent)
	laid.pieces, laid.loads, laid.again = [*once, *rings, *again], [*once, *again], len(once)
	laid.page, laid.delay, laid.end = page, delay, page * 256 + size
	laid.settings = {strokes.EFB: 0, strokes.EVOL[0]: 0, strokes.EVOL[1]: 0, **{r: 0 for r in strokes.FIR}, **made.room}
	laid.streams, laid.rings = long['sounds'], long['rings']
	laid.used, laid.whole = length + (found.end - begin if laid.turns else all_), length + all_		# (like `room` with the list of samples; whole: if every sound had a place of its own)
	return laid


def first(once, sent=SENT, then=()):
	"""How many of the loads must be there before the first note, if the others follow one behind the other while the song plays. then: the loads of every round: in the first round they stand in the same line,
	behind those that come once."""
	lists = sum(p.kind == 'list' for p in once)
	def enough(n):
		"""Whether the song can begin when the first n loads are there: every later one, sent behind those before it, is through EARLY steps
		before it is wanted."""
		now = 0.0
		for p in [*once[n:], *then]:
			now = max(now, p.after) + len(p.data) / sent
			if now > p.must - EARLY and not p.twice: return False			# (twice: in the first round its bytes lie there already)
		return True
	n = next_(lists, len(once), enough)
	if any(p.after for p in once[:n]): raise Refused('a sound that waits for the place of another one would have to be there before the first note')
	return n


def next_(low, high, enough):
	"""The lowest number from `low` on that is enough, if every higher one is, too, and `high` certainly."""
	while low < high:
		middle = (low + high) // 2
		if enough(middle): high = middle
		else: low = middle + 1
	return low


FINE = 21						# blocks of the smallest part that is worth a load: one message to the sound chip
BACK = 125						# steps from a song's beginning in which what only a held note reads that comes back may still be on its way
LITTLE = 3000						# bytes that may lie there before the first note without anybody asking for fewer: they take four pictures


def first_reads(once, made, table, until):
	"""{(load, block in it): the first step in which a voice comes to it}, from the strokes themselves: every key, every pitch on the way, every loop. table: the list of samples.
	A held note may come back behind an effect, a pause or a fanfare as soon as its key is down: then the voice begins at the sample's next number, in its loop (driver/lend.asm). So beside each voice goes a second
	one that begins there with every key. In the first BACK steps nobody waits for that one: only an effect that sounds on from before the song can do it there, and then the driver takes more before the first note
	(songs.s, song_beside)."""
	covers = {}
	for k, p in enumerate(once):
		if p.kind == 'sample':
			for i in range(0, len(p.data), 9): covers.setdefault(p.at + i, []).append((p.must, k, i // 9))
	where = lambda n: struct.unpack_from('<2H', table, 4 * (n - strokes.FIRST)) if 0 <= 4 * (n - strokes.FIRST) < len(table) else (0, 0)
	registers, at, lies, part, out, step = {}, [0] * 16, [None] * 16, [0.0] * 16, {}, 0
	events = {}
	for base, stretch in (0, made.intro), (made.intro.length, made.round):
		for x, mine in stretch.groups: events.setdefault(base + x, []).extend(mine)
	def comes(v, address):
		mine = covers.get(address)
		at[v] = address if mine else 0				# (what is no sample of the song is not on its way either)
		if mine: lies[v] = ([x for x in mine if x[0] <= step][-1:] or mine[:1])[0][1:]; out[lies[v]] = min(out.get(lies[v], 1 << 30), step if v < 8 else max(step, BACK))		# (of the loads that take turns in this place, the one that lies there now)
	def back(v):
		"""The second one of voice v, if the sound has a loop."""
		number = registers.get(16 * v + 4, 0)
		if number >= getattr(made, 'drums', 255): at[v + 8] = 0; return
		begin, loop = where(number + 1)
		part[v + 8] = 0.0
		comes(v + 8, begin if begin in covers else loop)		# (or it begins with a block of its own, which lies in the list)
	for step in range(min(until, made.intro.length + made.round.length)):
		for v in range(16):
			if not at[v]: continue
			part[v] += 4 * (registers.get(16 * (v & 7) + 2, 0) + 256 * (registers.get(16 * (v & 7) + 3, 0) & 63)) / 4096		# blocks in a step
			while part[v] >= 1 and at[v]:
				part[v] -= 1
				k, i = lies[v]
				head = once[k].data[9 * i]
				comes(v, at[v] + 9 if not head & 1 else where(registers.get(16 * (v & 7) + 4, 0))[1] if head & 2 else 0)
		for what, x, *more in events.get(step, ()):
			if what == 'set':
				registers.update({x + i: value for i, value in enumerate(more[0])})
				if x < 128 and x & 15 <= 4 < (x & 15) + len(more[0]) and at[x >> 4]: back(x >> 4)		# (a held note that goes on in another sample)
			elif what == 'on':
				for v in range(8):
					if x >> v & 1: part[v] = 0.0; comes(v, where(registers.get(16 * v + 4, 0))[0]); back(v)
	return out


def in_parts(once, made, table, sent, again=()):
	"""The loads in the order in which their bytes are wanted: the chip reads the end of a sound long after its beginning, so only what the first moments play has to be there before the first note. As few parts as that
	takes, for each one costs 13 bytes in the song's record: they are joined again as long as the song does not begin later for it, or begins early enough anyway (LITTLE)."""
	until = int(sum(len(p.data) for p in once) / sent + max(p.after for p in once)) + 2 * EARLY if once else 0
	reads = first_reads(once, made, table, until)
	fixed, whole = [], []				# whole: [[load, [the step in which each part is wanted]]]
	for k, p in enumerate(once):
		if p.kind != 'sample' or p.after or len(p.data) <= 9 * FINE: fixed.append(p); continue
		others = [q.after for q in once if q is not p and q.after and q.at < p.at + len(p.data) and p.at < q.at + len(q.data)]
		last = min([until, *others])		# (what nobody plays so soon comes at the end; but before another sound takes the place)
		steps = [min(reads.get((k, i), last), last) for i in range(len(p.data) // 9)]
		whole.append([p, [(a, min(steps[a:a + FINE])) for a in range(0, len(steps), FINE)]])
	def loads():
		"""All loads in the order of the line, the samples cut where their parts stand now: the lists first, then by the step in which each
		is wanted."""
		out = list(fixed)
		for p, parts in whole:
			for (a, must), (b, _) in zip(parts, parts[1:] + [(len(p.data) // 9, 0)]):
				if len(parts) == 1: out.append(p); break
				q = Piece(p.name, p.data[9 * a:9 * b], p.spans)
				q.at, q.whole, q.skip, q.must = p.at + 9 * a, bytes(p.data), 9 * a, must
				out.append(q)
		return sorted(out, key=lambda p: (p.kind != 'list', p.must, p.at))
	def before():
		line = loads()
		return sum(len(p.data) for p in line[:first(line, sent, again)])
	most = max(before(), LITTLE)
	joints = sorted(((min(parts[i][1], parts[i + 1][1]), parts[i + 1][0], j) for j, (_, parts) in enumerate(whole) for i in range(len(parts) - 1)), reverse=True)		# those of late parts first
	for _, a, j in joints:
		parts = whole[j][1]
		i = next(i for i, x in enumerate(parts) if x[0] == a)
		was = parts[i - 1:i + 1]
		parts[i - 1:i + 1] = [(was[0][0], min(was[0][1], was[1][1]))]
		if before() > most: parts[i - 1:i] = was
	return loads()


# ---- Long sounds, block by block from the ROM ----------------------------------------------------------------------

RING_STEPS = 45						# steps that a ring holds, at the highest pitch that its sounds have
APART = 12						# steps between two keys on one ring, at least: once in a picture (8.3 steps) the entry for the next one can be written


def long_sounds(song, made, sounds):
	"""{'rings': [{'blocks', 'voice'}], 'sounds': [{'step', 'ring', 'voice', 'data', 'blocks', 'on' (block where it goes on, None = it ends), 'pitch', 'steps' (until its key goes up, 0 = never)}]}: every time that the key of a
	long sound goes down, in the order of the steps, up to the end of the round. Its blocks have no marks: where they lie in the ring is only known when they are sent."""
	long = {i for i, s in enumerate(song['sounds']) if s.get('stream')}
	voices = sorted({v for v, notes in enumerate(song['tracks']) for n in notes if n['sound'] in long})
	loop, end, whole, rings, out = song['loop'], song['end'], made.intro.length + made.round.length, [], []
	at = strokes.clock(song, 3 * end - 2 * loop + 1)[0]
	for k, v in enumerate(voices):
		where, notes, keys = f"{song['name']}, channel {'ABCDEFGH'[v]}", song['tracks'][v], []
		for n, later in [(n, 0) for n in notes] + [(n, r * (end - loop)) for r in (1, 2) for n in notes if n['at'] >= loop]:
			if n['at'] + later >= len(at): break
			begin, up, mine = at[n['at'] + later], None if n['end'] is None or n['end'] + later >= len(at) else at[n['end'] + later], n['sound'] in long
			last = keys[-1] if keys else None
			if mine and n.get('vibrato'): raise Refused(f"{where}, {strokes.moment(song, n['at'])}: a long sound cannot change its pitch while it sounds")
			if last and (last['up'] is None or last['up'] >= begin):
				if n.get('tied') and last['note']['sound'] in long:
					if (n['sound'], n['pitch']) != (last['note']['sound'], last['note']['pitch']): raise Refused(f"{where}, {strokes.moment(song, n['at'])}: a long sound cannot change its pitch or its sound while it sounds")
					last['up'] = up
					continue
				last['up'] = begin
			if mine and last and last['note']['sound'] in long and begin - last['on'] < APART: raise Refused(f"{where}, {strokes.moment(song, n['at'])}: two long sounds {2 * (begin - last['on'])} ms apart on one voice; {2 * APART} ms at least")
			keys.append({'on': begin, 'up': up, 'note': n})
		keys = [x for x in keys if x['note']['sound'] in long]
		blocks = -(-RING_STEPS * max(x['note']['pitch'] for x in keys) // 1024)
		if blocks > 255: raise Refused(f'{where}: a long sound above 40 kHz')
		rings.append({'blocks': blocks, 'voice': v})
		for x in keys:
			if x['on'] >= whole: continue
			name, pitch, (data, on) = song['sounds'][x['note']['sound']]['name'], x['note']['pitch'], sounds[x['note']['sound']]
			if len(data) > 32768: raise Refused(f'{where}: the long sound "{name}" has {len(data):,} bytes; a bank holds 32,768. Cut it at a note')
			plain = bytearray(data)
			plain[::9] = bytes(b & 0xfc for b in plain[::9])
			out.append({'step': x['on'], 'ring': k + 1, 'voice': v, 'data': bytes(plain), 'blocks': len(data) // 9, 'on': None if on is None else on // 16, 'pitch': pitch, 'steps': 0 if x['up'] is None else x['up'] - x['on'], 'name': name})
	return {'rings': rings, 'sounds': sorted(out, key=lambda x: x['step'])}
