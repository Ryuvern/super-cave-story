# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""The game's 79 sound effects for our own driver: which lie in the sound memory as scores, which come from the ROM as recordings, and what the choice between them needs to know.

	python3 sound/own/effects/effects.py [--jobs 4]		writes build/own/effects/effects.json, samples/NAME.brr and recordings/NNN.brr
	table()							the same as a dictionary

effects.json: {"effects": {number: ...}, "samples": {name: ...}}. An effect (its number is the original's):
	name, rank		rank: 1 to 79, each only once; the game calls it SFX_n. 1 = needed most. need x 12 + loudness at its beginning, of equal ones the lower number first
	rom			true: a recording for ring E (recording = its file, count = how many blocks of 9 bytes); false: scores
	endless, uncut, noise	it goes on until somebody stops it; nothing may cut it off, not even itself; it uses the chip's noise
	need			0 to 4: how much the player needs to hear it. One step weighs as much as 6 dB
	volumes			[first voice, second voice], for both sides alike
	scores			[alone] or [alone, first of two, second of two], hex. A sample stands in them as its place in "samples". If there is a voice free for a second part, it plays the last two in place of the first
	steps, second_steps	of 2 ms from its first order to its end (an endless one: one round), of the first and of the second voice
	lengths			steps of each score (alone it can be a little shorter than as the first of two; `steps` is the longer of both)
	body			steps until it has fallen 14 dB under its loudest moment: from then on it gives way to a note of the song
	loudness		for each 16 steps from its beginning: the loudest that is still to come, in half dB above -60 dB from the loudest of all effects, 0 to 120
	samples			names. In "samples": file, bytes (9 a block), and what stands in the chip's list: it begins at its first byte and goes round at byte `round_at` of the sample `round`
				(mostly itself; null: it plays once), and its bytes (brr, hex)

Everything of the effects' sound is computed from the original's own program, build/original/game/Doukutsu.exe: forms/forms.py makes the scores and their samples, nearer.py those that it makes nearer still,
recordings.py the recordings. Nothing of it goes into Git."""
import functools, json, os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.realpath(os.path.join(HERE, '..', '..', '..'))
OUT = os.path.join(ROOT, 'build', 'own', 'effects')
sys.path[:0] = [HERE]
import numpy as np
import score						# (recordings.py only where something is made: whoever just reads the file does not need the original program's sound)

# Which come from the ROM: long, noisy or rare ones that start so seldom that one ring can serve them. All others stay in the sound memory
ROM = {6, 11, 17, 20, 21, 25, 27, 29, 33, 35, 38, 42, 43, 44, 48, 53, 56, 59, 60, 61, 62, 63, 64, 65, 72, 101, 102, 103, 104, 105, 108, 115, 116}
PAIRS = {32, 49, 54, 106}			# with a second voice if one is free (28 shot_hit has none: a form for two is no nearer to the original)
UNCUT = {16, 17, 27, 38, 42}			# hurt, death, level up, items: nothing cuts them off. The endless ones may not be cut either: the game asks for them again and again
# How much the player needs to hear it: 4 what happens to himself, 3 a danger that comes and big events, 2 hits, enemies' shots, his own shots, 1 his jump and the like, 0 all others
NEED = {n: need for need, numbers in {
	4: (14, 16, 17, 20, 27, 38, 42),
	3: (5, 18, 22, 25, 29, 35, 44, 72, 101, 103, 115, 116),
	2: (1, 2, 4, 11, 12, 28, 31, 32, 33, 34, 37, 39, 43, 47, 48, 49, 50, 51, 52, 53, 54, 55, 56, 57, 59, 60, 61, 62, 63, 64, 65, 70, 71, 100, 102, 104, 106, 114, 117),
	1: (15, 21, 26, 113)}.items() for n in numbers}
ROW, LOUDEST, TAIL_DB = 16, 120, 14		# steps for each number of "loudness"; half dB of the loudest of all effects; how far under its loudest moment the body of an effect ends


@functools.lru_cache(None)
def course(n):
	"""How loud the original's effect is for the ear, in dB, every 8 ms: its energy above 150 Hz, tones around 3.3 kHz up to 6 dB more (there the ear is sharpest)."""
	hop, wide = 256, 1024
	import recordings
	x = np.pad(recordings.sound(n), (wide // 2, wide))
	f = np.fft.rfftfreq(wide, 1 / 32000)
	ear = np.where(f > 150, 10 ** (np.where(f > 1000, 6 * np.exp(-.6 * (f / 1000 - 3.3) ** 2), 0) / 10), 0)
	window = np.hanning(wide)
	rows = [((np.abs(np.fft.rfft(x[k:k + wide] * window)) ** 2) * ear).sum() for k in range(0, len(x) - wide, hop)]
	return 10 * np.log10(np.maximum(rows, 1e-9))


def loudness(n, steps, endless, top):
	"""The numbers of "loudness", and the steps of its body."""
	line = course(n)
	if endless: line = np.full(1, line.max())
	to_come = np.maximum.accumulate(line[::-1])[::-1]
	rows = [max(0, min(LOUDEST, round(float(LOUDEST + 2 * (to_come[4 * k] - top))))) if 4 * k < len(to_come) else 0 for k in range(-(-steps // ROW))]
	body = 4 * (int(np.flatnonzero(line > line.max() - TAIL_DB)[-1]) + 1)
	return rows, steps if endless else min(steps, body)


def sample(name, samples):
	"""One entry of "samples"."""
	facts = samples[name]
	data = bytes.fromhex(facts['brr'])
	assert len(data) == facts['bytes'] and len(data) % 9 == 0 and data[-9] & 1, name
	around = facts['round']
	assert (around is None) == (not data[-9] & 2), name
	return {'file': os.path.join('samples', name + '.brr'), 'bytes': len(data), 'round': around, 'round_at': facts['round_at'] if around else 0, 'brr': facts['brr']}


@functools.lru_cache(None)
def table(jobs=4):
	"""The contents of effects.json as a dictionary (the head of this file says what is in it). Each effect gets the form that forms/ and
	nearer.py made for it, or its recording; then its scores, its loudness over time, and at the end its rank among all of them. jobs: how
	many effects are worked on at the same time."""
	import recordings
	sys.path.insert(1, os.path.join(HERE, 'forms'))
	import forms, nearer
	facts = nearer.over(forms.made(jobs))
	forms.write(facts)			# (forms.json and its samples, as forms/forms.py writes them)
	names, top, effects, used = recordings.recipes.NAMES, max(course(n).max() for n in recordings.recipes.NAMES), {}, {}
	assert len(names) == 79 and ROM | set(facts['effects']) == set(names) and not ROM & set(facts['effects']) and {n for n, f in facts['effects'].items() if 'two' in f} == PAIRS and not PAIRS & set(nearer.PLANS)
	for n in sorted(names):
		row = {'name': names[n], 'rank': 0, 'rom': n in ROM, 'endless': False, 'uncut': n in UNCUT, 'noise': False, 'need': NEED.get(n, 0), 'volumes': [0, 0], 'second_steps': 0, 'scores': [], 'samples': []}
		if n in ROM:
			blocks, row['steps'], row['volumes'][0] = recordings.record(n)
			row |= {'recording': os.path.join('recordings', f'{n:03}.brr'), 'count': len(blocks) // 9, 'lengths': [row['steps']]}
		else:
			form = facts['effects'][n]
			voices = [*form['one'], *form.get('two', ())]
			assert len(form['one']) == 1 and len(voices) in (1, 3)
			row['samples'] = list(dict.fromkeys(s for v in voices for s in v['sounds']))
			row['volumes'] = [score.volume_of(*voices[:2]), score.volume_of(voices[2]) if len(voices) > 1 else 0]
			row['endless'] = voices[0].get('loop') is not None
			row['uncut'] |= row['endless']
			row['noise'] = any(note['sound'] is None for v in voices for note in v['notes'])
			wide = []
			for v, volume in zip(voices, (row['volumes'][0], *row['volumes'])):
				data, wanted = score.pack(v, row['samples'].index, volume)
				score.check(data, wanted, v.get('loop') is not None)
				row['scores'].append(data.hex())
				wide.append(len(wanted))
			assert len(row['scores']) == 1 or len(row['scores'][1]) // 2 < 256, 'the second voice begins less than 256 bytes behind the first one'
			row['steps'], row['second_steps'], row['lengths'] = max(wide[:2]), wide[2] if len(wide) > 1 else 0, wide
			for s in row['samples']:
				used[s] = sample(s, facts['samples'])
				if used[s]['round'] not in (None, s): used.setdefault(used[s]['round'], sample(used[s]['round'], facts['samples']))
		row['loudness'], row['body'] = loudness(n, row['steps'], row['endless'], top)
		effects[n] = row
	order = sorted(effects, key=lambda n: (-worth(effects[n]), n))
	for i, n in enumerate(order): effects[n]['rank'] = i + 1
	return {'effects': effects, 'samples': {s: used[s] for s in sorted(used)}}


def worth(e): return e['need'] * 12 + e['loudness'][0]


def recording(n):
	import recordings
	return recordings.record(n)[0]


def put(path, data):
	"""Whoever reads the file meanwhile gets the old one or the new one, never an empty one."""
	with open(path + '.new', 'wb') as f: f.write(data)
	os.replace(path + '.new', path)


def write(out=OUT, jobs=4):
	"""Makes the table and writes it with its samples and recordings into `out`. Returns the table."""
	t = table(jobs)
	for folder in ('samples', 'recordings'): os.makedirs(os.path.join(out, folder), exist_ok=True)
	for s in t['samples'].values(): put(os.path.join(out, s['file']), bytes.fromhex(s['brr']))
	for n, e in t['effects'].items():
		if e['rom']: put(os.path.join(out, e['recording']), recording(n))
	put(os.path.join(out, 'effects.json'), json.dumps(t, indent='\t').encode())
	return t


def main():
	t = write(jobs=int(sys.argv[sys.argv.index('--jobs') + 1]) if '--jobs' in sys.argv else 4)
	inside, rom = ([e for e in t['effects'].values() if e['rom'] == k] for k in (False, True))
	scores = {x for e in inside for x in e['scores']}
	print(f"{len(inside)} effects in the sound memory: {len(t['samples'])} samples of {sum(s['bytes'] for s in t['samples'].values()):,} bytes, {len(scores)} scores of {sum(map(len, scores)) // 2:,}; {len(rom)} from the ROM: {9 * sum(e['count'] for e in rom):,} bytes")


if __name__ == '__main__': main()
