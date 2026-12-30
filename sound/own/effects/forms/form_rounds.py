# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Forms whose sounds are rounds of their own: a cycle with the original's rounding, a stretch of the original with its pitch and its fall taken out, or the shared noise; one voice, one or more after the other.

	make(number, maker, how)	a Form (form_steps.py); maker: the name of one of the functions below, how: its settings and `turns`

	Note(sample, pitch, level, start=True)		pitch: register for each tick, level: amplitude for each tick (1 = 128 of the original with a full sample)
	build(number, notes, tick)			fits short orders to the curves and plays them

A piece may run into another sample: the chip takes the round of the sample that is set when the piece ends."""
import ctypes, functools
from dataclasses import dataclass
import numpy as np
import form_base, form_steps
from form_base import C, Settings, band, convert, effects, native, original, picture, pixtone, play, recipes, sources
from form_steps import Form as Made
RATE = 32000
NOISE = pixtone.NOISE_WAVE
TURNS = 0			# how often build() corrects the level by what is heard


# ---- What the original does ------------------------------------------------------------------------------------------

@functools.lru_cache(None)
def parts(n): return convert.played_parts(n, effects()[n])


def factor(p): return pixtone.pitch_factor(p)


def loud(p): return pixtone.envelope_factor(p) * pixtone.volume_factor(p) * p.main.level / 128		# amplitude of a part, 1 = 128, for every sample


def per_tick(curve, tick, square=False, ticks=None):
	"""The mean of a curve (one value for each sample of the original) over each tick of so many ms; square: the root of the mean square, for
	loudness."""
	k = pixtone.RATE * tick / 1000
	n = ticks or max(1, int(np.ceil(len(curve) / k - .25)))
	e = np.minimum((np.arange(n + 1) * k).round().astype(int), len(curve))
	c = np.concatenate([[0], np.cumsum(curve ** 2 if square else curve)])
	out = np.diff(c[e]) / np.maximum(np.diff(e), 1)
	return np.sqrt(np.maximum(out, 0)) if square else out


@dataclass
class Sample:
	"""A sample as the chip has it, and how loud its round is."""
	name: str
	brr: str
	loop: int			# byte, None = none
	size: int			# samples
	rms: float			# of the round (what level 1 becomes)
	shared: bool = False


def encode(name, data, loop=0, shared=False):
	"""Best of a few turns of the round would be possible; the coder of music/ is used as it is. A round begins without a filter if it is entered from elsewhere."""
	data = np.asarray(data, float)
	made, _ = native.brr_encode(np.ascontiguousarray(data), loop)
	part = data[loop or 0:]
	return Sample(name, made.hex(), None if loop is None else loop // 16 * 9, len(data), float(np.sqrt((part ** 2).mean())), shared)


def lift(data, limit):
	if limit: data = sources.compensate(data, limit)
	if EXTRA: f = np.fft.rfftfreq(len(data)); data = np.fft.irfft(np.fft.rfft(data) * 10 ** (EXTRA * (f / .5) ** 2 / 20), len(data))
	return data


def peak(data, top=.96):
	s = top / np.abs(data).max()
	return data * s


def tone_table(p, typical):
	"""One cycle in 256 steps with the original's rounding at the loudness `typical` (0 to 1, envelope x tremolo)."""
	t = np.trunc(pixtone.WAVE_TABLE[p.main.wave] * p.main.level / 64)
	return np.trunc(t * typical) / 128


def cycle(p, size, typical, limit=12, name='own', phase=0):
	"""One cycle in `size` samples as the original's 22,050 samples a second take them out of the staircase. phase: 0 to 255, where in the cycle
	the round begins."""
	k = 65536 // size * size
	at = np.arange(k) / k * 256
	fine = tone_table(p, typical)[(at + p.main.offset + phase).astype(int) & 255]
	data = sources.resample_loop(fine, size)
	return encode(name, peak(lift(data - data.mean(), limit)))


def piece_of(n, pitch, level, tick, begin, size, loop=None, which=None, fade=0, limit=12):
	"""`size` samples of the original from second `begin` on, as the pitch register curve `pitch` (per tick from `begin` on) plays them, divided by `level`.
	loop: sample where the round starts, the round's end is blended into what is before the round over `fade` samples."""
	x = np.pad(source_sound(n, which), (0, 6400))
	steps = int(RATE * tick / 1000)
	speed = np.repeat(np.asarray(pitch, float) / 4096, steps)
	speed = np.concatenate([speed, np.full(max(0, int(size / speed[-1]) + 4000), speed[-1])])
	place = np.concatenate([[0], np.cumsum(speed)])
	when = np.interp(np.arange(size + 64), place, np.arange(len(place)))
	low = speed[:int(when[size - 1]) + 1].min()
	if low < 1: x = band(x, 0, 16000 * low)
	data = np.interp(when + begin * RATE, np.arange(len(x)), x)
	lv = np.interp(when, np.arange(len(level)) * steps + steps / 2, level)
	data = data / np.maximum(lv, np.max(level) * .03)
	data = lift(np.concatenate([data, np.zeros(-len(data) % 16)]), limit)[:size]
	if loop is not None and fade:
		before = data[loop - fade:loop] if loop >= fade else np.pad(data[:loop], (fade - loop, 0))
		r = np.linspace(0, 1, fade, endpoint=False)
		data[-fade:] = data[-fade:] * np.sqrt(1 - r) + before * np.sqrt(r) if fade > 48 else data[-fade:] * (1 - r) + before * r
	return data


@functools.lru_cache(None)
def table(size, limit=12):
	"""The original's noise table, `size` samples for its 256 steps: the shared noises."""
	data = sources.normalise(sources.compensate(np.repeat(pixtone.WAVE_TABLE[NOISE] / 64, size // 256), limit))[0]
	return encode(f'noise{size}', data, shared=True)


@dataclass
class Note:
	"""A stretch on one sample with its curves of pitch and loudness, a value for each tick. start = False: it goes on in the note before."""
	sample: Sample
	pitch: np.ndarray
	level: np.ndarray		# wanted amplitude (root mean square of the sound) per tick, or None with noise speed in pitch
	start: bool = True
	noise: bool = False


def segments(t, y, w, worth, base, pitch):
	"""Cheapest way through a curve in holds and slopes: [(a, b, kind)] (forms.c)."""
	n = len(t); f = lambda v: np.ascontiguousarray(v, np.float64)
	t, y, w = f(t), f(y), f(w)
	cut, kind = (ctypes.c_int * (n + 1))(), (ctypes.c_int * (n + 1))()
	p = lambda v: v.ctypes.data_as(ctypes.POINTER(ctypes.c_double))
	k = C.cheapest(n, p(t), p(y), p(w), ctypes.c_double(worth), ctypes.c_double(base), pitch, cut, kind)
	out, b = [], n
	for i in range(k): out.append((cut[i], b, 'slope' if kind[i] else 'hold')); b = cut[i]
	return out[::-1]


def fit_pitch(target, weight, worth):
	"""[(tick, register, glide per tick or 0)] and the curve that comes out. worth: bytes that a mean square error of 100 cents over the whole effect is worth."""
	t = np.log2(np.maximum(target, 1)) * 12
	w = weight / weight.sum()
	n = len(t)
	out, curve, now = [], np.zeros(n), None
	for a, b, kind in segments(t, target, w, worth, 0, 1):
		if kind == 'hold':
			m = w[a:b].sum()
			now = int(round(2 ** ((w[a:b] * t[a:b]).sum() / m / 12))) if m > 0 else int(round(target[a]))
			now = min(max(now, 1), 0x3fff)
			if out and out[-1][3] == now: curve[a:b] = now; continue
			out.append((a, now, 0, now)); curve[a:b] = now
		else:
			goal = int(round(target[b - 1])); speed = int(round((goal - now) / (b - a)))
			if speed == 0: curve[a:b] = now; continue
			speed = max(-255, min(255, speed))
			path = now + speed * np.arange(1, b - a + 1)
			path = np.minimum(path, goal) if speed > 0 else np.maximum(path, goal)
			out.append((a, goal, speed, int(path[-1]))); curve[a:b] = path
			now = int(path[-1])
	return [(a, g, s) for a, g, s, _ in out], curve


def fit_volume(target, worth):
	"""[[tick, over, volume]] for a target of 0 to 255 per tick. worth: bytes that a mean square error of 1 dB is worth."""
	target = np.clip(np.asarray(target, float), 0, 255)
	top = target.max()
	db = lambda v: 20 * np.log10(np.maximum(v, 0) + top * .02)
	w = np.maximum(target, top * .02) ** .6; w = w / w.sum()
	t = db(target); n = len(t)
	segs = segments(t, target, w, worth, top * .02, 0)
	values = [float(target[a:b].mean()) if k == 'hold' else float(target[b - 1]) for a, b, k in segs]
	def run(vs):
		c, now = np.zeros(n), 0.0
		for (a, b, k), v in zip(segs, vs):
			c[a:b] = v if k == 'hold' else np.linspace(now, v, b - a + 1)[1:]
			now = v
		return c
	error = lambda vs: float((w * (db(np.floor(run(vs) / 4) * 4 + 2 * (np.array(run(vs)) > 0)) - t) ** 2).sum())
	values = [min(255, max(0, round(v))) for v in values]
	best = error(values)
	for step in ((8, 3) if len(values) < 40 else (3,)):
		for i in range(len(values)):
			for d in (-step, step):
				while True:
					v = values[i] + d
					if not 0 <= v <= 255: break
					e = error(values[:i] + [v] + values[i + 1:])
					if e >= best - 1e-9: break
					values[i], best = v, e
	out, now = [], None
	for (a, b, k), v in zip(segs, values):
		if v == now and k == 'hold' or k == 'slope' and v == now: continue
		out.append([a, 0 if k == 'hold' else b - a, int(v)]); now = v
	return out, run(values)


def source_sound(n, which=None):
	"""The original's parts `which` together at 32,000 Hz."""
	if which is None or n in recipes.STREAM_SPEEDS: return original(n)
	return convert.original_sound(n, [effects()[n][i] for i in which])


def course(e, ticks):
	"""(sound, pitch, gain, volume 0-255, starts, tied change) per tick."""
	out, notes, volumes = [], {n['at']: n for n in e['notes']}, {}
	for t, over, v in e['volume']: volumes.setdefault(t, []).append((over, v))
	pitch, volume, slide, now, glide = None, 0, None, None, 0
	for t in range(ticks):
		at = t % e['end'] if e['loop'] is not None else t
		if at >= e['end']: break
		starts = False
		if at in notes:
			now = notes[at]
			starts, glide = not now.get('tied') and (t == at or at > 0), now.get('glide', 0)
			if not glide: pitch = now['pitch']
		if glide: pitch = min(pitch + glide, now['pitch']) if glide > 0 else max(pitch + glide, now['pitch'])
		for over, v in volumes.get(at, []):
			if over: slide = [t, over, volume, v]
			else: volume, slide = v, None
		if slide:
			first, over, a, b = slide
			volume = a + (b - a) * (t - first + 1) / over
			if t - first + 1 == over: slide, volume = None, b
		out.append((now['sound'], pitch, now['gain'], volume, starts))
	return out


def sheet_of(e, samples, seconds):
	"""A voice as a sheet that form_base.play can play: what changes from tick to tick, over so many seconds (an endless effect goes round until
	then)."""
	tick = e['tick_us'] / 1000
	steps, before = [], {}
	c = course(e, int(seconds * 1000 / tick) + 1)
	for t, (sound, pitch, gain, volume, starts) in enumerate(c):
		want = dict(gain=gain, volume=int(volume * 64) >> 8)
		if sound is None: want['noise'] = pitch
		else: want |= dict(noise=None, wave=e['sounds'][sound], pitch=pitch)
		new = {k: v for k, v in want.items() if before.get(k, 'x') != v}
		if starts: new['on'] = 1
		before |= want
		if new: steps.append([round(t * tick, 3), new])
	if e['loop'] is None: steps.append([round(len(c) * tick, 3), {'off': 1}])
	return {'waves': {s.name: {'brr': s.brr, 'loop': s.loop} for s in samples}, 'steps': steps}


def build(n, notes, tick, worth_pitch=20, worth_volume=6, loop=False, turns=None, tail=.02):
	"""Fits orders to the notes, plays them, and sets the level right by what is heard (loudness over time of ours against the original), `turns` times."""
	x, turns = original(n), TURNS if turns is None else turns
	seconds = len(x) / RATE
	levels = [np.asarray(m.level, float) for m in notes]
	total = max(l.max() for l in levels)
	if not loop:			# an effect ends when it stays under `tail` of its peak
		at = [i for i, l in enumerate(levels) if (l > total * tail).any()][-1]
		notes = notes[:at + 1]; levels = levels[:at + 1]
		stop = np.nonzero(levels[-1] > total * tail)[0][-1] + 1
		levels[-1] = levels[-1][:stop]
	bend = [np.ones(len(l)) for l in levels]
	for turn in range(turns + 1):
		sounds, facts_notes, volume, samples, now = [], [], [], [], 0
		for m, l, d in zip(notes, levels, bend):
			ticks = len(l)
			l = l * d
			wanted = l / (m.sample.rms if m.sample else 1)
			most = wanted.max()
			gain = int(min(127, max(1, np.ceil(most * 127 * 1.0))))
			vol, _ = fit_volume(wanted / (gain / 127) * 63 / 64 * 256 + 1.5, worth_volume)
			if m.sample is not None and m.sample not in samples: samples.append(m.sample)
			index = None if m.sample is None else samples.index(m.sample)
			w = np.maximum(l, l.max() * .05) ** .5
			if m.noise: fitted = [(a, int(v), 0) for a, v in enumerate(m.pitch[:ticks]) if a == 0 or v != m.pitch[a - 1]]
			else: fitted, _ = fit_pitch(np.clip(m.pitch[:ticks], 1, 0x3fff), w, worth_pitch)
			for i, (a, p, s) in enumerate(fitted):
				one = dict(at=now + a, sound=index, pitch=p, gain=gain)
				if s: one['glide'] = s
				if i or not m.start: one['tied'] = True
				if not i and not m.start and facts_notes and not m.noise and samples[facts_notes[-1]['sound']].name != m.sample.name:
					early = now - 1			# the chip looks for the next round when the piece ends: its sample must be named before
					last = max((f for f in facts_notes if f['at'] <= early), key=lambda f: f['at'])
					if last['at'] == early: last['sound'] = index
					else: facts_notes.append(dict(last, at=early, sound=index, tied=True)); facts_notes[-1].pop('glide', None)
				facts_notes.append(one)
			volume += [[now + a, o, v] for a, o, v in vol]
			now += ticks
		e = dict(tick_us=int(tick * 1000), end=now, loop=0 if loop else None, sounds=[s.name for s in samples], notes=facts_notes, volume=volume)
		if turn == turns: return Made([e], {s.name: {'brr': s.brr, 'round': s.name if s.loop is not None else None, 'loop': s.loop or 0} for s in samples})
		sound = form_base.cut(play(sheet_of(e, samples, seconds + (.1 if loop else 0)), seconds + .1), n)
		# the loudness over time, in ticks of at least 4 ms, brought nearer
		a, b = picture(x).sum(1), picture(np.pad(sound, (0, max(0, len(x) - len(sound))))).sum(1)
		width = 9 if tick < 8 else 13
		k = np.ones(width) / width
		a, b = (np.convolve(np.pad(v, width // 2, 'edge'), k, 'valid') for v in (a, b))
		m = min(len(a), len(b)); q = np.where(a[:m] > a.max() * .05, a[:m] / np.maximum(b[:m], 1e-6), 1)
		q = np.clip(q, .7, 1.4) ** 1.6
		if loop: q[:] = (a[:m].mean() / b[:m].mean()) ** 1.6
		spot = 0
		for d in bend:
			t = np.minimum(((spot + np.arange(len(d)) + .5) * tick / 2).astype(int), m - 1)
			d *= q[t]; spot += len(d)


# ---- The makers ------------------------------------------------------------------------------------------------------

def base(p): return pixtone.WAVE_TABLE[p.main.wave] / 64


def held(parts):
	"""How much quieter the original is, in every sample, because it cuts off at 8 bits (door and quake are louder than that at first)."""
	total = np.zeros(max(p.samples for p in parts))
	for p in parts: total[:p.samples] += pixtone.WAVE_TABLE[p.main.wave][pixtone.truncate(np.cumsum(np.concatenate([[float(p.main.offset)], 256.0 * p.main.cycles / p.samples * factor(p)[:-1]]))) & 255] / 64 * loud(p)
	if np.abs(total).max() <= 1: return np.ones(len(total))
	k = np.ones(221) / 221
	power = lambda v: np.convolve(np.pad(v ** 2, 110, 'edge'), k, 'valid')
	return np.sqrt((power(np.clip(total, -1, 1)) + 1e-9) / (power(total) + 1e-9))


def rms_curve(p, tick, ticks=None, alone=True): return per_tick(loud(p) * (held([p]) if alone else 1), tick, True, ticks) * np.sqrt((base(p) ** 2).mean())


def pitch_curve(p, tick, per_cycle, ticks=None): return per_tick(factor(p), tick, False, ticks) * p.hertz * per_cycle / RATE * 4096


def tone(n, size=32, tick=2, limit=12, wp=20, wv=6):
	"""An effect of one tone, on a round of one cycle of its wave without the original's rounding."""
	p = parts(n)[0]
	level = rms_curve(p, tick)
	data = lift(sources.resample_loop(base(p)[np.arange(size * 64) * 256 // (size * 64)], size), limit)
	s = encode(f'{pixtone.WAVES[p.main.wave].split()[0]}{size}', sources.normalise(data)[0], shared=True)
	return build(n, [Note(s, pitch_curve(p, tick, size, len(level)), level)], tick, wp, wv)


def noise(n, size=1024, tick=2, wp=20, wv=6):
	"""An effect of one noise, on the shared noise table."""
	p = parts(n)[0]
	level = rms_curve(p, tick)
	return build(n, [Note(table(size), pitch_curve(p, tick, size, len(level)), level)], tick, wp, wv)


def all_levels(n, which, tick, ticks=None):
	"""How loud some parts of effect n are together, for each tick: the root of the sum of their squares, less what the original cuts off at 8
	bits (`held`)."""
	some = [parts(n)[i] for i in which]
	ticks = ticks or max(len(rms_curve(p, tick)) for p in some)
	total = np.zeros(ticks)
	for p in some:
		c = rms_curve(p, tick, alone=False)[:ticks]; total[:len(c)] += c ** 2
	h = per_tick(held(some), tick)
	return np.sqrt(total) * np.concatenate([h, np.ones(ticks)])[:ticks]


def lead_factor(p, tick, ticks):
	f = per_tick(factor(p), tick)
	return np.concatenate([f, np.full(max(0, ticks - len(f)), f[-1])])[:ticks]


def piece(n, size=256, turns=4, begin=0.0, tick=2, fade=32, limit=12, wp=20, wv=6, roll=0):
	"""A round of `size` samples taken from the original itself, as long as `turns` cycles (for noise: steps) of its first part, whose pitch it follows."""
	p = parts(n)[0]
	level = all_levels(n, range(len(parts(n))), tick)
	f = lead_factor(p, tick, len(level))
	hertz = p.hertz * (256 if p.main.wave == NOISE else 1)
	pitch = np.minimum(f * hertz * size / turns / RATE * 4096, 0x3fff)
	b = int(begin * 1000 / tick)
	data = piece_of(n, pitch[b:], level[b:], tick, b * tick / 1000, size, 0, None, fade, limit)
	if roll: data = np.roll(data, -int(roll * size / turns))		# begins `roll` cycles or steps further on
	return build(n, [Note(encode(f'own{n}', peak(data - data.mean())), pitch, level)], tick, wp, wv)


def flagged(text):
	b = bytearray(bytes.fromhex(text)); b[-9] |= 3
	return b.hex()


def propeller(n, lead, rate, ms, begin, tick=2, wp=20, wv=6, limit=12, fade=48):
	"""58 comes again every 90.7 ms for ever. Its round is `ms` of the original from second `begin` on, with the pitch of the part `lead` taken out, which
	it follows then."""
	ticks = int(round(parts(n)[0].seconds * 1000 / tick))
	level = all_levels(n, (0, 1), tick, ticks)
	own = all_levels(n, range(len(parts(n))), tick)
	b = int(begin * 1000 / tick)
	size = max(16, int(round(ms * rate / 16000)) * 16)
	f = lead_factor(parts(n)[lead], tick, len(own)); reference = np.average(f[b:b + max(1, int(ms / tick))])
	pitch = rate / RATE * 4096 * f / reference
	# The end is blended into what comes before the beginning, so the round has no edge
	k = max(0, b - int(np.ceil(fade / rate * 1000 / tick)))
	lead_in = int((pitch[k:b].sum()) / 4096 * RATE * tick / 1000)
	long = piece_of(n, pitch[k:], own[k:], tick, k * tick / 1000, lead_in + size + fade, None, None, 0, limit)
	data = long[lead_in:lead_in + size].copy(); before = long[lead_in - fade:lead_in]
	r = np.sqrt(np.linspace(0, 1, fade, endpoint=False)); data[-fade:] = data[-fade:] * r[::-1] + before * r
	return build(n, [Note(encode('own58', peak(data - data.mean())), pitch[:ticks], level)], tick, wp, wv, loop=True)


def stream(n, seconds=.1, rate=12000, pattern=1.5, begin=.25, tick=8, lead=0, wp=40, wv=3, limit=18, depth=.5, base=40, turn=.38, roll=True, loud=1.):
	"""40 and 41: endless noise, a round of the original. The pitch jumps as the original's does (depth: how far, 1 = as far), and goes on for ever after `pattern`
	seconds. By then the round stands `turn` of itself further on, so that the whole does not come back. loud: the ear weighs the bands otherwise than the sum does. base 40: one round for both, the Core 2.32 times faster."""
	src = original(base)
	size = int(round(seconds * rate / 16)) * 16
	k = int(begin * RATE); need = int(size / rate * 1.5 * RATE) + 64
	part = src[k:k + need]
	short = np.fft.irfft(np.fft.rfft(part)[:size * 3 // 4 + 1], size * 3 // 2) * (size * 3 // 2) / len(part)
	f = np.sin(np.linspace(0, np.pi / 2, size // 2, endpoint=False))
	data = short[:size].copy(); data[:size // 2] = data[:size // 2] * f + short[size:size + size // 2] * f[::-1]
	if roll:			# it begins where it is as loud as the original's beginning, which is about its middle loudness
		b = int(.012 * rate); p = np.convolve(np.concatenate([data, data[:b]]) ** 2, np.ones(b) / b, 'valid')[:size]
		q = np.convolve(np.concatenate([data, data[:b // 3]]) ** 2, np.ones(b // 3) / (b // 3), 'valid')[:size]
		m = (data ** 2).mean(); data = np.roll(data, -int((np.abs(np.log(p / m)) + np.abs(np.log(q / m))).argmin()))
	s = encode(f'stream{base}', peak(lift(data - data.mean(), limit)))
	ticks = int(pattern * 1000 / tick)
	p = parts(n)[lead]
	pitch = per_tick(factor(p), tick)[:ticks] ** depth
	pitch = pitch / np.exp(np.log(pitch).mean()) * rate / RATE * 4096 * (1 if n == base else 2.32)
	level = np.full(ticks, np.sqrt((original(n) ** 2).mean()) * loud)
	for _ in range(4):
		made = build(n, [Note(s, pitch, level)], tick, wp, wv, loop=True, turns=0)
		rounds_ = sum(c[1] for c in course(made.voices[0], ticks)) / 4096 * RATE * tick / 1000 / size
		want = np.round(rounds_ - turn) + turn
		if abs(rounds_ - want) < .03: break
		pitch = pitch * want / rounds_
	return unbroken(build(n, [Note(s, pitch, level)], tick, wp, wv, loop=True))


def unbroken(made):
	"""An endless form that goes on after its end without a new start: its key goes down once. With a start in the loop the round begins anew too, and the whole is the same again and again."""
	e = made.voices[0]
	_, pitch, _, volume, _ = form_steps.course(e, 1)[0]
	e['notes'].append({k: x for k, x in e['notes'][0].items() if k != 'glide'} | dict(at=e['end'], pitch=pitch, tied=True)); e['volume'].append([e['end'], 0, volume])
	e['end'] += 1; e['loop'] = 1			# (the first tick once more, and on with the second one)
	return made


def blend(n, which, lead, rate, steps, tick=2, coarse=True, fresh=False, window=(0, 1), limit=12, name='own', seconds=None):
	"""Several parts in one round, computed (sfx/sources.py mix) and not cut from the original: (sample, pitch per tick)."""
	with Settings(tick, limit, 1, coarse):
		s = sources.mix(parts(n), which, lead, rate, steps=steps, fresh=fresh, window=window, seconds=seconds)
	x = EXTRA; data = s.data if not x else peak(lift(s.data, 0))
	return encode(name, data), s.pitch


def blend_then_table(n=12, steps=64, rate=16000, lead=1, tail_size=1024, tail_part=0, until=None, tick=2, coarse=True, window=(0, 1), wp=20, wv=6, limit=12, tied=True):
	"""All parts together in one round as long as the leading part lasts, then the noise that is left over, on the original's table."""
	p, q = parts(n)[tail_part], parts(n)[lead]
	level = all_levels(n, range(len(parts(n))), tick)
	s, pitch = blend(n, list(range(len(parts(n)))), lead, rate, steps, tick, coarse, False, window, limit, f'own{n}')
	h = int(round((until or q.seconds * 1000) / tick))
	f = lead_factor(q, tick, h)
	tail = pitch_curve(p, tick, tail_size, len(level))
	return build(n, [Note(s, pitch[:h], level[:h]), Note(table(tail_size), tail[h:], level[h:], start=not tied)], tick, wp, wv)


def two_tones(n, at=60, q1=.8, q2=.3, size=32, tick=2, part=0, wp=20, wv=6, limit=12, tied=True):
	"""One tone whose round has the rounding of the loud time first, and from `at` ms on that of the quiet time. The chip changes at the end of a round, so in phase."""
	p = parts(n)[part]
	level, pitch = rms_curve(p, tick), pitch_curve(p, tick, size)
	h = int(at / tick); l = loud(p) / p.main.level * 128; k = int(at / 1000 * pixtone.RATE)
	pick = lambda v, q: np.sort(v[v > l.max() * .04])[int(q * ((v > l.max() * .04).sum() - 1))]
	a, b = (cycle(p, size, pick(v, q), limit, f'own{n}{c}') for v, q, c in ((l[:k], q1, 'a'), (l[k:], q2, 'b')))
	return build(n, [Note(a, pitch[:h], level[:h]), Note(b, pitch[h:len(level)], level[h:], start=not tied)], tick, wp, wv)


def chain_tone(n, ms=20, rate=8000, size=128, qs=((130, .8), (None, .3)), part=0, tick=2, wp=20, wv=6, limit=12):
	"""A tone that begins with the original's own first `ms` (without them if ms = 0) and has several rounds, each with the rounding of its own time: qs = ((until ms, share), ...)."""
	p = parts(n)[part]
	level = all_levels(n, range(len(parts(n))), tick)
	tail = pitch_curve(p, tick, size, len(level)); notes = []; h = phase = 0
	if ms:
		h = max(2, int(round(ms / tick)))
		first = np.full(h, rate / RATE * 4096)
		k = int(first.sum() / 4096 * RATE * tick / 1000) // 16 * 16
		s = encode(f'own{n}s', peak(piece_of(n, first, level[:h], tick, 0, k, None, None, 0, limit)), None)
		s.loop, s.brr = 0, flagged(s.brr)
		position = np.cumsum(np.concatenate([[0.0], 256.0 * p.main.cycles / p.samples * factor(p)[:-1]]))
		phase = int(position[int(k / rate * pixtone.RATE)]) & 255
		notes.append(Note(s, first, level[:h]))
	l = loud(p) / p.main.level * 128
	for i, (until, q) in enumerate(qs):
		b = len(level) if until is None else int(until / tick)
		here = np.sort(l[int(h * tick / 1000 * pixtone.RATE):int(b * tick / 1000 * pixtone.RATE)]); here = here[here > l.max() * .04]
		notes.append(Note(cycle(p, size, here[int(q * (len(here) - 1))], limit, f'own{n}{i}', phase), tail[h:b], level[h:b], start=not notes)); h = b
	return build(n, notes, tick, wp, wv)


def with_round(n, of, size=32, typical=.8, tick=2, wp=40, wv=8, limit=12, name=None):
	"""A tone on a round that several effects share: one cycle of the wave of effect `of` with the rounding at the loudness `typical`."""
	p = parts(n)[0]
	s = cycle(parts(of)[0], size, typical, limit, name or f'round{of}-{size}')
	return build(n, [Note(s, pitch_curve(p, tick, size), rms_curve(p, tick))], tick, wp, wv)


def make(number, maker, how, turns, extra=0):
	"""Calls the function `maker` with its settings `how`. turns and extra hold for all functions of this file during the call only."""
	global TURNS, EXTRA
	TURNS, EXTRA = turns, extra
	table.cache_clear()
	try: return globals()[maker](number, **how)
	finally: TURNS, EXTRA = 0, 0; table.cache_clear()
