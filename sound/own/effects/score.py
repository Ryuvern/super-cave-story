# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Sound effects as SCORES: the bytes that one voice of an effect plays out of the sound memory. The program that reads them: ../driver/score.asm.

A score is read every 2 ms (a step). An order is one byte, what << 5 | n, then its values. n = steps until the next order (0 = at once, at most 30, for more a WAIT follows).

	00		END: the voice goes back to the song
	0  n		WAIT
	1f lo hi	LOOP: go on so many bytes further back (two bytes, counted from the order itself)
	1  v		LEVEL: GAIN = v (0 to 127, or a mode of the chip's GAIN: $9f falls to nothing in 2 ms), and it stands still
	2  lo hi	SLOPE: from the next step on the level moves by so much in every step (signed, 1/256)
	3  lo hi	PITCH: the pitch register, and it stands still
	4  lo hi	BEND: from the next step on the pitch moves by so much in every step (signed)
	5  s		SAMPLE: number in the chip's list; the voice goes over to it when its round ends. $e0 + n: the chip's noise with the clock n in place of a sample
	6		BEGIN: the voice begins anew with what is set
	7  v lo hi	LEVEL and PITCH together

	data, wanted = pack(voice, number, volume)	a voice as plain facts (forms/form_steps.py) becomes bytes; wanted: what must be heard in each step
	play(data)					what the chip does with them, step by step
	check(data, wanted)				stops if that is not what was wanted

pack() looks for the fewest bytes: levels and pitches go in straight lines, as long as none is further beside the facts than DB and CENTS."""
import math
WAIT, LEVEL, SLOPE, PITCH, BEND, SAMPLE, BEGIN, BOTH = range(8)
LOOP, FALL, NOISE = 0x1f, 0x9f, 0xe0
STEP_US = 2000
DB, CENTS = 0.5, 5				# how far a line may be beside the facts
FULL = 255 * 64 / 256				# the volume register of a voice at full volume in the middle


def course(v):
	"""The facts of one voice worked out for each of its ticks: [(sample or None = the chip's noise, pitch, loudness: 1 = both volume registers at FULL and GAIN at 127, begins)]."""
	notes, points = {n['at']: n for n in v['notes']}, {}
	for t, over, x in v['volume']: points.setdefault(t, []).append((over, x))
	out, pitch, volume, slide, now = [], 0, 0., None, None
	for t in range(v['end']):
		if t in notes:
			now = notes[t]
			if 'glide' not in now: pitch = now['pitch']
		g = now.get('glide')
		if g: pitch = min(pitch + g, now['pitch']) if g > 0 else max(pitch + g, now['pitch'])
		for over, x in points.get(t, ()):
			if over: slide = (volume, x, over, 0)
			else: volume, slide = float(x), None
		if slide:
			a, b, over, k = slide
			k += 1
			volume = a + (b - a) * k / over
			slide = (a, b, over, k) if k < over else None
		out.append((now['sound'], pitch, now['gain'] * volume / 127 / 255, t in notes and not now.get('tied')))
	return out


def steps(v):
	"""The same in steps of 2 ms, whatever the voice's own tick is; between two ticks of more than 2 ms level and pitch go in a line."""
	c, per = course(v), v['tick_us'] / STEP_US
	out = []
	for k in range(math.ceil(len(c) * per)):
		t = k / per
		i = min(int(t + 1e-9), len(c) - 1)
		part = t - i
		a, b = c[i], c[min(i + 1, len(c) - 1)]
		line = per > 1 and not b[3] and part > 0 and a[0] == b[0]
		small = line and .5 < (a[2] + 1e-9) / (b[2] + 1e-9) < 2
		out.append((a[0], a[1] + (b[1] - a[1]) * part if line and a[1] and abs(b[1] / a[1] - 1) < .06 else a[1], a[2] + (b[2] - a[2]) * part if small else a[2], a[3] and (k == 0 or int((k - 1) / per + 1e-9) != i)))
	return out


def volume_of(*voices):
	"""The volume register that is just loud enough for all of these voices, 1 to 127."""
	return min(127, max(1, math.ceil(max(x[2] for v in voices for x in course(v)) * FULL)))


def lines(want, near, whole, set_, move, anew=()):
	"""The cheapest row of [(step, 'set', value) | (step, 'move', slope)] that stays in near[k] = (least, most) in every step. `whole`: 1 / the smallest slope. set_, move: bytes of the two orders.
	`anew`: steps in which the value must be said."""
	n = len(want)
	best = [None] * (n + 1)			# (bytes, what the value is in this step if nobody says anything, does it move, where it came from, orders)
	best[0] = (0, None, False, None, ())
	def reach(i, value):
		"""How far a line from `value` in step i can go, and with which slope."""
		low, high = -1e9, 1e9
		for k in range(i + 1, n):
			if k in anew: break
			low, high = max(low, (near[k][0] - value) / (k - i)), min(high, (near[k][1] - value) / (k - i))
			s = 0 if low <= 0 <= high else round((low + high) / 2 * whole) / whole
			if not low <= s <= high: break
			yield k + 1, s
	for i in range(n):
		cost, have, moves, _, _ = best[i]
		starts = {x: (set_, ((i, 'set', x),)) for x in {max(0, round(want[i])), math.ceil(near[i][0]), math.floor(near[i][1])} if near[i][0] <= x <= near[i][1] or x == max(0, round(want[i]))}
		if have is not None and i not in anew and near[i][0] <= have <= near[i][1]: starts[have] = 0, ()
		for x, (dear, orders) in starts.items():
			for end, s in [(i + 1, 0), *reach(i, x)]:
				say = s != 0 or moves and not orders		# a slope that ends must be stopped, if no new value does that
				c = cost + dear + move * say
				if best[end] is None or c < best[end][0]: best[end] = (c, x + s * (end - i), s != 0, i, orders + (((i, 'move', s),) if say else ()))
	out, k = [], n
	while k: out.append(best[k][4]); k = best[k][3]
	return [o for orders in reversed(out) for o in orders]


def pack(v, number, volume=None, back=()):
	"""(bytes, what is wanted in every step). number(name): the sample's number as it shall stand in the score. volume: the voice's volume register, by default volume_of(v)."""
	c, volume = steps(v), volume or volume_of(v)
	level = [min(x[2] * FULL * 127 / volume, 127) for x in c]
	of = lambda x: NOISE | round(x[1]) if x[0] is None else number(v['sounds'][x[0]])
	tol = 10 ** (DB / 20)
	near = [(max(0, min(x / tol, x - .75)), min(127, max(x * tol, x + .75))) for x in level]
	loop = None if v.get('loop') is None else round(v['loop'] * v['tick_us'] / STEP_US)
	plans = lines(level, near, 256, 2, 3, {k for k, x in enumerate(c) if x[3]} | {*back})
	bend = 2 ** (CENTS / 1200)
	pitch, near = [x[1] for x in c], [(min(x[1] / bend, x[1] - 1), min(16383, max(x[1] * bend, x[1] + 1))) if x[0] is not None else (0, 16383) for x in c]		# (noise has no pitch)
	tune = lines(pitch, near, 1, 3, 3, back) if any(x[0] is not None for x in c) else []
	at, sound = {}, None
	def add(k, *o): at.setdefault(k, []).append(o)
	for k, x in enumerate(c):
		if of(x) != sound: sound = of(x); add(k, SAMPLE, sound)
	for k, what, x in plans: add(k, LEVEL if what == 'set' else SLOPE, x)
	for k, what, x in tune: add(k, PITCH if what == 'set' else BEND, x)
	for k, x in enumerate(c):
		if not x[3]: continue
		add(k, BEGIN)
		if k and level[k - 1] > 2:			# what sounds falls to nothing in the step before
			at[k - 1] = [o for o in at.get(k - 1, []) if o[0] not in (LEVEL, SLOPE)] + [(LEVEL, FALL)]
	out, places, order = bytearray(), {}, [SAMPLE, LEVEL, BOTH, SLOPE, PITCH, BEND, BEGIN]
	times = sorted(at)
	if loop is not None and loop not in times: times = sorted(times + [loop]); at[loop] = []
	for t, following in zip(times, times[1:] + [len(c)]):
		mine = at[t]
		kinds = {o[0]: o for o in mine}
		if LEVEL in kinds and PITCH in kinds: mine = [o for o in mine if o[0] not in (LEVEL, PITCH)] + [(BOTH, kinds[LEVEL][1], kinds[PITCH][1])]
		mine.sort(key=lambda o: order.index(o[0]))
		places[t] = len(out)
		rest = following - t
		for i, o in enumerate(mine):
			n = min(rest, 30) if i == len(mine) - 1 else 0
			rest -= n
			values = [int(o[1])] if o[0] in (LEVEL, SAMPLE) else [] if o[0] == BEGIN else [int(o[1]), *int(o[2]).to_bytes(2, 'little')] if o[0] == BOTH else list(round(o[1] * (256 if o[0] == SLOPE else 1)).to_bytes(2, 'little', signed=True))
			out += bytes([o[0] << 5 | n, *values])
		while rest > 0: n = min(rest, 30); out.append(n); rest -= n
	if loop is None: out.append(0)
	else: out += bytes([LOOP, *(len(out) - places[loop]).to_bytes(2, 'little')])
	want = list(zip([of(x) for x in c], level, pitch, [x[3] for x in c]))
	if loop and not back:			# where it goes on after its end, level and pitch can be other ones than at the end: then both are said there
		try: check(play(out, len(c) + len(c) - loop)[len(c):], want[loop:])
		except AssertionError: return pack(v, number, volume, (loop,))
	return bytes(out), want


def play(data, most=100000):
	"""What the chip must do with a score: [(sample, GAIN, pitch, begins)] for every step."""
	at, wait, level, slope, pitch, bend, sample, out = 0, 0, 0, 0, 0, 0, 0, []
	while len(out) < most:
		level = (level + slope) & 0xffff
		pitch = (pitch + bend) & 0xffff
		begins = False
		if wait: wait -= 1
		while not wait:
			o = data[at]
			if o == 0: return out
			if o == LOOP: at -= data[at + 1] | data[at + 2] << 8; continue
			what, wait = o >> 5, o & 31
			at += 1
			def two(signed=False):
				nonlocal at
				at += 2
				return int.from_bytes(data[at - 2:at], 'little', signed=signed)
			if what in (LEVEL, BOTH): level, slope = data[at] << 8, 0; at += 1
			if what in (PITCH, BOTH): pitch, bend = two(), 0
			if what == SLOPE: slope = two(True)
			if what == BEND: bend = two(True)
			if what == SAMPLE: sample = data[at]; at += 1
			if what == BEGIN: begins = True
		out.append((sample, level >> 8, pitch, begins))
	return out


def check(data, want, endless=False):
	"""Stops if a score is not what was wanted; returns (most dB beside for levels over 12 of 127, most cents). data: also what `play` made of it."""
	got = data if isinstance(data, list) else play(data, len(want))
	assert len(got) == len(want) > 0, (len(got), len(want))
	assert isinstance(data, list) or (len(play(data, 3 * len(want) + 600)) > 3 * len(want)) == endless, 'it has no end' if not endless else 'it has an end'
	db = cents = 0.
	for k, ((s, level, pitch, begins), (s0, level0, pitch0, begins0)) in enumerate(zip(got, want)):
		assert (s, begins) == (s0, begins0), f'step {k}: {s, begins} for {s0, begins0}'
		if level != FALL:
			assert level < 128 and (abs(level - level0) < 2.2 or abs(20 * math.log10(max(level, .1) / level0)) < 1.2), f'step {k}: level {level} for {level0:.1f}'
			if level0 > 12: db = max(db, abs(20 * math.log10(max(level, .1) / level0)))
		if s >= NOISE: continue
		assert pitch < 0x4000 and (abs(pitch - pitch0) < 3 or abs(1200 * math.log2(pitch / pitch0)) < 12), f'step {k}: pitch {pitch} for {pitch0}'
		if pitch0 > 200: cents = max(cents, abs(1200 * math.log2(pitch / pitch0)))
	return db, cents
