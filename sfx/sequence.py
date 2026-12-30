# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Turns the pitch and loudness curves of a source into the shortest list of orders that follows them. sound/own/effects/forms/form_steps.py reads the orders as a voice.

The original's pitch and envelope curves are mostly straight lines, and among the orders are a pitch slide and a volume slide that run
by themselves. So a curve is cut into straight pieces: a dynamic program finds the cheapest cut that stays within a tolerance.
"""
import numpy as np

LONGEST = 255


def cents(a, b): return 1200 * np.abs(np.log2(np.maximum(a, 1) / np.maximum(b, 1)))


def pitch_ramp(start, target, ticks):
	"""(VxPITCH in every tick, speed) of a pitch slide that ends on `target`, or None if a slide cannot go that fast."""
	speed = max(1, -(-abs(target - start) // ticks))
	if speed > 255 or target == start: return None
	steps = np.arange(1, ticks + 1) * speed
	return (np.minimum(start + steps, target) if target > start else np.maximum(start - steps, target)), speed


def cut(curve, accepts, options):
	"""The cheapest list of (first tick, last tick + 1, orders, value at the end).
	accepts(values, first tick) tells if values are close enough. options(value before, first, end) yields (bytes, orders, values)."""
	n = len(curve)
	best = [None] * (n + 1)
	best[0] = (0, None, None, None)
	for a in range(n):
		if best[a] is None: continue
		cost, _, _, before = best[a]
		misses = 0
		for b in range(a + 1, min(n, a + LONGEST) + 1):
			ok = False
			for size, made, values in options(before, a, b):
				if not accepts(values, a): continue
				ok = True
				if best[b] is None or cost + size < best[b][0]: best[b] = (cost + size, a, made, int(values[-1]))
			misses = 0 if ok else misses + 1
			if misses > 12: break
	pieces, b = [], n
	while b:
		_, a, made, value = best[b]
		pieces.append((a, b, made))
		b = a
	return pieces[::-1]


def pitch_pieces(pitch, level, tolerance):
	"""Cuts a pitch curve. Quiet ticks may be further off."""
	target = np.round(pitch).astype(int)
	allowed = tolerance * np.where(level > level.max() * .1, 1, np.where(level > level.max() * .03, 2, 8))

	def options(before, a, b):
		hold = int(round(np.exp(np.log(target[a:b]).mean())))
		yield 4.01, [('play', hold)], np.full(b - a, hold)
		if before is not None:
			ramp = pitch_ramp(before, target[b - 1], b - a)
			if ramp: yield 5, [('slide', target[b - 1], ramp[1] if target[b - 1] > before else -ramp[1])], ramp[0]
		if b - a > 2:
			ramp = pitch_ramp(target[a], target[b - 1], b - a - 1)
			if ramp: yield 9.02, [('play', target[a]), ('slide', target[b - 1], ramp[1] if target[b - 1] > target[a] else -ramp[1])], np.concatenate([[target[a]], ramp[0]])

	return cut(target, lambda values, a: (cents(values, pitch[a:a + len(values)]) <= allowed[a:a + len(values)] + 2).all(), options)


def noise_pieces(speed):
	"""Cuts the speed curve of the noise generator where it changes."""
	edges = [0, *(np.nonzero(np.diff(speed))[0] + 1), len(speed)]
	return [(int(a), int(b), [('noise', int(speed[a]))]) for a, b in zip(edges, edges[1:])]


def volume_pieces(volume, decibels):
	"""Cuts a volume curve (0 to 255). The error may be `decibels`, or 2 % of the loudest volume.
	The same search as cut(), but every possible end of a piece is tried at once, because these curves run long and smooth."""
	target = np.round(volume).astype(int)
	room = np.maximum(volume * (10 ** (decibels / 20) - 1), volume.max() * .02 + .6)
	n = len(target)
	best = [None] * (n + 1)
	best[0] = (0, None, None, None)

	def slides(starts, a, count):
		"""Volume slides over 1 to `count` ticks from tick `a` to the wanted volume at their end: (which are close enough, amounts, volumes)."""
		lengths = np.arange(1, count + 1)
		amounts = target[a:a + count] - starts
		steps = np.sign(amounts) * np.round(np.abs(amounts) * 256 / lengths)		# an 8.8 fixed-point number is added in every tick
		values = np.floor(np.clip((np.broadcast_to(starts, count)[:, None] * 256 + steps[:, None] * lengths) / 256, 0, 255))
		close = (np.abs(values - volume[a:a + count]) <= room[a:a + count]) | (lengths > lengths[:, None])
		return close.all(1) & (amounts != 0), amounts, np.diagonal(values).astype(int)

	for a in range(n):
		cost, _, _, before = best[a]
		count = min(n - a, LONGEST)
		lengths = np.arange(1, count + 1)
		wanted, allowed = volume[a:a + count], room[a:a + count]
		holds = np.round(np.cumsum(target[a:a + count]) / lengths).astype(int)
		close = (holds >= np.maximum.accumulate(wanted - allowed)) & (holds <= np.minimum.accumulate(wanted + allowed))
		tried = [(2, close, lambda i: [('volume', int(holds[i]))], holds)]
		if before is not None:
			close, amounts, ends = slides(before, a, count)
			tried.append((4, close, lambda i, amounts=amounts: [('volume slide', int(amounts[i]), i + 1)], ends))
		if count > 1:
			slope = (target[a:a + count] - target[a]) / np.maximum(lengths - 1, 1)
			starts = np.clip(np.round(target[a] - slope), 0, 255).astype(int)
			close, amounts, ends = slides(starts, a, count)
			tried.append((6, close & (target[a:a + count] != target[a]), lambda i, amounts=amounts: [('volume', int(starts[i])), ('volume slide', int(amounts[i]), i + 1)], ends))
		for size, close, make, ends in tried:
			for i in np.nonzero(close)[0]:
				if best[a + i + 1] is None or cost + size < best[a + i + 1][0]: best[a + i + 1] = (cost + size, a, make(int(i)), int(ends[i]))
	pieces, b = [], n
	while b:
		_, a, made, _ = best[b]
		pieces.append((a, b, made))
		b = a
	return pieces[::-1]


def bytecode(sources):
	"""The orders of an effect, a line of text each. `sources` is a list of (Source, first tick, last tick + 1, allowed pitch error in cents or None,
	allowed volume error in decibels), played one after the other."""
	lines = []
	for number, (source, first, last, tolerance, decibels) in enumerate(sources):
		pitch, level = source.pitch[first:last], np.minimum(source.level[first:last], 1)
		if number: lines.append('keyon_next_note')
		peak = max(level.max(), 1e-3)
		lines.append(f'set_instrument_and_gain {source.name} F{max(1, min(127, int(np.ceil(127 * peak))))}')
		actual = max(1, min(127, int(np.ceil(127 * peak)))) / 127
		pitches = noise_pieces(source.speed[first:last]) if source.speed is not None else pitch_pieces(pitch, level, tolerance or (90 if source.noisy else 25))
		volumes = volume_pieces(np.minimum(255 * level / actual, 255), decibels)
		starts = sorted({a for a, _, _ in pitches} | {a for a, _, _ in volumes} | {a + 1 for a, _, made in pitches if len(made) > 1} | {last - first})
		at_pitch, at_volume = {}, {a: made for a, _, made in volumes}
		for a, _, made in pitches:
			for i, item in enumerate(made): at_pitch[a + i] = item
		for a, b in zip(starts, starts[1:]):
			for item in at_volume.get(a, []):
				lines.append(f'set_volume {item[1]}' if item[0] == 'volume' else f'volume_slide {item[1]:+d} {item[2]}')
			item = at_pitch.get(a)
			if item is None: lines.append(f'wait {b - a}')
			elif item[0] == 'noise': lines.append(f'play_noise {item[1]} no_keyoff {b - a}')
			elif item[0] == 'play': lines.append(f'play_pitch {item[1]} no_keyoff {b - a}')
			else: lines.append(f'portamento_pitch {item[1]} no_keyoff {item[2]:+d} {b - a}')
	return lines
