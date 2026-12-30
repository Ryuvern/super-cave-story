# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""What a voice plays: turns parts of an original effect into looped or one-shot samples, with a pitch and a loudness per tick.

Three kinds of source, used by the recipes in recipes.py:

	wave(part)			one part on a shared sample: a single cycle of its wave, or the 256-step noise table
	mix(parts, ...)		several parts in one loop. The original's noise is a table of 256 steps that repeats, so noise and tone together
						repeat too. The loop holds a whole number of cycles of each part, and only a few hundred bytes are needed.
						A tremolo too fast for the 125 ticks per second goes into the loop as well.
	hiss(parts, ...)	the noise generator of the S-DSP, which holds random values for a time exactly as the original's slow noise does.
						It needs no memory and never repeats, but there is only one, and it has 32 speeds
"""
from dataclasses import dataclass

import numpy as np

import pixtone
from pixtone import RATE, WAVE_TABLE

DSP_RATE = 32000
TICK = 0.008				# seconds: a step of the sound effects
TICK_SAMPLES = RATE * TICK
MAX_PITCH = 0x3fff
FULL_SCALE = 128			# the original's 8-bit amplitude that becomes the loudest a voice can play
PEAK = .92					# peak of every sample, 1 = full scale
BLOCK = 16					# samples in a BRR block of 9 bytes
COARSE = False				# keeps the original's rounding to whole numbers inside the samples (for quiet or deep tones it is their edge)
FAST_TREMOLO = 40			# Hz: from here on a tremolo is averaged in the volume curve

SINE, TRIANGLE, SAW, SAW_DOWN, SQUARE, NOISE = range(6)
WAVE_NAMES = ['sine', 'tri', 'saw', 'saw', 'square', 'noise']


@dataclass
class Source:
	"""One sample and how to play it. `pitch` is VxPITCH and `level` the amplitude (1 = full scale), one value per tick."""
	name: str
	data: np.ndarray
	loop: bool
	pitch: np.ndarray
	level: np.ndarray
	noisy: bool = False
	shared: bool = False
	tuning: float = 0		# by how many cents a tone in the loop is off at most, because it needs a whole number of cycles
	speed: np.ndarray = None	# speed of the noise generator in every tick (0 to 31) instead of `pitch`


def tick_count(samples): return max(1, int(round(samples / TICK_SAMPLES)))


def per_tick(values, ticks, square=False):
	"""The mean (or root mean square) of a sample-rate curve in every tick."""
	edges = np.minimum((np.arange(ticks + 1) * TICK_SAMPLES).round().astype(int), len(values))
	out = np.zeros(ticks)
	for i, (a, b) in enumerate(zip(edges, edges[1:])):
		if b > a: out[i] = np.sqrt((values[a:b] ** 2).mean()) if square else values[a:b].mean()
	return out


def tremolo_hertz(part): return part.volume.cycles / part.seconds if part.volume.level else 0


def level_curve(part, ticks):
	"""Amplitude of a part in every tick, in the original's units (0 to about 127). A fast tremolo counts with its average."""
	volume = pixtone.volume_factor(part)
	if tremolo_hertz(part) >= FAST_TREMOLO: volume = np.full_like(volume, np.sqrt((volume ** 2).mean()))
	return per_tick(pixtone.envelope_factor(part) * volume, ticks, True) * part.main.level


def compensate(data, limit=12.0):
	"""Raises the high end of a looped sample by what the S-DSP's Gaussian interpolation takes away, at most `limit` dB.
	The loss depends only on the position between two sample points, so it is the same at every pitch. Its size was measured on
	the table of the emulator: about 61 f^2 + 32 f^4 dB, f = frequency / sample rate."""
	f = np.fft.rfftfreq(len(data))
	return np.fft.irfft(np.fft.rfft(data) * 10 ** (np.minimum(61 * f ** 2 + 32 * f ** 4, limit) / 20), len(data))


def resample_loop(data, length):
	"""A period of a repeating signal with another number of samples, without aliases."""
	spectrum = np.fft.rfft(data)
	out = np.zeros(length // 2 + 1, complex)
	keep = min(len(spectrum), (length + 1) // 2)
	out[:keep] = spectrum[:keep]
	return np.fft.irfft(out, length) * length / len(data)


def wave_sample(kind, size):
	"""One period of a wave in `size` samples. Noise is not filtered: at one sample per step it is the table itself."""
	table = WAVE_TABLE[SAW if kind == SAW_DOWN else kind] / 64
	if kind == NOISE: data = np.repeat(table, size // 256)
	else:
		fine = table[np.arange(size * 16) * 256 // (size * 16)]
		data = resample_loop(fine, size)
	return compensate(data - (data.mean() if kind != NOISE else 0))


def normalise(data):
	"""(the sample with its peak at PEAK, what 1.0 in the input has become)"""
	scale = PEAK / np.abs(data).max()
	return data * scale, scale


def wave(parts, index, size=None):
	"""A part on a shared single-period sample. `size` is samples per period; by default the smallest that reaches 9 kHz."""
	part = parts[index]
	ticks = tick_count(part.samples)
	factor = per_tick(pixtone.pitch_factor(part), ticks)
	kind = part.main.wave
	if size is None:
		size = 256 if kind == NOISE else 16 if kind == SINE or part.hertz * factor.max() > 3900 else 32
		while kind not in (NOISE, SINE) and 16 < size < 128 and size * part.hertz / 2 < 9000 and size * 2 * part.hertz * factor.max() < 4 * DSP_RATE: size *= 2
		while kind == NOISE and size < 1024 and size * part.hertz * factor.max() < DSP_RATE * .75: size *= 2
	pitch = part.hertz * size / DSP_RATE * 4096 * factor
	data, scale = normalise(wave_sample(kind, size))
	return Source(f'{WAVE_NAMES[kind]}{size}', data, True, np.clip(pitch, 1, MAX_PITCH), level_curve(part, ticks) / FULL_SCALE / scale, kind == NOISE, True)


def common_period(hertz, longest, good=.004):
	"""The shortest time in which every one of the frequencies makes a whole number of cycles (exactly for the first one).
	If none is within `good` of whole cycles, the best one is taken."""
	best = None
	for cycles in range(1, max(1, int(longest * hertz[0])) + 1):
		time = cycles / hertz[0]
		error = max((abs(f * time - max(1, round(f * time))) / (f * time) for f in hertz), default=0)
		if best is None or error < best[0]: best = (error, time)
		if error < good: break
	return best[1]


def nearest_period(hertz, weights, wanted):
	"""A time near `wanted` in which every frequency makes nearly a whole number of cycles, the loudest one exactly."""
	first = hertz[int(np.argmax(weights))]
	cycles = range(max(1, round(wanted * first * .7)), max(1, round(wanted * first * 1.4)) + 1)
	weights = np.array(weights) / sum(weights)
	def cost(time): return (weights * [abs(off_tune(f * time)) for f in hertz]).sum() + 40 * abs(np.log2(time / wanted))
	return min((n / first for n in cycles), key=cost)


def off_tune(cycles):
	"""How many cents a tone moves when its cycles in the loop are rounded to a whole number."""
	return 1200 * np.log2(max(1, round(cycles)) / cycles)


def noise_steps(count, fresh, voice=0):
	"""`count` steps of noise. The original's table has 256 and then starts again. With `fresh` every further 256 steps, and every further
	noise part (`voice`), are the table in another order, so that nothing repeats inside a loop."""
	if not fresh: return WAVE_TABLE[NOISE][np.arange(count) & 255]
	passes = [WAVE_TABLE[NOISE][(np.arange(256) * (2 * k + 1) * 37 + 91 * k) & 255] if k else WAVE_TABLE[NOISE] for k in range(voice * 8, voice * 8 + count // 256 + 1)]
	return np.concatenate(passes)[:count]


def mix(parts, which, lead=0, rate=16000, steps=None, seconds=None, longest=.03, window=(0, 1), fresh=False, grid=False):
	"""Parts in one loop.

	which	indices of the parts, in the loop with the balance they have in `window` (fractions of the shortest one's length)
	lead	the part whose pitch curve the whole loop follows
	rate	samples per second of the loop at the pitch it has in the middle of the window
	steps	length of the loop in steps of the first noise part (256 = its whole table). It is changed a little so that tones in
			the loop keep their pitch. Or
	seconds	length of the loop as a time, instead of that
	longest	without noise the loop is the shortest one that holds nearly whole cycles of all parts, at most this many seconds
	fresh	noise that does not repeat inside the loop, see noise_steps()
	grid	the loop is drawn on the original's own 22,050 samples a second and only then brought to `rate`: what its coarse steps fold down stays in
	"""
	chosen = [parts[i] for i in which]
	short = min(p.samples for p in chosen)
	first, last = int(short * window[0]), max(int(short * window[1]), int(short * window[0]) + 1)
	loudness = np.zeros(last - first)
	for p in chosen: loudness += (pixtone.envelope_factor(p)[first:last] * p.main.level) ** 2
	weight = loudness + 1e-9
	weight = weight / weight.sum()
	here = {id(p): (pixtone.pitch_factor(p)[first:last] * weight).sum() for p in chosen}		# pitch in the middle of the window
	noise = next((p for p in chosen if p.main.wave == NOISE), None)
	tones = [p for p in chosen if p.main.wave != NOISE]
	strength = {id(p): p.main.level ** 2 * ((pixtone.envelope_factor(p) * pixtone.volume_factor(p))[first:last] ** 2).mean() for p in chosen}
	if seconds is None:
		if noise is not None:
			seconds = (steps or 256) / (256 * noise.hertz * here[id(noise)])
			if tones: seconds = nearest_period([p.hertz * here[id(p)] for p in tones], [strength[id(p)] for p in tones], seconds)
		else: seconds = common_period([p.hertz * here[id(p)] for p in chosen], longest)
	size = max(BLOCK, int(round(seconds * rate / BLOCK)) * BLOCK)
	points = size * max(1, -(-65536 // size))
	if grid:
		points = max(8, int(round(seconds * RATE)))
		if noise is None:			# so many of the original's samples that whole cycles fit in them
			best = None
			for n in range(6, max(8, int(longest * RATE)) + 1):
				error = max(abs(c - max(1, round(c))) / max(1, round(c)) for c in (p.hertz * here[id(p)] * n / RATE for p in chosen))
				if best is None or error < best[0] * .8: best = error, n
				if error < .002: break
			points = best[1]
			size = max(BLOCK, int(round(points / RATE * rate / BLOCK)) * BLOCK)
		seconds = points / RATE
	position = np.arange(points) / points
	total = np.zeros(points)
	power = np.zeros(max(tick_count(p.samples) for p in chosen))
	voices = 0
	for p in chosen:
		hertz = p.hertz * here[id(p)]
		if p.main.wave == NOISE and fresh:
			span = max(8, int(round(hertz * seconds * 256)))
			wave_data = noise_steps(span, True, voices)[(position * span).astype(int)] / 64
			voices += 1
		elif p.main.wave == NOISE:
			span = min(256, max(8, int(round(hertz * seconds * 256)))) if hertz * seconds < 1.5 else 256 * int(round(hertz * seconds))
			wave_data = WAVE_TABLE[NOISE][(position * span).astype(int) & 255] / 64
		else: wave_data = WAVE_TABLE[p.main.wave][(position * max(1, round(hertz * seconds)) * 256).astype(int) & 255] / 64
		if tremolo_hertz(p) >= FAST_TREMOLO:
			cycles = max(1, round(tremolo_hertz(p) * seconds))
			depth = WAVE_TABLE[p.volume.wave][(position * cycles * 256).astype(int) & 255] * p.volume.level / 4096
			wave_data = wave_data * (1 + depth) / np.sqrt(((1 + depth) ** 2).mean())
		if COARSE:
			typical = np.sqrt((pixtone.envelope_factor(p)[first:last] ** 2 * pixtone.volume_factor(p)[first:last] ** 2 * weight).sum())
			wave_data = np.trunc(np.trunc(wave_data * p.main.level) * typical) / (p.main.level * typical)
		wave_data = wave_data - wave_data.mean()
		level = np.sqrt((pixtone.envelope_factor(p)[first:last] ** 2 * pixtone.volume_factor(p)[first:last] ** 2 * weight).sum()) * p.main.level
		total += wave_data * level
		curve = level_curve(p, tick_count(p.samples))
		power[:len(curve)] += curve ** 2 * (wave_data ** 2).mean()
	loop = compensate(resample_loop(total, size))
	rms = np.sqrt((resample_loop(total, size) ** 2).mean())
	data, scale = normalise(loop / rms)			# 1 before the scaling = the wanted root mean square
	guide = parts[lead]
	ticks = tick_count(guide.samples)
	factor = per_tick(pixtone.pitch_factor(guide), ticks) / here.get(id(guide), pixtone.pitch_factor(guide)[first:last].mean())
	pitch = np.full(len(power), factor[-1])
	pitch[:min(ticks, len(power))] = factor[:len(power)]
	heard = [p for p in tones if strength[id(p)] > .1 * sum(strength.values())]
	tuning = max((abs(off_tune(p.hertz * here[id(p)] * seconds)) for p in heard), default=0)
	if grid and heard:			# the strongest tone gets its own pitch back, which the whole number of samples changed a little
		p = max(heard, key=lambda p: strength[id(p)]); c = p.hertz * here[id(p)] * seconds
		if abs(c / max(1, round(c)) - 1) < .06: pitch = pitch * c / max(1, round(c)); tuning = 0 if len(heard) == 1 else tuning
	return Source('', data, True, np.clip(pitch * size / seconds / DSP_RATE * 4096, 1, MAX_PITCH), np.sqrt(power) / FULL_SCALE / scale, not tones, False, tuning)


NOISE_SPEEDS = np.array([0, 16, 21, 25, 31, 42, 50, 63, 83, 100, 125, 167, 200, 250, 333, 400, 500, 667, 800, 1000, 1300, 1600, 2000, 2700, 3200,
	4000, 5300, 6400, 8000, 10700, 16000, 32000])		# steps per second, from the S-DSP's documentation


def hiss(parts, lead=None):
	"""All parts as noise from the noise generator. It follows the speed of the part `lead`, or without one the speed of all noise parts
	weighted with their power."""
	ticks = tick_count(max(p.samples for p in parts))
	power, speeds, weights = np.zeros(ticks), np.zeros(ticks), np.zeros(ticks)
	for i, p in enumerate(parts):
		curve = level_curve(p, tick_count(p.samples))
		power[:len(curve)] += curve ** 2
		if i == lead or lead is None and p.main.wave == NOISE:
			speeds[:len(curve)] += np.log(per_tick(pixtone.pitch_factor(p), len(curve)) * p.hertz * 256) * (curve ** 2 + 1e-6)
			weights[:len(curve)] += curve ** 2 + 1e-6
	last = np.nonzero(weights)[0][-1]
	speed = np.exp(speeds[np.minimum(np.arange(ticks), last)] / weights[np.minimum(np.arange(ticks), last)])
	nearest = np.abs(np.log(speed[:, None] / NOISE_SPEEDS[1:])).argmin(1) + 1
	data, _ = normalise(wave_sample(SINE, 16))		# only its loop is used: it keeps the voice alive
	return Source('sine16', data, True, np.full(ticks, 4096.0), np.sqrt(power) / FULL_SCALE, True, True, 0, nearest)
