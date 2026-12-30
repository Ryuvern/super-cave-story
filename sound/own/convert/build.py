# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""The sound of the cartridge: all songs of the three soundtracks, the jingles, the effects, and the driver itself, in the form in which they lie in the ROM (rom.py).

	python3 sound/own/convert/build.py				everything, into build/own/rom
		[--sets original,snes,final] [--jobs 8]			only these soundtracks
	python3 sound/own/convert/build.py try PATH [NAME]		one song: does it go, and what does it need? NAME: as which song, if its own name says nothing

What comes out, in build/own/rom:	areas/BB.bin, own_tables.inc, sound_data.inc, sound.s, sound.cfg, driver.inc	for the game (rom.py)
					rom.json						what lies where and whose it is
					songs/<set>/NAME.json			what there is to know of each song (rom.facts)
A song that cannot be played stops the build with a sentence that says why. Songs that have not changed since the last time are taken from build/own/rom/kept."""
import argparse, glob, hashlib, json, multiprocessing, os, pickle, sys, time, traceback
for limit in ('OPENBLAS_NUM_THREADS', 'OMP_NUM_THREADS'): os.environ.setdefault(limit, '1')
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.realpath(os.path.join(HERE, '..', '..', '..'))
if HERE not in sys.path: sys.path.insert(0, HERE)
import kit, pack, rom, rooms, samples, seats, strokes, table
sys.path.append(os.path.join(HERE, '..', 'start'))
import star

OUT = os.path.join(ROOT, 'build', 'own', 'rom')
TOOLS = [*(os.path.join(HERE, f) for f in ('build.py', 'kit.py', 'rom.py', 'samples.py', 'seats.cpp', 'seats.py', 'shape.py', 'strokes.py', 'table.py', 'turns.py')), *glob.glob(os.path.join(ROOT, 'sound', 'own', 'data', '*.py')),
	os.path.join(ROOT, 'sound', 'own', 'effects', 'recordings.py'), *glob.glob(os.path.join(ROOT, 'sound', 'own', 'driver', '*.asm')), os.path.join(ROOT, 'sound', 'own', 'driver', 'build.py')]


def numbers():
	"""{name: number in the cartridge's table}: the soundtracks' songs, and our shooting star at power-on, which is no song of the game (../start/star.py)."""
	return kit.numbers() | {star.NAME: star.NUMBER}


def fade(name):
	"""The original turns its music down once in each of its steps, 50 times: so long is one of them, in 1/16 of our 2 ms."""
	facts = kit.original().get(kit.INSTEAD.get(name, name))
	return facts['step_ms'] * 8 if facts else 0


def ends(name, song, made, rows):
	"""The step at which a jingle is over: then the song below comes back. It must be so in its intro, and its round is silence."""
	down, over, registers, sizes = 0, 0, {}, {n: len(samples.encode(s)[0]) // 9 for n, s in zip(made.numbers, song['sounds'])}
	for step, events in made.intro.groups:
		for what, x, *more in events:
			if what == 'set': registers.update({x + i: value for i, value in enumerate(more[0])})
			elif what == 'off': down &= ~x; over = step + samples.RELEASE
			elif what == 'on':
				down &= ~more[0]
				for v in range(8):
					if x >> v & 1:
						number, pitch = registers[16 * v + 4], registers[16 * v + 2] + 256 * registers[16 * v + 3]
						if number < made.drums: down |= 1 << v
						else: over = max(over, step + int(sizes[number] * 1024 / pitch) + samples.RELEASE)		# (a drum ends by itself)
	heard = max((r for r, row in enumerate(rows) if max(row) > 5), default=-1) + 1			# (what has died away before it ends counts no longer)
	over = min(over, table.ROW * heard + samples.RELEASE)
	if down or over > made.intro.length or any(e[0] == 'on' for _, events in made.round.groups for e in events): raise samples.Refused(f'{name}: a jingle must be over with its intro, and be silent from there on')
	return over


def one(set_, name, song, mark, jingle=False, seek=True):
	"""Returns (Entry, facts). song: a neutral song; mark: the first byte that is not the song's; seek: if it does not fit, look for more than one place for its sounds (seats.py)."""
	kit.look(song)
	made = strokes.of(song)
	try: laid = samples.place(song, made, mark, jingle=jingle)
	except strokes.Refused as no:
		other = seats.better(song, made, no) if seek and not jingle else None
		if not other: raise
		song, made = other, strokes.of(other)
		laid = samples.place(song, made, mark)
	rows = table.of(song, made)
	over = ends(name, song, made, rows[0]) if jingle else 0
	entry = rom.song_entry(name, made, laid, rows, fade(name), song.get('walk') if laid.delay else None, over)
	seated = {'seats': {n: s['was'] for n, s in zip(made.numbers, song['sounds'])}} if song.get('seats_by') else {}		# (the number that the chip has for a sound: which one of the song it is)
	return entry, {**seated, 'jingle': over, **rom.facts(set_, numbers().get(name, 0), name, made, laid, rows, entry), 'mark': mark}


def kept(set_, name, path, mark, deeper, stamp):
	"""`one` for the song in a file, from the last time if nothing has changed. Returns (Entry or None, facts, what is wrong).
	deeper: a song that does not go below `mark` may reach up to here."""
	try:
		song = kit.load(path) | {'name': name}
		key = hashlib.sha1(json.dumps([{k: v for k, v in song.items() if k != 'from'}, set_, name, mark, *([deeper] if deeper > mark else []), stamp], sort_keys=True).encode()).hexdigest()
		file = os.path.join(OUT, 'kept', f'{set_}-{name}.pickle')
		if os.path.exists(file):
			try: was = pickle.load(open(file, 'rb'))
			except Exception: was = None		# (cut off while it was written)
			if was and was[0] == key: return was[1], was[2], None
		try: entry, facts = one(set_, name, song, mark, name in kit.JINGLES, deeper <= mark)
		except strokes.Refused:
			if deeper <= mark: raise
			entry, facts = one(set_, name, song, deeper, name in kit.JINGLES)
		facts['from'] = path
		os.makedirs(os.path.dirname(file), exist_ok=True)
		pickle.dump((key, entry, facts), open(f'{file}.new', 'wb'))
		os.replace(f'{file}.new', file)
		return entry, facts, None
	except strokes.Refused as no: return None, None, f'{set_}: {no}'
	except Exception as no:				# (an error of this converter and not of the song: the other songs are built all the same, and the build still stops)
		return None, None, f"{set_}: {name}: the converter itself fell over this song ({path}); tell its maker:\n{''.join(traceback.format_exception(no)[-3:])}"


def stamp():
	"""Says whether the tools are the ones of the last time."""
	h = hashlib.sha1()
	for f in TOOLS:
		if os.path.exists(f): h.update(open(f, 'rb').read())
	return h.hexdigest()


def job(x): return x[:2], kept(*x)


def marks(layout, number):
	"""(the first byte that is not the song's; how far it may reach if it must). A song that no room plays leaves room for the effects of any room. If it is too big for that, it may have the place of the rooms' pieces:
	the game knows that they are gone then and brings them again with the next song (src/sound/own/rooms.s, pieces_lost), and what his weapons and he himself ask for lies above them."""
	return (layout.marks[number],) * 2 if number in layout.marks else (layout.lowest, layout.floor)


def all_(sets, jobs):
	"""Builds everything; returns the Rom."""
	began = time.time()
	effects = json.load(open(rooms.EFFECTS))
	layout = rooms.layout(effects)
	number_of, tools = kit.numbers(), stamp()
	work = {(s, n): p for s in sets for n, p in kit.sources(s).items() if n in number_of}
	if not work: raise SystemExit('build.py: no songs')
	missing = [f'{s}: {n}' for s in sets for n in number_of if (s, n) not in work and not (s == 'original' and n in kit.INSTEAD)]
	if 'original' in sets:			# (a number that a soundtrack lacks is looked for in the Original one: so it is there for all)
		number_of = numbers()
		work['original', star.NAME] = star.write(os.path.join(OUT, star.NAME + '.json'))
	for s in sets:
		if not any(of == s for of, _ in work): raise SystemExit(f'build.py: there are no songs of the soundtrack "{s}" here. --sets {",".join(x for x in sets if any(of == x for of, _ in work)) or "original"} builds without it; the game\'s menu then does not show it')
	if missing: raise SystemExit(f'build.py: songs are missing: {", ".join(missing)}')
	line = [(s, n, p, *marks(layout, number_of[n]), tools) for (s, n), p in work.items()]
	line.sort(key=lambda x: -os.path.getsize(x[2]))		# the longest first
	if jobs == 1: done = dict(map(job, line))
	else:
		with multiprocessing.get_context('fork').Pool(min(jobs, len(line))) as pool: done = dict(pool.imap_unordered(job, line, 1))
	bad = sorted(no for _, _, no in done.values() if no)
	if bad: raise strokes.Refused('\n'.join(bad))
	entries = {(s, number_of[n]): (n, done[s, n][0]) for s, n in work}
	made = rom.build(entries, layout, effects, os.path.dirname(rooms.EFFECTS), OUT, {number_of[new]: number_of[old] for new, old in kit.INSTEAD.items()}, (*kit.HOUSE[:2], *(number_of[n] for n in kit.HOUSE[2:])))
	made.facts, made.layout = {k: x[1] for k, x in done.items()}, layout
	for (s, n), facts in made.facts.items():
		facts['rom'] = rom.told(made.entries[s, number_of[n]][1])		# (as they are packed)
		to = os.path.join(OUT, 'songs', s, f'{n}.json')
		os.makedirs(os.path.dirname(to), exist_ok=True)
		json.dump(facts, open(to, 'w'), indent=1)
	print(report(made, list(sets), time.time() - began))
	return made


def report(r, sets, seconds):
	"""What the build says at its end, as text: a line for each soundtrack (its fullest song, its dearest group of strokes, how long the ring
	lasts at least), then the bytes in the ROM by kind."""
	out = []
	for s in sets:
		f = [x for (t, _), x in r.facts.items() if t == s]
		if not f: continue
		full = max(f, key=lambda x: x['used'] / x['room'])
		dear = max(f, key=lambda x: max(g[1] for g in x['groups']['intro'] + x['groups']['round']))
		most = lambda x: max(g[1] for g in x['groups']['intro'] + x['groups']['round'])
		out.append(f"{s:9}{len(f):3} songs; fullest {full['name']} with {full['used']:,} of {full['room']:,} bytes; dearest group {most(dear)} cycles ({dear['name']}); a full ring lasts {min(x['least_ms'] for x in f)} ms at least")
	size = {}
	for data, users in r.users.items(): size[users[0][0]] = size.get(users[0][0], 0) + len(data)
	asked = sum(len(d) * len({w for _, _, w in u}) for d, u in r.users.items())
	out.append('ROM: ' + ', '.join(f'{k} {v:,}' for k, v in sorted(size.items(), key=lambda x: -x[1])) + f', tables {r.tables + r.more:,}; together {sum(size.values()) + r.tables + r.more:,} bytes in {sum(u > 0 for _, _, u in r.free)} areas ({asked - sum(size.values()):,} saved because equal bytes stand there once); {seconds:.0f} s')
	return '\n'.join(out)


def try_(path, name=None):
	"""One song for its maker: what it needs, or why it does not go."""
	song = kit.load(path)
	name = name or song['name']
	layout = rooms.layout(json.load(open(rooms.EFFECTS)))
	mark, deeper = marks(layout, kit.numbers().get(name, 0))
	print(kit.told(song))
	try: entry, f = one('try', name, song, mark, name in kit.JINGLES)
	except strokes.Refused:
		if deeper <= mark: raise
		mark = deeper
		entry, f = one('try', name, song, mark, name in kit.JINGLES)
	groups = f['groups']['intro'] + [[f['intro'] + a, b, c] for a, b, c in f['groups']['round']]
	at, dear, _ = max(groups, key=lambda g: g[1])
	print(f"sound memory: {f['used']:,} of {f['room']:,} bytes ({'any room may play it' if mark == layout.lowest else 'no room plays it, so it may have the place of their effects' if mark == layout.floor else f'with the rooms that play {name}'}), the echo {f['echo']['bytes']:,} beside that")
	print(f"notes: {sum(f['plain']):,} bytes of strokes, in the ROM {sum(map(len, pack.all_([d for k, _, d in entry.pieces if k == 'strokes'], [])[1][0])):,} with codes of its own; a full ring lasts {f['least_ms']} ms at least; the dearest step has {dear} of 2,048 cycles ({at * .002:.2f} s)")
	rounds = [x for x in f['memory'] if x['again']]
	if f['turns']: print(f"its sounds have {f['whole']:,} bytes: they only go in because some take turns in one place. {len(rounds)} loads with {sum(x['bytes'] for x in rounds):,} bytes come again in every round")
	else:
		try: small = samples.place(song, strokes.of(song), mark, least=True)
		except strokes.Refused: small = None
		if small and small.used < f['used'] * .97: print(f"if sounds that are never needed together took turns in one place it would have {small.used:,} bytes (the build does that by itself when a song is too big otherwise)")
	print(f"loads: {f['before']} of {len(f['memory'])} pieces before the first note" + (f"; sounds that no note plays: {', '.join(f['unused'])}" if f['unused'] else ''))


def main():
	if sys.argv[1:2] == ['try']:
		if len(sys.argv) < 3 or not os.path.exists(sys.argv[2]): raise SystemExit('build.py try PATH [NAME]: there is no such path')
		return try_(*sys.argv[2:4])
	p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
	p.add_argument('--sets')
	p.add_argument('--jobs', type=int, default=8)
	o = p.parse_args()
	all_((o.sets or ','.join(kit.SETS)).split(','), o.jobs)


if __name__ == '__main__':
	try: main()
	except strokes.Refused as no: raise SystemExit(f'build.py: the sound was not built.\n{no}')
