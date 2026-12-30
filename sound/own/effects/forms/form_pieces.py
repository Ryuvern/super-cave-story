# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Forms from plain pieces: one or two voices, each a list of pieces (a sample, pitch and level in every tick), packed in rows of orders.

	make(number, spec)	a Form. spec: {"tick", "level": 0 to 1 = how far the level is drawn towards the original by what is heard, "voices": [[piece, ...]]}
	A piece: {"kind", "t0", "t1" (seconds), "colour" (how far the sample is drawn towards the original's colour), "front" (ms of the original before the round), "cents", "decibels", "gain", ...}. Kinds:
		single	one part on a plain wave		loop	several parts in one round, computed
		cutout	a round cut from the original"""
import ctypes, functools, hashlib
from dataclasses import dataclass, replace
import numpy as np
from form_base import C, brr, cut, effects, loudness_pair, native, original, picture, pixtone, play, smooth, sources, with_start, Settings
import form_steps
from pixtone import RATE, WAVE_TABLE
NOISE = 5
_d = np.ctypeslib.ndpointer(float, flags='C')
C.rows.argtypes = [ctypes.c_int, _d, _d, _d, _d, ctypes.c_double, ctypes.c_double, ctypes.c_int, ctypes.c_double, np.ctypeslib.ndpointer(np.int32, flags='C'), _d, _d]


@dataclass
class Piece:
	"""A sample and how it is played, tick by tick: the unit of which these forms consist. cents, decibels: how far the orders may be off from
	pitch and level."""
	brr: str					# hex
	loop: int | None			# first byte of the round
	pitch: np.ndarray			# register, one value a tick
	level: np.ndarray			# 1 = volume 63 at full gain
	cents: float = 35
	decibels: float = .7
	name: str = ''


def rows(pitch, level, cents, decibels, fine=.02):
	"""The cheapest rows: (bytes, pitch and level that come out, rows, {scale...})."""
	n = len(pitch)
	peak = max(level.max(), 1e-4)
	v = np.ascontiguousarray(255 * level / peak, float)
	quiet = np.where(level > peak * .1, 1, np.where(level > peak * .03, 2, 8)).astype(float)
	ptol = cents * quiet + 8
	vtol = np.maximum(v * (10 ** (decibels / 20) - 1), 255 * .012 + .6)
	pitch = np.ascontiguousarray(np.clip(pitch, 1, 16383), float)
	low, span = pitch.min(), 1200 * np.log2(pitch.max() / pitch.min())
	step = next((s for s in (6.25, 12.5, 25) if span / s <= 255), None)
	best = None
	for lowest, st, pb, head in ((low, step, 1, 3), (0, 1, 2, 1)):
		if st is None: continue
		r, po, vo = np.zeros(n * 5, np.int32), np.zeros(n), np.zeros(n)
		k = C.rows(n, pitch, ptol, v, vtol, lowest, st, pb, fine, r, po, vo)
		if k < 0: continue
		r = r[:k * 5].reshape(-1, 5)
		size = head + int(k + (r[:, 1] > 0).sum() + pb * (r[:, 3] > 0).sum())
		if best is None or size < best[0]: best = size, po, vo * peak / 255, r, dict(low=round(float(lowest), 1), step=st if pb == 1 else 0, peak=float(peak))
	return best


def sheet(voice, tick, exact=False):
	"""A voice as a sheet for the chip (form_base.py) and as rows. exact: every tick as it is wanted, not as the rows give it."""
	waves, steps, now, listed = {}, [], 0.0, []
	for number, p in enumerate(voice):
		name = p.name or f'w{number}'
		waves[name] = {'brr': p.brr, 'loop': p.loop}
		if exact: pitch, level = p.pitch, p.level
		else:
			_, pitch, level, r, scale = rows(p.pitch, p.level, p.cents, p.decibels)
			listed.append((name, scale, r.tolist()))
		before = {}
		for i in range(len(p.level)):
			gain, volume = loudness_pair(level[i])
			want = dict(gain=gain, volume=volume, pitch=int(round(pitch[i])), noise=None)
			new = {k: v for k, v in want.items() if before[k] != v} if i else {**want, 'on': 1, 'wave': name}
			before = want
			if new: steps.append([round(now, 3), new])
			now += tick * 1000
	steps.append([round(now, 3), {'off': 1}])
	return {'waves': waves, 'steps': steps, 'tick': tick * 1000, 'rows': listed}


def heard(n, form, tick): return cut(sum(play(sheet(voice, tick, True), len(original(n)) / 32000 + .1) for voice in form), n)


@functools.lru_cache(4000)
def _encode(data, loop): return native.brr_encode(np.frombuffer(data), loop)[0].hex()


def encode(data, loop=0): return _encode(np.asarray(data, float).tobytes(), loop)


def curves(p, tick, ticks):
	"""(pitch factor, amplitude) of a part in every tick; 0 after its end."""
	n = max(1, int(round(p.samples / RATE / tick)))
	with Settings(tick * 1000):
		f = sources.per_tick(pixtone.pitch_factor(p), n); a = sources.level_curve(p, n)
	f = np.concatenate([f, np.full(max(0, ticks - n), f[-1])])[:ticks]
	a = np.concatenate([a, np.zeros(max(0, ticks - n))])[:ticks]
	return f, a


def steps_of_noise(count, table):
	"""The first 256 are the original's; later ones are the same values in another order."""
	return np.concatenate([WAVE_TABLE[NOISE] if k == 0 and not table else WAVE_TABLE[NOISE][(np.arange(256) * (2 * (k + table * 8) + 1) * 37 + 91 * (k + table * 8)) & 255] for k in range(count // 256 + 1)])[:count] / 64


def loop(parts, which, t0, t1, tick, guide, rate=16000, steps=None, longest=.03, fresh=True, coarse=True, top=12, ticks=None):
	"""One round of a sample with several parts as they are between t0 and t1 (seconds), and how to play it.
	guide: {part: share}: whose pitch it follows (shares are of the logarithm). rate: samples a second at the pitch of the middle of the stretch."""
	ticks = ticks or int(round(max(p.samples for p in parts) / RATE / tick))
	a, b = int(round(t0 / tick)), min(ticks, max(int(round(t0 / tick)) + 1, int(round(t1 / tick))))
	c = {i: curves(parts[i], tick, ticks) for i in which}
	power = {i: c[i][1][a:b] ** 2 for i in which}
	total = sum(power.values()) + 1e-9
	weight = total / total.sum()
	share = {i: g / sum(guide.values()) for i, g in guide.items()}
	follow = np.exp(sum(g * np.log(curves(parts[i], tick, ticks)[0]) for i, g in share.items()))
	middle = np.exp((np.log(follow[a:b]) * weight).sum())
	here = {}
	for i in which:
		w = power[i] + 1e-9
		here[i] = parts[i].hertz * np.exp((np.log(c[i][0][a:b] / follow[a:b]) * w / w.sum()).sum()) * middle		# cycles a second at the middle pitch
	tones = [i for i in which if parts[i].main.wave != NOISE]
	noises = [i for i in which if parts[i].main.wave == NOISE]
	strength = {i: power[i].sum() for i in which}
	if noises:
		seconds = (steps or 128) / (256 * here[noises[0]])
		if tones: seconds = sources.nearest_period([here[i] for i in tones], [strength[i] for i in tones], seconds)
	else: seconds = sources.common_period([here[i] for i in sorted(tones, key=lambda i: -strength[i])], longest)
	size = max(16, int(round(seconds * rate / 16)) * 16)
	fine = max(1, -(-65536 // size)); n = size * fine
	at = np.arange(n) / n
	out, norm = np.zeros(n), 0.0
	for k, i in enumerate(which):
		p = parts[i]
		if p.main.wave == NOISE:
			span = max(8, int(round(here[i] * seconds * 256)))
			w = (steps_of_noise(span, noises.index(i)) if fresh else WAVE_TABLE[NOISE][np.arange(span) & 255] / 64)[(at * span).astype(int)]
		else: w = WAVE_TABLE[p.main.wave][(at * max(1, round(here[i] * seconds)) * 256 + p.main.offset).astype(int) & 255] / 64
		level = np.sqrt((power[i] * weight).sum())				# the balance in this stretch
		if coarse and level > .5:
			typical = min(1, level / p.main.level)
			w = np.trunc(np.trunc(w * p.main.level) * typical) / (p.main.level * typical)
		hz = sources.tremolo_hertz(p)
		if hz > .32 / tick:
			cycles = max(1, round(hz * seconds)); d = WAVE_TABLE[p.volume.wave][(at * cycles * 256).astype(int) & 255] * p.volume.level / 4096
			w = w * (1 + d) / np.sqrt(((1 + d) ** 2).mean())
		w = w - w.mean()
		out += w * level; norm += (w ** 2).mean() * level ** 2
	small = sources.resample_loop(out, size)
	rms = np.sqrt((small ** 2).mean())
	data, scale = sources.normalise(sources.compensate(small, top) / rms)
	true = np.sqrt(sum(c[i][1][a:b] ** 2 * _mean(parts[i], coarse) for i in which))
	pitch = follow[a:b] / middle * size / seconds / 32000 * 4096
	return Piece(encode(data), 0, np.clip(pitch, 1, 16383), true / 128 / scale, name='loop'), size


@functools.lru_cache(None)
def _mean_of(wave, level, coarse):
	w = WAVE_TABLE[wave] / 64
	if coarse: w = np.trunc(w * level) / level
	return float(((w - w.mean()) ** 2).mean())


def _mean(p, coarse): return _mean_of(p.main.wave, p.main.level, coarse)


def single(parts, i, tick, per, t0=0, t1=None, coarse=False, top=12):
	"""One part on a plain wave: a cycle in `per` samples, or noise with `per` samples a step. Not coarse: the shared waves of sfx/."""
	p = parts[i]; n = max(1, int(round(p.samples / RATE / tick)))
	f, a = curves(p, tick, n)
	kind = p.main.wave
	if kind == NOISE:
		size = 256 * per
		data = sources.compensate(np.repeat(WAVE_TABLE[NOISE] / 64, per), top)
		pitch, name = 256 * p.hertz * f * per / 32000 * 4096, f'noise{size}'
	else:
		size = per
		fine = (WAVE_TABLE[2 if kind == 3 else kind] if not coarse else WAVE_TABLE[kind])[np.arange(size * 16) * 256 // (size * 16)] / 64
		if coarse:
			typical = np.sqrt((a ** 4).sum() / (a ** 2).sum()) / p.main.level
			fine = np.trunc(np.trunc(fine * p.main.level) * typical) / p.main.level / typical
		data = sources.compensate(sources.resample_loop(fine, size) - fine.mean(), top)
		pitch, name = p.hertz * size / 32000 * 4096 * f, f'{sources.WAVE_NAMES[kind]}{size}' + ('own' if coarse else '')
	data, scale = sources.normalise(data)
	first, last = int(round(t0 / tick)), n if t1 is None else min(n, int(round(t1 / tick)))
	return Piece(encode(data), 0, np.clip(pitch, 1, 16383)[first:last], (a / 128 / scale)[first:last], name=name)


def trim(voice):
	"""Ends a voice where it stays under 2 % of its peak."""
	peak = max(p.level.max() for p in voice)
	out = list(voice)
	while out:
		loud = np.nonzero(out[-1].level > peak * .02)[0]
		if len(loud): out[-1] = part_of(out[-1], 0, loud[-1] + 1); break
		out.pop()
	return out


def part_of(p, a, b): return replace(p, pitch=p.pitch[a:b], level=p.level[a:b])


def content(parts, which, t0, t1, tick, part=(0, 1), **how):
	"""loop() for t0 to t1 whose balance is taken from the share `part` of that stretch."""
	ticks = int(round(max(p.samples for p in parts) / RATE / tick))
	a, b = round(t0 / tick), min(ticks, round(t1 / tick))
	b = max(b, a + 1); n = b - a
	c0, c1 = a + int(n * part[0]), max(a + int(n * part[0]) + 1, a + int(round(n * part[1])))
	p, size = loop(parts, which, c0 * tick, c1 * tick, tick, ticks=ticks, **how)
	# pitch and level of the whole stretch, on the scale of that round
	guide = how['guide']; s = sum(guide.values())
	follow = np.exp(sum(g / s * np.log(curves(parts[i], tick, ticks)[0]) for i, g in guide.items()))
	coarse = how.get('coarse', True)
	true = np.sqrt(sum(curves(parts[i], tick, ticks)[1] ** 2 * _mean(parts[i], coarse) for i in which))
	k = np.argmax(true[c0:c1]) + c0
	pitch = np.clip(p.pitch[k - c0] * follow[a:b] / follow[k], 1, 16383)
	level = p.level[k - c0] * true[a:b] / max(true[k], 1e-9)
	return replace(p, pitch=pitch, level=level)


def decode(brr): return native.brr_decode(bytes.fromhex(brr))


def recolour(p, sound, want, t0, tick, share, top=8):
	"""The sample drawn towards the original's colour by what is heard: `sound` is ours, `want` the original, both from the effect's start."""
	a = int(t0 * 32000); b = min(len(want), a + int(len(p.level) * tick * 32000))
	if b - a < 256: return p
	size = 1024
	def spectrum(x):
		x = np.pad(x[a:b], (0, size)); k = (len(x) - size) // 256 + 1
		return (np.abs(np.fft.rfft(x[np.arange(k)[:, None] * 256 + np.arange(size)] * np.hanning(size), axis=1)) ** 2).sum(0)
	o, y = spectrum(want), spectrum(sound)
	f = np.fft.rfftfreq(size, 1 / 32000)
	centres = 100 * 2 ** (np.arange(0, 46) / 6.)
	filters = np.exp(-(np.log2(np.maximum(f, 1)[None] / centres[:, None]) * 4) ** 2)
	gain = 10 * np.log10((filters @ o + 1e-7) / (filters @ y + 1e-7))
	quiet = 10 * np.log10(filters @ o + 1e-9) < 10 * np.log10((filters @ o).max()) - 60
	gain = np.clip(np.where(quiet, np.minimum(gain, 0), gain), -10, top) * share
	data = decode(p.brr)[:(len(p.brr) // 18) * 16] if len(decode(p.brr)) >= len(p.brr) // 18 * 16 else decode(p.brr)
	data = np.asarray(data, float); data = data / max(1, np.abs(data).max())
	n = len(data); w = p.level ** 2 + 1e-12; w = w / w.sum()
	bins = np.fft.rfftfreq(n)
	total = np.zeros(len(bins))
	for i in np.unique(np.linspace(0, len(w) - 1, min(len(w), 40)).astype(int)):
		heard = bins * p.pitch[i] / 4096 * 32000
		total += w[i] * np.interp(np.log2(np.maximum(heard, 1)), np.log2(centres), gain)
	total /= sum(w[i] for i in np.unique(np.linspace(0, len(w) - 1, min(len(w), 40)).astype(int)))
	new = np.fft.irfft(np.fft.rfft(data) * 10 ** (total / 20), n)
	old = np.sqrt((data ** 2).mean())
	shaped, scale = sources.normalise(new)
	# the level stays what the ear is to get: the correction itself is meant to change it
	return replace(p, brr=encode(shaped), level=p.level / scale)


@functools.lru_cache(60)
def _total(want): return smooth(picture(np.frombuffer(want)).sum(1)[:, None], 20)[:, 0]


def relevel(form, sound, want, tick, share=1):
	"""All voices' levels drawn towards the original's loudness over time."""
	n = max(len(sound), len(want)); a, b = _total(np.pad(want, (0, n - len(want))).tobytes()), smooth(picture(np.pad(sound, (0, n - len(sound)))).sum(1)[:, None], 20)[:, 0]
	top = a.max()
	db = np.where(a > top * .05, 10 * np.log2(np.maximum(a, top * .02) / np.maximum(b, top * .02)), 0)
	db = np.clip(np.convolve(np.pad(db, 4, 'edge'), np.ones(9) / 9, 'valid'), -5, 5) * share
	out = []
	for v in form:
		at, new = 0, []
		for p in v:
			t = (at + np.arange(len(p.level))) * tick / .002
			new.append(replace(p, level=p.level * 10 ** (np.interp(t, np.arange(len(db)), db) / 20))); at += len(p.level)
		out.append(new)
	return out


def cutout(n, parts, which, t0, t1, tick, guide, place=.3, milliseconds=40, rate=16000, top=12):
	"""A round cut from the original itself: its pitch course is taken out, its loudness made even, its end blended into its start. Folded tones and coarse steps stay in."""
	ticks = int(round(max(p.samples for p in parts) / RATE / tick)); a, b = round(t0 / tick), max(round(t0 / tick) + 2, min(ticks, round(t1 / tick)))
	s = sum(guide.values()); c = {i: curves(parts[i], tick, ticks) for i in which}
	follow = np.exp(sum(g / s * np.log(curves(parts[i], tick, ticks)[0]) for i, g in guide.items()))
	want = original(n); level = np.sqrt(sum(c[i][1] ** 2 for i in which)); level = np.maximum(level, level.max() * .02)
	times = (np.arange(ticks) + .5) * tick
	begin = t0 + (t1 - t0) * place
	fine = np.arange(begin, t1, 1 / 32000)
	if len(fine) < 200: fine = np.arange(max(0, t1 - .01), t1, 1 / 32000); begin = fine[0]
	f = np.interp(fine, times, follow); ref = np.exp(np.log(f[:max(8, int(milliseconds * 32))]).mean())
	turned = np.concatenate([[0], np.cumsum(f / ref)[:-1]]) / 32000			# seconds at the pitch `ref`
	seconds = milliseconds / 1000
	seconds = min(seconds, turned[-1] / 1.25)
	tones = [i for i in which if parts[i].main.wave != NOISE]
	if tones:
		at = min(ticks - 1, int(begin / tick)); hz = [parts[i].hertz * np.exp(np.log(c[i][0][at:at + 1 + int(seconds / tick)] / follow[at:at + 1 + int(seconds / tick)]).mean()) * ref for i in tones]
		seconds = min(sources.nearest_period(hz, [c[i][1][at] ** 2 + 1e-6 for i in tones], seconds), turned[-1] / 1.05)
	size = max(16, int(round(seconds * rate / 16)) * 16); blend = max(0, min(size // 4, int(turned[-1] * size / seconds) - size - 1))
	i0 = max(0, int(begin * 32000) - 320); i1 = min(len(want), int(begin * 32000 + np.interp((size + blend) * seconds / size, turned, np.arange(len(turned)))) + 330)
	even = want[i0:i1] / np.maximum(np.interp(np.arange(i0, i1) / 32000, times, level), 1) * 128
	even = np.pad(even, (0, -len(even) % 64)); s_ = np.fft.rfft(even); s_[np.fft.rfftfreq(len(even), 1 / 32000) > min(16000, .5 * size / seconds * np.median(f) / ref)] = 0
	fine4 = np.fft.irfft(np.concatenate([s_, np.zeros(len(even) * 2 - len(s_) + 1)]), len(even) * 4) * 4
	when = begin * 32000 - i0 + np.interp(np.arange(size + blend) * seconds / size, turned, np.arange(len(turned)))
	data = np.interp(when * 4, np.arange(len(fine4)), fine4)
	if blend: w = (np.arange(blend) + .5) / blend; head = data[:blend] * np.sqrt(w) + data[size:] * np.sqrt(1 - w); data = np.concatenate([head, data[blend:size]])
	data = data[:size] - data[:size].mean(); rms = np.sqrt((data ** 2).mean())
	a, b = round(t0 / tick), max(round(t0 / tick) + 1, min(ticks, round(t1 / tick)))
	true = np.sqrt(sum(c[i][1][a:b] ** 2 * _mean(parts[i], True) for i in which))
	there = want[int(t0 * 32000):int(t1 * 32000)] * 128			# the rounding of quiet moments takes some of the loudness away
	true = true * np.clip(np.sqrt((there ** 2).mean() / max((true ** 2).mean(), 1e-9)), .6, 1.4)
	data, scale = sources.normalise(sources.compensate(data, top) / rms)
	return Piece(encode(data), 0, np.clip(follow[a:b] / ref * size / seconds / 32000 * 4096, 1, 16383), true / 128 / scale, name='cut')


def add_front(p, number, tick, ms):
	"""The original's own first `ms` as a one-shot piece before the round."""
	round_ = np.asarray(decode(p.brr), float)[:len(p.brr) // 18 * 16]
	data = with_start(number, sources.Source('', round_, True, p.pitch, p.level), 0, tick, min(ms / 1000, len(p.level) * tick))
	return replace(p, brr=data['brr'], loop=data['loop'])


def build(n, spec):
	"""spec -> [voice = [Piece, ...], ...]"""
	parts, tick, want, form = effects()[n], spec['tick'], original(n), []
	for voice in spec['voices']:
		v = []
		for s in voice:
			how = {k: x for k, x in s.items() if k not in ('kind', 'cents', 'decibels', 'gain', 'colour', 'front')}
			p = single(parts, how.pop('part'), tick, **how) if s['kind'] == 'single' else content(parts, tick=tick, **how) if s['kind'] == 'loop' else cutout(n, parts, tick=tick, **how)
			v.append(replace(p, cents=s.get('cents', 35), decibels=s.get('decibels', .7), level=p.level * s['gain'] if s.get('gain', 1) != 1 else p.level))
		form.append(trim(v))
	pairs = lambda: [list(zip(v, voice)) for v, voice in zip(form, spec['voices'])]
	if any(s.get('colour') for voice in spec['voices'] for s in voice):
		for _ in range(2):
			sound, new = heard(n, form, tick), []
			for row in pairs():
				new.append([])
				at = 0.0
				for p, s in row: new[-1].append(recolour(p, sound, want, at, tick, s['colour']) if s.get('colour') else p); at += len(p.level) * tick
			form = new
	form = [[add_front(p, n, tick, s['front']) if s.get('front') and not i else p for i, (p, s) in enumerate(row)] for row in pairs()]
	return relevel(form, heard(n, form, tick), want, tick, spec['level']) if spec.get('level') else form


def make(number, spec):
	"""The effect as a Form: its pieces are built, fitted to orders, and its samples named by their bytes, so that equal ones are there once."""
	voices, samples = [], {}
	for v in build(number, spec):
		s, names = sheet(v, spec['tick']), {}
		for name, w in s['waves'].items():
			names[name] = f"y{hashlib.md5((w['brr'] + str(w['loop'])).encode()).hexdigest()[:8]}"
			samples[names[name]] = {'brr': w['brr'], 'round': names[name] if w['loop'] is not None else None, 'loop': w['loop'] or 0}
		voice = form_steps.of_rows(s)
		voices.append({**voice, 'sounds': [names[x] for x in voice['sounds']]})
	return form_steps.Form(voices, samples)
