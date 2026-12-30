# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Where the sound effects lie: which pieces are always in the sound memory, which come with a weapon or a room, at which fixed addresses, and how much that leaves for each song.

	r = layout(effects)		effects: build/own/effects/effects.json (sound/own/effects)
	r.pieces			[Block]: number in this list = number of the piece; at, data, parts [(what, name, address, bytes)], who ('always', weapons, rooms)
	r.always, r.guns, r.rooms, r.effects	lists of piece numbers: always, the list of samples first; {weapon: ...} beside always; {room: ...} beside always, what the entry's script asks for first; {effect number: ...} beside always
	r.rivals			{weapon: those that he had to give for it}
	r.numbers			{sample: its number 6 to 69}; r.list: the 280 bytes of the list of samples
	r.scores			{effect number: [address, ...]}
	r.marks				{song number: first address that is not the song's}; r.lowest: that of a song that may meet any room
	python3 sound/own/convert/rooms.py [--rooms]		prints the plan

Pieces that are always wanted together are one block. A block has one address for ever. Two blocks may share bytes only if they are never wanted at the same time: no trade of the scripts gives both weapons,
no room has both. Any room can be entered with any weapons, so the weapons' blocks lie above those of the rooms. The places are searched so that the songs together get the most bytes; the search is
kept in build/own/rom/places.json and only done again when a piece changes."""
import collections, hashlib, itertools, json, math, os, random, struct, sys
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.realpath(os.path.join(HERE, '..', '..', '..'))
if HERE not in sys.path: sys.path.insert(0, HERE)
import samples
WISHES = os.path.join(ROOT, 'build', 'own', 'effects', 'rooms.json')		# which sounds the objects and scripts of a room ask for, which songs play there; which sounds each weapon has (wishes.py)
EFFECTS = os.path.join(ROOT, 'build', 'own', 'effects', 'effects.json')
KEPT = os.path.join(ROOT, 'build', 'own', 'rom', 'places.json')
RING = 0xfc34						# ring E; everything of the effects lies below it
FIRST, NUMBERS = 6, 64					# numbers of the effects' samples
ENGINE = {1, 2, 3, 4, 5, 12, 14, 15, 16, 17, 18, 20, 23, 24, 27, 28, 31, 38, 42, 45, 56, 113}		# what is asked for outside of objects, bosses and weapons, so in any room
GUNS, BLADES = (2, 4, 1, 13), (9, 12)			# the scripts' trades: one of these guns; the Blade or the Nemesis; the Snake takes the Fireball
TRIES = 30000
PIECES = 128						# so many marks "it is there" has the game (main.s, have)


class Block:
	def __init__(self, number, parts, who): self.number, self.parts, self.who, self.at, self.data, self.size = number, parts, who, None, b'', sum(p[2] for p in parts)


class Layout: pass


def inventories(weapons):
	"""Every set of weapons that he can have at the same time."""
	for gun, fire, missile, bubbler, blade in itertools.product((0, *GUNS), (0, 3), (0, 5, 10), (0, 7), (0, *BLADES)):
		if gun == 1 and fire: continue
		yield {str(w) for w in (gun, fire, missile, bubbler, blade) if str(w) in weapons}


def needed(effects, numbers):
	"""The parts that these effects need: ('sample', name) and ('score', number, voice). Those from the ROM need none."""
	out = set()
	for n in numbers:
		e = effects['effects'].get(str(n))
		if e is None: raise samples.Refused(f'the game asks for the sound effect {n}, which does not exist')
		if e['rom']: continue
		for s in e['samples']: out |= {('sample', s)} | ({('sample', effects['samples'][s]['round'])} if effects['samples'][s].get('round') else set())
		out.add(('score', int(n)))
	return out


def layout(effects):
	"""The plan of the sound memory for the effects: a Layout with the fields that the head of this file lists. effects: effects.json.
	Parts that the same rooms and weapons want become one block.
	From the top down: what is always there, the weapons' blocks, the rooms' blocks; the songs have what is left below. Then the parts get
	their addresses, the samples their numbers and the scores the numbers of their samples. Stops with Refused if a sound is asked for that
	does not exist, or the other way round, or if no song would fit any more."""
	wishes = json.load(open(WISHES))
	r = Layout()
	bytes_of = lambda part: effects['samples'][part[1]]['bytes'] if part[0] == 'sample' else sum(len(x) // 2 for x in effects['effects'][str(part[1])]['scores'])
	rooms = {int(k): x for k, x in wishes['rooms'].items()}
	always = needed(effects, ENGINE)
	guns = {w: needed(effects, sounds) - always for w, sounds in wishes['weapons'].items()}
	wanted = {k: needed(effects, map(int, x['sounds'])) - always for k, x in rooms.items()}
	who = collections.defaultdict(set)
	for w, parts in guns.items():
		for p in parts: who[p].add(('weapon', w))
	for k, parts in wanted.items():
		for p in parts: who[p].add(('room', k))
	missing = {('score', int(n)) for n, e in effects['effects'].items() if not e['rom']} - always - set(who)
	if missing: raise samples.Refused(f'nobody asks for the sound effects {sorted(m[1] for m in missing)}, but they are to stay in the sound memory')
	groups = collections.defaultdict(list)
	for p, x in who.items(): groups[frozenset(x)].append(p)
	order = lambda p: (p[0] != 'sample', str(p[1]))
	r.pieces = [Block(0, sorted(((*p, bytes_of(p)) for p in always), key=order), 'always')]
	for x, parts in sorted(groups.items(), key=lambda g: sorted(map(str, g[1]))): r.pieces.append(Block(len(r.pieces), sorted(((*p, bytes_of(p)) for p in parts), key=order), x))
	r.pieces[0].at = RING - r.pieces[0].size
	armed = [b for b in r.pieces[1:] if any(k == 'weapon' for k, _ in b.who)]
	others = [b for b in r.pieces[1:] if b not in armed]
	sets = [{b.number for b in armed if any(('weapon', w) in b.who for w in i)} for i in inventories(guns)]
	at_home = {b.number for b in armed if any(k == 'room' for k, _ in b.who)}		# (a room's enemy may use a weapon's sound, whatever weapons he has)
	meet = lambda a, b: a.number in at_home or b.number in at_home or any(a.number in s and b.number in s for s in sets)
	top = r.pieces[0].at
	places(armed, meet, [[None]], lambda b, k: True, top, TRIES // 6)
	floor = min((b.at for b in armed), default=top)
	songs = collections.defaultdict(list)
	for k, x in rooms.items():
		for s in x['songs']:
			if s: songs[s].append(k)
	places(others, lambda a, b: any(x in b.who for x in a.who), sorted(songs.values()), lambda b, k: ('room', k) in b.who, floor, TRIES)
	r.floor = floor
	low = {k: min([b.at for b in others if ('room', k) in b.who], default=floor) for k in rooms}
	r.low = low
	r.lowest = min([floor, *low.values()])
	if r.lowest <= samples.SONGS: raise samples.Refused(f"the sound effects have {samples.SONGS - r.lowest:,} bytes too much: with those of {wishes['rooms'][str(min(low, key=low.get))]['name'] if low else 'the weapons'} there is nothing left for a song")
	r.marks = {s: min(low[k] for k in ks) for s, ks in sorted(songs.items())}
	# Numbers, addresses, bytes
	where = {}
	for b in r.pieces:
		at = b.at
		for i, (what, name, size) in enumerate(b.parts): b.parts[i] = (what, name, at, size); where[what, name] = at; at += size
	used = sorted({s for e in effects['effects'].values() if not e['rom'] for s in e['samples']})
	if len(used) > NUMBERS: raise samples.Refused(f'{len(used)} samples of effects; there is room for {NUMBERS} in the list')
	r.numbers = {s: FIRST + i for i, s in enumerate(used)}
	r.pieces.insert(0, Block(0, [('list', 'numbers 0 to 69', samples.LIST, 280)], 'always'))		# (the game relies on it: first the list of samples and what is always there)
	r.pieces[0].at, r.pieces[0].size = samples.LIST, 280
	for i, b in enumerate(r.pieces): b.number = i
	if len(r.pieces) > PIECES: raise samples.Refused(f'{len(r.pieces)} pieces of effects; the game keeps marks for {PIECES}')
	silence = samples.names()['silence']
	table = [(silence, silence), (RING, RING), *[(silence, silence)] * 4]
	for s in used:
		facts, at = effects['samples'][s], where['sample', s]
		table.append((at, where['sample', facts['round']] + facts['round_at'] if facts.get('round') else silence))
	table += [(silence, silence)] * (70 - len(table))
	r.list = b''.join(struct.pack('<2H', *x) for x in table)
	r.scores = {}
	for b in r.pieces[1:]:
		data = bytearray()
		for what, name, at, size in b.parts:
			if what == 'sample': piece = bytes.fromhex(effects['samples'][name]['brr'])
			else:
				e = effects['effects'][str(name)]
				own = [renumbered(bytes.fromhex(x), [r.numbers[s] for s in e['samples']]) for x in e['scores']]
				r.scores[name] = [at + sum(map(len, own[:i])) for i in range(len(own))]
				piece = b''.join(own)
			if len(piece) != size: raise samples.Refused(f'{what} {name}: {len(piece)} bytes, not {size}')
			data += piece
		b.data = bytes(data)
	r.pieces[0].data = r.list
	number = {part[:2]: b.number for b in r.pieces for part in b.parts}
	r.always = [0, 1]
	list_of = lambda parts: sorted({number[p] for p in parts} - {0, 1})
	r.guns = {int(w): list_of(parts) for w, parts in guns.items()}
	r.effects = {int(n): list_of(needed(effects, [n])) for n in effects['effects']}
	r.rooms = {}
	for k, x in rooms.items():				# what the script asks for comes first, then what the player needs most
		sounds = sorted(map(int, x['sounds']), key=lambda n: ('script' not in x['sounds'][str(n)], effects['effects'][str(n)]['rank'], n))
		r.rooms[k] = list(dict.fromkeys(i for n in sounds for i in r.effects[n]))
	r.names = {k: x['name'] for k, x in rooms.items()}
	r.rivals = rivals(r)
	return r


def rivals(r):
	"""{weapon: those that he had to give for it}: the ones whose pieces lie where its own go. (Pieces that he can want together never share bytes.) The game forgets them."""
	meet = lambda a, b: a.at < b.at + b.size and b.at < a.at + a.size
	return {w: {v for v in r.guns if v != w and any(meet(r.pieces[i], r.pieces[j]) for i in mine for j in r.guns[v] if i != j)} for w, mine in r.guns.items()}


def renumbered(score, numbers):
	"""A score whose samples have their numbers in the chip's list. A level of $BF is refused: to the driver it means that the effect has not begun (score.asm, FRESH), and it would wait there until its voice is silent."""
	out, at, sizes = bytearray(score), 0, (0, 1, 2, 2, 2, 1, 0, 3)
	while at < len(out) and out[at] not in (0, 0x1f):
		what = out[at] >> 5
		if what in (1, 7) and out[at + 1] == 0xbf: raise samples.Refused(f'the score of an effect says level $BF at its byte {at}: the driver keeps that number for itself, say $BE or $C0')
		if what == 5 and out[at + 1] < 0xe0: out[at + 1] = numbers[out[at + 1]]
		at += 1 + sizes[what]
	return bytes(out)


# ---- The search for the places --------------------------------------------------------------------------------------

def places(blocks, meet, groups, inside, top, tries):
	"""Gives each block an address below `top`. groups: lists of rooms, one list for each song; inside(block, room). The sum over the groups of the depth of their deepest room becomes small."""
	n = len(blocks)
	if not n: return
	size = [b.size for b in blocks]
	rooms = sorted({k for g in groups for k in g}, key=str)
	in_ = [[i for i, b in enumerate(blocks) if inside(b, k)] for k in rooms]
	index = {k: i for i, k in enumerate(rooms)}
	songs = [[index[k] for k in g] for g in groups]
	near = [[j for j in range(n) if j != i and meet(blocks[i], blocks[j])] for i in range(n)]
	key = hashlib.sha1(repr((size, near, in_, songs, tries)).encode()).hexdigest()
	kept = json.load(open(KEPT)) if os.path.exists(KEPT) else {}
	if key not in kept:
		def lay(order):
			"""Lays the blocks one after the other, each into the first gap that is free of its neighbours. Returns (cost, places): a
			place counts downwards from `top`; the cost is how deep the deepest room of each song goes, added over the songs."""
			at = [None] * n
			for i in order:
				a = 0
				for p, q in sorted((at[j], at[j] + size[j]) for j in near[i] if at[j] is not None):
					if p - a >= size[i]: break
					a = max(a, q)
				at[i] = a
			deep = [max((at[i] + size[i] for i in x), default=0) for x in in_]
			return sum(max(deep[k] for k in s) for s in songs) + sum(deep) * 1e-3, at
		rng = random.Random(1)
		order = sorted(range(n), key=lambda i: -size[i] * (1 + len(near[i])))
		cost, at = lay(order)
		best, heat = (cost, at), cost * .01
		for k in range(tries):
			new = list(order)
			i, j = rng.randrange(n), rng.randrange(n)
			if rng.random() < .5: new[i], new[j] = new[j], new[i]
			else: new.insert(j, new.pop(i))
			c, a = lay(new)
			if c <= cost or rng.random() < math.exp((cost - c) / (heat * .0005 ** (k / tries))): order, cost = new, c
			if c < best[0]: best = c, a
		kept = json.load(open(KEPT)) if os.path.exists(KEPT) else {}
		kept[key] = best[1]
		os.makedirs(os.path.dirname(KEPT), exist_ok=True)
		temporary = f'{KEPT}.{os.getpid()}'
		json.dump(kept, open(temporary, 'w'))
		os.replace(temporary, KEPT)
	for b, a in zip(blocks, kept[key]): b.at = top - a - b.size
	for i in range(n):
		for j in near[i]:
			if blocks[i].at < blocks[j].at + size[j] and blocks[j].at < blocks[i].at + size[i]: raise samples.Refused('rooms.py: two pieces that are needed together lie at the same place')


def main():
	r = layout(json.load(open(EFFECTS)))
	print(f'{len(r.pieces)} pieces, {sum(len(b.data) for b in r.pieces):,} bytes; always {r.pieces[1].size:,} from {r.pieces[1].at:04x}, weapons down to {r.floor:04x}, rooms down to {r.lowest:04x}; {len(r.numbers)} samples')
	room = sorted(m - samples.SONGS for m in r.marks.values())
	print(f'a song has {room[0]:,} to {room[-1]:,} bytes, middle {room[len(room) // 2]:,}, together {sum(room):,}; one that may meet any room {r.lowest - samples.SONGS:,}')
	print(' '.join(f'{s}:{m - samples.SONGS:,}' for s, m in r.marks.items()))
	if '--rooms' in sys.argv:
		for k, x in sorted(r.rooms.items(), key=lambda x: r.low[x[0]]): print(f'{k:3} {r.names[k]:8} down to {r.low[k]:04x}, {sum(r.pieces[i].size for i in x):5} bytes in {len(x)} pieces')


if __name__ == '__main__': main()
