# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""The voice table: what is lost if an effect takes a voice now, for every voice and every 16 steps (32 ms) of a song.

	intro, round = of(song, made)		rows of eight numbers 0 to 15
	pack(rows) -> bytes			4 bytes a row, voice 0 in the low half of the first byte, each turned over (EOR) by the row before it: most voices stay as they are, so most
						bytes are 0, and pack.py makes them a third smaller.

	0 to 4		silent, and from the end of this row on for so long: 2 s and more, 1 s, 500, 250, 125 ms
	5		silent, but a note comes sooner than that, and it may be missed
	6 to 13		it sounds, or a note that matters comes within 125 ms. The song's maker says with the note's priority (1 to 15) how much it matters; one less when it has fallen by 10 dB, two by 20 dB
	14		the bass, a kick or a snare in its first 60 ms
	15		never: the tune, a long sound from the ROM (it could not go on in its middle), and any held note that still rises (nobody could say afterwards how far it had come)

A note that nothing can be heard of in its whole life, volume 0, counts as silence, whatever its envelope does.

The levels are the chip's own envelope, worked out here (`course`), times the note's volume: so a note that has died away counts as silent, however long its key is held.
"""
import bisect, collections, functools, itertools, os, sys
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path: sys.path.insert(0, HERE)
import strokes

ROW = 16					# steps of a row
SILENT = 1000, 500, 250, 125, 62		# steps
BEFORE = 3					# a note that ends in these steps before the row still counts: it takes a step to fall, and the clock may have been read two steps late
FRESH = 30					# steps: the beginning of a kick or a snare
MATTERS = 12					# a note with this cost and more is waited for
NOTHING = 10 / 2047				# softer than that (-46 dB) nobody misses anything
PERIODS = [0, 2048, 1536, 1280, 1024, 768, 640, 512, 384, 320, 256, 192, 160, 128, 96, 80, 64, 48, 40, 32, 24, 20, 16, 12, 10, 8, 6, 5, 4, 3, 2, 1]	# samples between two changes of the envelope, for the rates 0 to 31
MOST = 1 << 14					# steps that are worked out: after 32 s nothing changes any more


# ---- The chip's envelope --------------------------------------------------------------------------------------------

def way(env, change, period, end, steps, out):
	"""Goes on from `env` in jumps of `period` samples until end(env); writes the level of each step behind out. Returns (env, samples left over)."""
	at = 0
	while not end(env) and len(out) < MOST:
		if not period: return env
		at += period
		while at > 64: out.append(env); at -= 64
		env = change(env)
	return env


fall = lambda e: max(e - ((e - 1 >> 8) + 1), 0)


RISES, FALLS, STAYS = 0, 1, 2			# where a key's envelope stands: attack, decay, sustain


@functools.lru_cache(None)
def course(envelope, env=0, stands=RISES):
	"""(levels 0 to 1 in each step, steps that it rises, the step from which on it is in its last part): the last level stays. env, stands: a tied note goes on from there; without them the key goes down."""
	out = []
	if len(envelope) == 1:
		if envelope[0] < 128: return np.array([envelope[0] / 127]), 0, 0
		return *faded(envelope[0], env), 0
	a, d, s, r = envelope
	if stands == RISES:
		if a == 15: env = 2047; out.append(2047)
		else: env = min(way(env, lambda e: e + 32, PERIODS[2 * a + 1], lambda e: e >= 2016, 0, out), 2047)
	rises = len(out)
	if stands < STAYS: env = way(env, fall, PERIODS[2 * d + 16], lambda e: e >> 8 <= s, 0, out)
	last = len(out)
	env = way(env, fall, PERIODS[r], lambda e: e <= 0, 0, out)
	out.append(max(env, 0))
	return np.array(out) / 2047, rises, last


@functools.lru_cache(None)
def faded(gain, env):
	"""The same from the level env (0 to 2047) on with a gain byte."""
	out, rate = [], PERIODS[gain & 31]
	if gain < 128: return np.array([gain / 127]), 0
	mode = gain >> 5 & 3
	change = (lambda e: max(e - 32, 0), fall, lambda e: min(e + 32, 2047), lambda e: min(e + (32 if e < 0x600 else 8), 2047))[mode]
	env = way(env, change, rate, (lambda e: e <= 0) if mode < 2 else (lambda e: e >= 2016), 0, out)
	out.append(env)
	return np.array(out) / 2047, len(out) - 1 if mode > 1 else 0


def held(levels, n):
	"""The first n steps; the last level goes on."""
	return levels[:n] if len(levels) >= n else np.concatenate([levels, np.full(n - len(levels), levels[-1])])


# ---- What a note is worth ----------------------------------------------------------------------------------------------

worth = lambda priority: 15 if priority > 14 else 6 + priority * 8 // 14


def amplitude(note, ticks, base, n, before=None, fine=()):
	"""(amplitude 0 to 1 in each of its n steps, steps that it rises, what the envelope has come to: for a tied note behind it).
	ticks: the step of each tick; base: the tick at which it begins; before: what the note before has come to; fine: [(step since its beginning, register 0 to 7, value)], the changes between the ticks."""
	own = registers(note['envelope'])
	shape = list(own)
	if note.get('tied') and before:
		if before[2] == own: shape = list(before[3])		# (what a change between the ticks has set holds on)
		levels, rises, stays = goes_on(shape, *before[:2])
	else: levels, rises, stays = course(tuple(note['envelope']))
	levels = held(levels, n).copy()
	first = ticks[base]
	for tick, gain in note.get('fades', ()):
		k = ticks[min(base + tick - note['at'], len(ticks) - 1)] - first
		if k < n: levels[k:] = held(faded(gain, int(levels[max(k - 1, 0)] * 2047))[0], n - k)
		shape = [0, shape[1], gain]
	for k, some in itertools.groupby([x for x in fine if 5 <= x[1] <= 7], lambda x: x[0]):		# (its envelope takes another way from here on)
		was = list(shape)
		for _, r, x in some: shape[r - 5] = x & 255
		if shape == was or k >= n or was[0] & 0x80 and shape[0] & 0x80 and shape[:2] == was[:2] or not (was[0] | shape[0]) & 0x80 and shape[2] == was[2]: continue
		on, up, still = goes_on(shape, round(float(levels[max(k - 1, 0)]) * 2047), RISES if k < rises else FALLS if k < stays else STAYS)
		rises, stays, levels[k:] = k + up if up else min(rises, k), k + still, held(on, n - k)
	volume = np.full(n, max(map(abs, note['level'])) / 127)
	for tick, over, left, right in note.get('changes', ()):
		k, j = (ticks[min(base + t - note['at'], len(ticks) - 1)] - first for t in (tick, tick + over))
		if k >= n: break
		goal = max(abs(left), abs(right)) / 127
		if j > k: volume[k:min(j, n)] = np.linspace(volume[k], goal, j - k, endpoint=False)[:n - k]
		volume[min(j, n):] = goal
	now, moves = list(note['level']), [x for x in fine if x[1] < 2]
	for (k, side, x), following in zip(moves, [*moves[1:], (n, 0, 0)]):
		now[side] = x - 256 if x > 127 else x
		volume[k:following[0]] = max(map(abs, now)) / 127
	return levels * volume, rises, (round(float(levels[-1]) * 2047), RISES if n < rises else FALLS if n < stays else STAYS, own, shape)


def registers(envelope):
	"""[register 5, 6, 7] of a note, as its strokes set them."""
	if len(envelope) == 1: return [0, 0, envelope[0]]
	a, d, s, r = envelope
	return [0x80 | d << 4 | a, s << 5 | r, strokes.FALL]


def goes_on(shape, env, stands):
	"""`course` for an envelope that goes on from env with these three registers."""
	if shape[0] & 0x80: return course((shape[0] & 15, shape[0] >> 4 & 7, shape[1] >> 5, shape[1] & 31), env, stands)
	return *faded(shape[2], env), 0


def pitches(note, n, fine):
	"""Its pitch in each of n steps, with the changes between the ticks."""
	out, now = np.full(n, note['pitch']), [note['pitch'] & 255, note['pitch'] >> 8]
	for k, r, x in fine:
		if r in (2, 3): now[r - 2] = x; out[k:] = now[0] | now[1] << 8
	return out


def of(song, made):
	"""(rows of the intro, rows of the round) for a neutral song and its strokes (strokes.of). Each voice is worked out over the intro and two
	rounds, so that a note held over the end counts in the round; each row then takes the dearest moment of its 16 steps and of BEFORE steps
	in front of it, or, if the voice is silent, how long it still is; a note that matters and comes soon counts already."""
	loop, end = song['loop'], song['end']
	again = end - loop
	ticks = strokes.clock(song, end + 2 * again + 1)[0]
	intro, wide = made.intro.length, made.round.length
	total = intro + 2 * wide
	rows = [(16 * r, r, 0) for r in range(-(-intro // ROW))] + [(intro + k * wide + 16 * r, r, 1) for k in (0, 1) for r in range(-(-wide // ROW))]
	out = [np.zeros((-(-intro // ROW), 8), int), np.zeros((-(-wide // ROW), 8), int)]
	moves = collections.defaultdict(list)			# {voice: [(step, register, value)]}: what changes between the ticks, for one round
	for us, v, r, x in sorted(song.get('fine') or (), key=lambda x: x[0]):
		if r < 8 and r != 4: moves[v].append((strokes.LEAD + strokes.nearest(us), r, x))
	for v, track in enumerate(song['tracks']):
		if not track: continue
		cost = np.zeros(total + ROW, int)			# what sounds costs in each step, 0 = silent
		starts, left = [], 0
		notes = [n | {'base': n['at'] + k * again, 'until': None if n['end'] is None else n['end'] + k * again} for k in (0, 1, 2) for n in track if not k or n['at'] >= loop]
		carried = None						# (what the envelope of the note before has come to)
		for n, following in zip(notes, notes[1:] + [None]):
			if n['base'] >= len(ticks): break
			sound = song['sounds'][n['sound']]
			first = ticks[n['base']]
			last = ticks[-1] if n['until'] is None or n['until'] >= len(ticks) else ticks[n['until']]
			if following and following['base'] < len(ticks): last = min(last, ticks[following['base']])
			if last <= first: continue
			begins = ticks[n['at']]
			near = moves[v][bisect.bisect_left(moves[v], (begins,)):bisect.bisect_left(moves[v], (begins + last - first,))]
			near = [(k - begins, r, x) for k, r, x in near]
			level, rises, carried = amplitude(n, ticks, n['base'], last - first, carried, near)
			if not n.get('tied'): left = len(sound['brr']) // 18 * 16 * 64 if 'brr' in sound else 1 << 40		# steps x pitch until a sound without a loop is over; a tied note goes on in it
			if sound['loop'] is None:
				played = np.cumsum(pitches(n, last - first, near))
				level[int(np.searchsorted(played, left)) + 1:] = 0
				left = max(left - int(played[-1]), 0)
			mine = worth(n['priority'])
			base = np.full(len(level), 15 if sound.get('stream') else mine)
			peak = level.max(initial=0)
			unheard = peak < NOTHING and not (following and following.get('tied'))		# (a song may end its notes with one of volume 0: an effect may take such a voice at any time, and it is not waited for)
			if mine < 15:
				base[level < peak * 10 ** -.5] = max(mine - 1, 6)
				base[level < peak * 10 ** -1] = max(mine - 2, 6)
			drum = n['priority'] == 12 and not n.get('tied')
			if drum: base[:FRESH] = np.where(level[:FRESH] > 0, 14, base[:FRESH])
			if not n.get('tied') and rises > 5: base[:rises] = 15
			if unheard: base[:] = 0
			base[(level < NOTHING) & (np.arange(len(level)) >= max(rises, 1))] = 0
			a, b = min(first, len(cost)), min(last, len(cost))
			cost[a:b] = base[:b - a]
			if not n.get('tied') and not unheard: starts.append((first, 15 if sound.get('stream') else 14 if drum else mine))
		starts = [s for s in starts if s[0] < total + 2000]
		at = np.array([s for s, _ in starts])
		for first, r, which in rows:
			last = first + ROW - 1
			sounds = cost[max(first - BEFORE, 0):last + 1].max(initial=0)
			k = int(np.searchsorted(at, first)) if len(at) else 0
			wait = (int(at[k]) if k < len(starts) else 1 << 30) - last
			silent = next((c for c, w in enumerate(SILENT) if wait >= w), 5)
			comes, j = 0, k
			while j < len(starts) and starts[j][0] - last < SILENT[-1]: comes = max(comes, starts[j][1]); j += 1
			mine = max(int(sounds) if sounds else silent, comes if comes >= MATTERS else 0)
			out[which][r, v] = max(out[which][r, v], mine)
	return out[0].tolist(), out[1].tolist()


def pack(rows):
	plain = bytes(row[2 * i] | row[2 * i + 1] << 4 for row in rows for i in range(4))
	return bytes(x ^ before for x, before in zip(plain, bytes(4) + plain))
