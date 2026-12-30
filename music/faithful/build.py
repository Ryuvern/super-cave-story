# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""The Original soundtrack for our own sound driver, as near to the original as the chip can come: every note and every drum of it, on eight voices.

	python3 music/faithful/build.py [--jobs 4] [--out DIR] [--forms FILE | --forms -] [SONG ...]

It reads the original program (never runs it) and writes to build/music/faithful, of which nothing may go into Git:
	songs/NAME.json		the song as plain facts, with its samples (sound/own/data/song.py says what stands in it): what sound/own/convert/build.py makes the cartridge's bytes of
	report.json		sizes, and what had to give way
It takes the forms of the rounds (sounds.py, shut.py) from forms.json in the same folder if there is one, else from the list kept beside this program (forms.json); --forms -: every round in the plain form, loop 0.

HOW EIGHT VOICES ARE ENOUGH: join.py finds out how long each sound is needed and lets sounds share a voice, place.py gives each one a voice, bank.py makes the samples.
"""
import argparse, collections, json, os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.realpath(os.path.join(HERE, '..', '..'))
sys.path[:0] = [p for p in (HERE, os.path.join(ROOT, 'music'), os.path.join(ROOT, 'tools')) if p not in sys.path]
import stems				# (first: it says how many threads numpy takes)
import arrange, join, original, place, sounds
from bank import Bank
from join import OVERALL

OUT = os.path.join(ROOT, 'build', 'music', 'faithful')
NUMBERS = 93				# sounds that a song may have
BUNDLE = 900				# bytes of short sounds that are loaded together (sound/own/convert/samples.py), in a song whose sounds all lie side by side
BEGINS = 6000				# bytes that must be in the sound memory before the first note, if possible: a song's beginning waits for them, 1,040 in each picture
OPENING = {'ESCAPE': (1, 1.5), 'LASTBTL': (1, 1), 'WANPAK2': (2.5, 1.5)}				# song: (seconds, samples stored for one of the original's): so long its drums have no more, because the brighter ones cannot be there in time
ROOM = 47000				# bytes for its samples, if possible: then all of them lie side by side
SLOW = [4, 4, 6, 4, 4, 4]				# (sounds.LIMITS if there is room: no drum loses treble because it is played slowly)
GOOD = (-60, 0, SLOW, 6000), (-48, 0, SLOW, ROOM), (-48, 0, sounds.LIMITS, ROOM + 1500), (-48, .05, sounds.LIMITS, ROOM), (-36, 0, sounds.LIMITS, ROOM), (-36, .05, sounds.LIMITS, ROOM), (-36, .25, sounds.LIMITS, 1 << 20)
					# dB beside a wave that may be left out of it; how often a drum must be played at low keys to get a brighter recording for them (bank.py); samples for one of the
					# original's, at most, by drum; bytes that the song's samples may have: the next line if they have more
ENVELOPE = [15, 7, 7, 0]
LATER = 64				# steps by which the round may begin later than it could, if a note that is held over its end would hear what the intro's own note is told there (over_the_end)
RECORDED = 'FANFALE1', 'FANFALE2'		# (sound/own/convert/kit.py, JINGLES) they become recordings, up to 10.6 kHz, whose own noise is louder than that of a wave's first block, so no other form gains anything for them
SPARING = (8, 1), (200, 1), (600, 1), (200, 2), (600, 2), (600, 3)		# (what a sound more is worth in bytes, dB in which a balance is told): the next one if a song has too many sounds


# ---- The song as facts --------------------------------------------------------------------------------------------------------------

def neutral(player, name, title, song, assignment, bank, cut, stop):
	"""The song in the form of sound/own/data/song.py. A tick is a step of the original; the beats stand in `fine`, to the 2 ms."""
	tracks, fine = [], []
	for v_, voices in enumerate(assignment.channels):
		row = []
		for v, following in zip(voices, voices[1:] + [None]):
			i, pitch, gain, walk = bank.play(v)
			to = lambda l: [min(127, round(x * OVERALL * 128 / gain)) for x in l[1:]]
			n = {'at': v.start, 'end': None, 'sound': i, 'pitch': pitch, 'level': to(v.levels[0]), 'envelope': ENVELOPE, 'priority': v.priority, 'echo': False}
			next_ = following.start if following else 1 << 30
			tone = v.what[0] in ('wave', 'chord')
			end = v.end if tone else v.ring
			lasts = v.start + len(bank.sounds[i].brr) / 9 * 16 / (pitch * sounds.RATE / 4096) * 1000 / song.wait
			if (tone or lasts > v.ring) and end < next_: n['end'] = end
			if n['end'] is None and tone and following is None: n['end'] = end
			changes, now = [], n['level']
			for l in v.levels[1:]:
				if to(l) != now: now = to(l); changes.append([l[0], 0, *now])
			if changes: n['changes'] = changes
			row.append(n)
			for ms, other in walk:
				at = v.start * song.wait * 1000 + 1000 * ms
				if at < min(end, next_, stop) * song.wait * 1000 - 3000: fine.append([int(round(at)), v_, 4, other])
		tracks.append(row)
	raw = player.raw[name]
	return {'format': 1, 'name': name, 'title': title, 'tick_us': song.wait * 1000, 'loop': cut, 'end': stop, 'echo': None, 'room': [], 'begins': BEGINS, 'bundle': BUNDLE if bank.bytes() < 50000 else 0, 'bar': raw[8] * raw[9],
		'sounds': [{'name': s.name, 'file': '', 'bytes': len(s.brr), 'loop': s.loop, 'brr': bytes(s.brr).hex(), **({'back': s.back} if getattr(s, 'back', None) is not None else {})} for s in bank.sounds], 'tracks': tracks, 'fine': sorted(fine)}


def cut_of(song):
	"""The first step from which on both rounds are the same. Notes may be held over it: the driver goes on with them."""
	period = song.loop_end - song.loop_start
	key = lambda n: (n.track, n.key, n.wave)
	at = song.loop_start
	last = song.steps
	def state(s):					# what every track does in this step: the note, how old it is, its volume and place
		return {n.track: (n.key, n.wave, s - n.start, n.volumes[s - n.start], n.pans[s - n.start]) for n in sounding[s]}, sorted(h[:1] + h[2:] for h in hits[s])
	sounding, hits = collections.defaultdict(list), collections.defaultdict(list)
	for n in song.notes:
		for s in range(n.start, n.start + n.length): sounding[s].append(n)
	for h in song.hits: hits[h.start].append(h)
	for s in range(song.loop_end - 1, song.loop_start - 1, -1):
		if state(s) != state(s + period): return s + 1
	return song.loop_start


def over_the_end(facts):
	"""The voices that would play something else than their own note behind the round's end: [(voice, name of the note's sound)]. A note may be held over it, and a change that stands in `fine` belongs to a voice and a time, not to
	a note: what the beginning of the round tells the intro's own note there (a beat that is walked) is told to the held one as well, each time the song comes round, and a walk of the held one ends with the song. That is right only if both are the same note, equally old."""
	loop, stop, tick, wrong = facts['loop'], facts['end'], facts['tick_us'], []
	for v, notes in enumerate(facts['tracks']):
		if not notes: continue
		last, first = notes[-1], next((n['at'] for n in notes if n['at'] >= loop), stop)
		until = min(last['end'] if last['end'] is not None else 1 << 30, stop + first - loop)	# (its voice's first note in the round ends it at the latest)
		if until <= stop: continue
		walk = lambda begin, end, zero: [(us - zero * tick, r, x) for us, w, r, x in facts['fine'] if w == v and begin * tick <= us < end * tick]
		mine = next((n for n in reversed(notes) if n['at'] < loop), None)
		same = mine is not None and loop - mine['at'] == stop - last['at'] and all(mine[k] == last[k] for k in ('sound', 'pitch')) and walk(mine['at'], loop, loop) == walk(last['at'], stop, stop)
		if not same and (walk(loop, loop + until - stop, loop) or walk(last['at'], stop, stop)): wrong.append((v, facts['sounds'][last['sound']]['name']))
	return wrong


def arranged(name, title):
	"""The song on eight voices: its facts and a report. The round begins at the first step from which on both rounds of the original are the same, or a little later (over_the_end)."""
	song = original.Original(stems.PROGRAM).songs[name]
	first = cut_of(song)
	for cut in range(first, min(first + LATER, song.loop_end)):
		made = arranged_from(name, title, cut)
		if not over_the_end(made[0]): return made
	raise SystemExit(f'{name}: wherever the round begins, a note that is held over its end plays the wave of another one')


def arranged_from(name, title, cut):
	player = original.Original(stems.PROGRAM)
	song = player.songs[name]
	raw = player.raw[name]
	roles = arrange.Roles(player, song, raw[8] * raw[9])
	stop = cut + song.loop_end - song.loop_start
	need = stems.Need(name)
	voices = join.voices_of(player, song, roles, need, stop)
	before = join.around(voices, song, stop)
	for each, grain in SPARING:
		joined, spent = join.fewer(player, voices, song, stop, each, grain)
		after = join.around(joined, song, stop)
		found = place.place(joined, stop, cut, song.wait, need)
		for good, (lost, often, limits, most) in enumerate(GOOD):
			bank = Bank(player, song, [v for c in found.channels for v in c], often, lost, limits, (OPENING.get(name, (0, 0))[0] * 1000 / song.wait, OPENING.get(name, (0, 0))[1]))
			if bank.bytes(True) <= most and len(bank.sounds) <= NUMBERS: break		# (by the bytes of the plain form: what the forms cost never makes a song's drums or waves coarser)
		if len(bank.sounds) <= NUMBERS: break
	facts = neutral(player, name, title, song, found, bank, cut, stop)
	report = {'title': title, 'step_ms': song.wait, 'cut': cut, 'end': stop, 'most_needed': int(before.max()), 'percent_over_8': round(100 * float((before > 8).mean()), 2), 'most_needed_after': int(after.max()),
		'grain_db': grain, 'good': good, 'percent_over_8_after': round(100 * float((after > 8).mean()), 2), 'losses': found.losses,
		'sounds': len(bank.sounds), 'sample_bytes': bank.bytes(), 'forms': dict(collections.Counter(s.form for s in bank.sounds if getattr(s, 'form', None))), 'forms_bytes': sum(getattr(s, 'more', 0) for s in bank.sounds),
		'rounds': sum(s.loop is not None for s in bank.sounds), 'walked': sum(getattr(s, 'plain', None) in bank.walked for s in bank.sounds), 'chords': sum(k[0] == 'chord' for k in spent), 'mixes': sum(k[0] == 'mix' for k in spent), 'steps_inside_notes': len(facts['fine']), 'loop_moved_steps': cut - song.loop_start}
	return facts, report


KEPT = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'forms.json')			# the forms of the rounds, as far as this program reads them


def forms(path, song=None):
	"""{name of a round: form} from a list of forms, for this song; {} if there is none."""
	if not path or path == '-' or not os.path.exists(path) or song in RECORDED: return {}
	found = json.load(open(path))
	return {k: v for k, v in found['forms'].items() if v and k not in found.get('not_in', {}).get(song, ())}


def one(job):
	name, title, number, out, forms_ = job
	sounds.FORMS = forms(forms_, name)
	facts, report = arranged(name, title)
	os.makedirs(os.path.join(out, 'songs'), exist_ok=True)
	json.dump(facts, open(os.path.join(out, 'songs', name + '.json'), 'w'))
	report['number'] = number
	return name, report


def main():
	from concurrent.futures import ProcessPoolExecutor
	p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
	p.add_argument('songs', nargs='*'); p.add_argument('--jobs', type=int, default=4); p.add_argument('--out', default=OUT); p.add_argument('--forms', help='the list of forms (default: forms.json in the folder of --out, or the kept one beside this program); -: none')
	o = p.parse_args()
	o.forms = o.forms or next((x for x in (os.path.join(o.out, 'forms.json'), KEPT) if os.path.exists(x)), KEPT)
	if o.forms != '-' and not os.path.exists(o.forms):
		print(f'{o.forms} is not there: every wave begins with a coarse block in every round. All notes and instruments are the same; some of the waves buzz a little.', flush=True)
	songs = json.load(open(os.path.join(ROOT, 'music', 'songs.json')))
	path = os.path.join(o.out, 'report.json')
	report = json.load(open(path)) if os.path.exists(path) else {}
	with ProcessPoolExecutor(o.jobs) as pool:
		for name, r in pool.map(one, [(n, songs[n]['title'], songs[n]['number'], o.out, o.forms) for n in o.songs or songs]):
			report[name] = r
			print(f"{name:9} need {r['most_needed']:2} > {r['most_needed_after']:2}, over 8 {r['percent_over_8']:5} > {r['percent_over_8_after']:4} %, lost {len(r['losses']):3} (worst {max((l[4] for l in r['losses']), default=0):.1f} dB), {r['sounds']:2} sounds with {r['sample_bytes']:6,} bytes ({r['forms_bytes']} for {sum(r['forms'].values())} forms), {r['chords']:2} chords, {r['mixes']:2} mixes, {r['steps_inside_notes']:4} steps inside notes, round moved {r['loop_moved_steps']}", flush=True)
	json.dump(report, open(path, 'w'), indent=1, sort_keys=True)


if __name__ == '__main__': main()
