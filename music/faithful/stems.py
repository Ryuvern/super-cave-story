# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""What every single sound of the original songs adds to what is heard: works it out once for each song and keeps it in build/music/faithful/heard.

	python3 music/faithful/stems.py [--jobs 4] [SONG ...]
	heard(name) {track: [look, band]}	dB that are missing where this track (0 to 7 melody, 8 to 13 drums) does not play, over the intro and two rounds (hearing.py: a look is 8 ms)
	Need(name).until(track, begin, end)	the ms until which a sound is needed: behind it nobody hears whether it goes on
	Need(name).most(track, begin, end)	dB that are missing at the worst moment if it is left out from begin to end (ms)
"""
import os, sys
for limit in ('OPENBLAS_NUM_THREADS', 'OMP_NUM_THREADS'): os.environ.setdefault(limit, '1')
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.realpath(os.path.join(HERE, '..', '..'))
sys.path[:0] = [p for p in (HERE, os.path.join(ROOT, 'music'), os.path.join(ROOT, 'tools')) if p not in sys.path]
import numpy as np
import hearing, native, original

PROGRAM = os.path.join(ROOT, 'build', 'original', 'game', 'Doukutsu.exe')
OUT = os.path.join(ROOT, 'build', 'music', 'faithful')
LOOK = 1000 * hearing.HOP / hearing.RATE		# ms


def work_out(name):
	path = os.path.join(OUT, 'heard', name + '.npz')
	if os.path.exists(path): return name
	player = original.Original(PROGRAM)
	song = player.songs[name]
	tracks = sorted({n.track for n in song.notes} | {8 + h.drum for h in song.hits})
	stem = lambda t: native.decimate(player.mix(song, melody=[t] if t < 8 else [], drums=[t - 8] if t >= 8 else []), original.MIX_RATE // hearing.RATE)
	stems = {t: stem(t) for t in tracks}
	total = sum(stems.values())
	found = {str(t): hearing.loss(hearing.pattern(x), hearing.pattern(total - x)).astype(np.float16) for t, x in stems.items()}
	os.makedirs(os.path.dirname(path), exist_ok=True)
	np.savez_compressed(path[:-4] + '.new.npz', **found)
	os.replace(path[:-4] + '.new.npz', path)
	return name


def heard(name):
	work_out(name)
	with np.load(os.path.join(OUT, 'heard', name + '.npz')) as f: return {int(t): f[t].astype(np.float32) for t in f.files}


class Need:
	def __init__(self, name): self.worst = {t: x.max(axis=1) for t, x in heard(name).items()}

	def span(self, track, begin, end):
		"""The looks whose middle lies in these ms. (A look is as long as four of its steps.)"""
		first = max(0, int(np.ceil(begin / LOOK - 2)))
		return first, self.worst[track][first:max(first + 1, int(np.ceil(end / LOOK - 2)))]

	def until(self, track, begin, end, least=hearing.LEAST):
		first, x = self.span(track, begin, end)
		loud = np.flatnonzero(x >= least)
		return begin if not len(loud) else min(end, (first + int(loud[-1]) + 3) * LOOK)

	def most(self, track, begin, end):
		x = self.span(track, begin, end)[1]
		return float(x.max()) if len(x) else 0.


if __name__ == '__main__':
	from concurrent.futures import ProcessPoolExecutor
	import argparse
	p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
	p.add_argument('songs', nargs='*'); p.add_argument('--jobs', type=int, default=4)
	o = p.parse_args()
	with ProcessPoolExecutor(o.jobs) as pool:
		for name in pool.map(work_out, o.songs or list(original.Original(PROGRAM).songs)): print(name, flush=True)
