# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""A song that is too big for its place even if its sounds take turns (turns.py): here a sound may have more than one place, each for a part of the song.

	song = seats.better(song, made, no)	no: the Refused with which samples.place has said no to it. The same song, note for note; a sound that lies in two places stands in it twice, with `place` = which one and `was` = its number in the song as it came, and `seats` says where
						every sound lies. Then strokes.of and samples.place as with any song: that one counts all loads again and proves them. None = nothing found

WHY. With one place for the whole song a sound keeps its bytes free from everybody whom it ever meets. Bushlands of Modern never needs more than 37 KB at one time and could still not do with less than 45: two sounds that
meet nowhere both meet a third one, each somewhere else. Nothing that is heard changes: the same bytes, at another address. It costs 8 bytes of the list of samples and a number for each place more, and there are numbers for 93 sounds.

HOW. Each sound is cut into the parts of the song in which it is needed (`parts`; less than so many steps without it do not count). seats.cpp looks for places for all of them, first of all so that AIR bytes stay
free, then with as few bytes as possible to load in every round: once and quickly, and if that does not do several times at once with other dice and other parts (SEARCHES). That can take ten minutes, so what it finds is kept
(build/own/seats) until the song, its room or the program changes. The answers for the finished songs lie beside them (music/finished/seats): a list of numbers each, under the sum of the question."""
import concurrent.futures, hashlib, os, subprocess, sys, threading
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.realpath(os.path.join(HERE, '..', '..', '..'))
if HERE not in sys.path: sys.path.insert(0, HERE)
import strokes, turns
KEPT = os.path.join(ROOT, 'build', 'own', 'seats')
GIVEN = os.path.join(ROOT, 'music', 'finished', 'seats')
ASKED = []					# the files of the answers that were wanted, in this order
AIR = 2048					# bytes that shall stay free if it can be
SEARCHES = [(2000, 200000, 1, .004, 1000)], [(4000, 500000, 1, .0005, 300), (4000, 500000, 2, .0005, 300), (3000, 500000, 2, .0005, 300), (3000, 500000, 1, .0005, 100)]		# (parts so many steps apart, tries, dice, what a byte that comes again in every round weighs, how much worse a change may be at the beginning): the second row at once, and only if the first one leaves less than AIR. Finer parts than these need more numbers than there are
ENTRY = 8					# bytes of the list for a place more


def lead(piece): return turns.EARLY + -(-len(piece.data) // turns.SENT) + 4		# (turns.lead leaves half as much again for other loads; here the proof is part of the search)


def positions(spans, first, wide):
	"""Spans of the song and its rounds as spans of the song that is played once."""
	out = []
	for a, b in spans:
		while a < b:
			here = a if a < first else first + (a - first) % wide
			c = min(b, a + (first if a < first else first + wide) - here)
			out.append((here, here + c - a))
			a = c
	return sorted(out)


def parts(piece, first, wide, apart):
	"""The spans of a sound, a list for each part of the song: what is less than `apart` steps from each other belongs together, in any round."""
	rows = []
	for a, b in piece.spans:
		if rows and a - lead(piece) <= rows[-1][-1][1] + turns.LEFT + apart: rows[-1].append((a, b))
		else: rows.append([(a, b)])
	root = list(range(len(rows)))
	def of(i):
		while root[i] != i: i = root[i]
		return i
	end, who = -1, 0
	for a, b, i in sorted((a, b, i) for i, row in enumerate(rows) for a, b in positions(row, first, wide)):
		if a < end: root[of(i)] = of(who)
		if b > end: end, who = b, i
	out = {}
	for i, row in enumerate(rows): out.setdefault(of(i), []).extend(row)
	return [sorted(x) for x in out.values()]


def wanted(piece, spans):
	"""[[first step, last step]] in which a piece must lie in the sound memory: its spans with the time to bring it before and what may still
	sound behind, joined where they touch."""
	out = []
	for a, b in spans:
		a, b = a - lead(piece), b + turns.LEFT
		if out and a <= out[-1][1]: out[-1][1] = max(b, out[-1][1])
		else: out.append([a, b])
	return out


def nearest(where, step):
	"""Which of [((from, to), what), ...] a note finds that begins in this step."""
	far, what = min((max(s[0] - step, step - s[1], 0), n) for s, n in where)
	if far > 40: raise strokes.Refused(f'seats.py does not know where a note at {step * .002:.2f} s finds its sound')		# (the converter gives work of a dear step to those before it)
	return what


def program():
	"""The path of the search (seats.cpp) as a program. It is built if this source has not been built yet: its name in KEPT says which source it
	is from."""
	source = os.path.join(HERE, 'seats.cpp')
	made = os.path.join(KEPT, 'program-' + hashlib.sha1(open(source, 'rb').read()).hexdigest()[:12])
	if not os.path.exists(made):
		os.makedirs(KEPT, exist_ok=True)
		new = f'{made}.{os.getpid()}'
		subprocess.run([os.environ.get('CXX', 'g++'), '-O2', '-std=c++17', '-o', new, source], check=True)
		os.replace(new, made)
	return made


def found(pieces, notes, fixed, first, wide, goal, spare, apart, tries, dice, weight, heat):
	"""(bytes, loads, bytes of a round, [[(address, spans), ...] for each piece]) or None. notes: {sound: (steps of its
	notes, its piece, the sound in which it goes on or None)}; fixed: pieces that keep one place; spare: numbers that are free for one more place of a sound."""
	some = [parts(p, first, wide, apart) if k not in fixed else [[tuple(s) for s in p.spans]] for k, p in enumerate(pieces)]
	flat = lambda spans: ' '.join([str(len(spans)), *(str(int(x)) for s in spans for x in s)])
	rows = [f'{k} {len(pieces[k].data)} {flat(x)} {flat(wanted(pieces[k], x))}' for k, mine in enumerate(some) for x in mine]
	begins = [sum(map(len, some[:k])) for k in range(len(some))]
	where = [[(s, begins[k] + n) for n, spans in enumerate(mine) for s in positions(spans, first, wide)] for k, mine in enumerate(some)]
	uses = {i: set() for i in notes}
	for i, (steps, k, on) in notes.items():
		for step in steps:
			other = -1 if on is None else nearest(where[notes[on][1]], step)
			uses[i].add((nearest(where[k], step), other))
			if on is not None: uses[on].add((other, -1))
	text = '\n'.join([f'{len(rows)} {len(pieces)} {first} {wide} {turns.SENT} {turns.EARLY} {turns.LEFT} {turns.PASSES}', *rows, f'{len(uses)} {ENTRY}', *(flat(sorted(x)) for x in uses.values())])
	tool = program()
	name = hashlib.sha1(f'{os.path.basename(tool)} {tries} {goal} {dice} {weight} {spare} {heat}\n{text}'.encode()).hexdigest()
	file = os.path.join(GIVEN if os.path.exists(os.path.join(GIVEN, name)) else KEPT, name)
	ASKED.append(file)
	if not os.path.exists(file):
		mine = f'{file}.{os.getpid()}.{threading.get_ident()}'		# (two searches can be the same one)
		open(mine + '.in', 'w').write(text)
		said = subprocess.run([tool, mine + '.in', str(tries), str(goal), str(dice), str(weight), str(ENTRY * spare), str(heat)], capture_output=True, text=True, check=True).stdout
		open(mine, 'w').write(said)
		os.replace(mine, file)
		os.remove(mine + '.in')
	said = list(map(int, open(file).read().split()))
	if not said: return None
	at = iter(said[3:])
	return (*said[:3], [[(next(at), x) for x in mine] for mine in some])


def together(pieces):
	"""The most bytes that are wanted at the same time: with less room than that there is nothing to look for."""
	bytes_, most = 0, 0
	for _, n in sorted(x for p in pieces for a, b in wanted(p, p.spans) for x in ((a, len(p.data)), (b, -len(p.data)))):
		bytes_ += n
		most = max(most, bytes_)
	return most


def better(song, made, no):
	"""The song with more than one place for its big sounds, or None if that does not help. no: the Refused with which samples.place gave up; its
	`big` says what did not fit. First comes a quick search, then, if that one does not leave AIR bytes free, the long one (SEARCHES). Of
	several answers that leave so much the one that sends least in a round, otherwise the one that needs the fewest bytes."""
	big = getattr(no, 'big', None)
	if not big or song.get('seats_by') or not big['pieces']: return None
	pieces, first, wide, room = big['pieces'], big['first'], big['wide'], big['top'] - big['begin']
	if together(pieces) > room: return None
	at, _, _, _ = strokes.clock(song, song['end'] + 1)
	notes = {i: (set(), k, big['keeps'][i][0] if i in big['keeps'] else None) for i, k in sorted(big['group'].items())}
	for track in song['tracks']:
		for note in track:
			if note['sound'] in notes: notes[note['sound']][0].add(at[note['at']])
	spare = (256 - strokes.FIRST) // 2 - len(song['sounds'])
	best = None
	for row in SEARCHES:
		program()
		if len(row) > 1: print(f"{song['name']}: looking for places in the sound memory, this can take ten minutes", flush=True)
		with concurrent.futures.ThreadPoolExecutor(len(row)) as pool: these = [*pool.map(lambda how: found(pieces, notes, big['fixed'], first, wide, room - AIR, spare, *how), row)]
		for here in these:
			if here and here[0] <= room and (not best or (max(here[0], room - AIR), here[2]) < (max(best[0], room - AIR), best[2])): best = here
		if best and best[0] <= room - AIR: break
	if not best: return None
	return seated(song, big, best[3])


def seated(song, big, some):
	"""The song with a sound for each place."""
	at, _, _, _ = strokes.clock(song, song['end'] + 1)
	first, wide, group, keeps = big['first'], big['wide'], big['group'], big['keeps']
	spots = [sorted({a for a, _ in mine}) for mine in some]
	where = [[(s, spots[k].index(a)) for a, spans in mine for s in positions(spans, first, wide)] for k, mine in enumerate(some)]
	spot = lambda k, step: nearest(where[k], step)			# at which of its places piece k lies when a note begins there
	new, sounds, seats, tracks = {}, [], {}, []
	def copy(i, mine, other):
		"""The number of sound i at its place `mine`, going on in its other one's place `other`."""
		if (i, mine, other) in new: return new[i, mine, other]
		n = new[i, mine, other] = len(sounds)
		s = song['sounds'][i]
		same = sum(k[0] == i for k in new)
		sounds.append({**s, 'name': s['name'] + (f' ({same})' if same > 1 else ''), 'place': mine, 'was': i})
		seats[sounds[n]['name']] = spots[group[i]][mine]
		return n
	for notes in song['tracks']:
		row = []
		for note in notes:
			i = note['sound']
			if i is None or i not in group: row.append(note if i is None else {**note, 'sound': copy_plain(song, i, new, sounds)}); continue
			step = at[note['at']]
			other = spot(group[keeps[i][0]], step) if i in keeps else None
			row.append({**note, 'sound': copy(i, spot(group[i], step), other)})
		tracks.append(row)
	for (i, _, other), n in list(new.items()):
		if other is not None: sounds[n]['into'] = [copy(keeps[i][0], other, None), song['sounds'][i]['into'][1]]
	return {**song, 'sounds': sounds, 'tracks': tracks, 'seats': seats, 'seats_by': 'seats.py'}


def copy_plain(song, i, new, sounds):
	"""A sound that has no place of its own: one that comes from the ROM block by block."""
	if (i, None, None) not in new: new[i, None, None] = len(sounds); sounds.append({**song['sounds'][i], 'was': i})
	return new[i, None, None]
