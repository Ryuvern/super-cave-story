# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""The sound effects of the original program: how each of them sounds there, and the sources and steps that the recipe of one (recipes.py) gives."""
from dataclasses import replace

import numpy as np

import measure, pixtone, recipes, sources
from recipes import RECIPES

TAIL = .02			# an effect ends when its amplitude stays below this fraction of its peak, to free the voice early
FINE_RATE = 176400		# the streams are drawn at this rate and then filtered down, so that no aliases arise


def played_parts(number, parts):
	"""The parts as the game plays them: the stream sounds are two effects at once, much slower than they are stored."""
	if number not in recipes.STREAM_SPEEDS: return parts
	return [replace(part, samples=int(part.samples * pixtone.RATE / (speed * 10 + 100))) for part, speed in
		((part, speed) for speed in recipes.STREAM_SPEEDS[number] for part in parts)]


def original_sound(number, parts):
	"""What is heard in the original, as floats at 32,000 Hz: the endless ones for one or two seconds.

	The streams are recordings that the program plays at 4,100 to 11,100 samples per second. How Windows fills in between two samples is
	not in the program. As in the music (music/original.py) straight lines are drawn, which makes them duller."""
	if number not in recipes.STREAM_SPEEDS:
		sound = np.tile(pixtone.render(parts) / 128, recipes.HEARD_PERIODS.get(number, 1))
		return measure.to_rate(sound, pixtone.RATE)
	stored = pixtone.render(parts) / 128
	at = np.arange(int(recipes.STREAM_SECONDS * FINE_RATE)) / FINE_RATE
	fine = sum(np.interp(at * (speed * 10 + 100), np.arange(len(stored)), stored) for speed in recipes.STREAM_SPEEDS[number])
	return measure.to_rate(fine, FINE_RATE)


def make_sources(number, parts, steps=None):
	"""The recipe of an effect, or another one in `steps`, as a list of (Source, first tick, last tick + 1, allowed errors)."""
	parts = played_parts(number, parts)
	steps = steps or RECIPES.get(number, recipes.ONE_PART)
	end = max(sources.tick_count(p.samples) for p in parts)
	made, now = [], 0
	for i, step in enumerate(steps):
		if isinstance(step, recipes.Wave): source = sources.wave(parts, step.part, step.size)
		elif isinstance(step, recipes.Hiss): source = sources.hiss(parts, step.lead)
		else:
			source = sources.mix(parts, step.parts, step.lead, step.rate, **step.options)
			source.name = f'fx{number}' + 'abc'[i] * (len(steps) > 1)
		if step.until is None: until = end
		elif isinstance(step.until, float): until = round(step.until / sources.TICK)
		else: until = sources.tick_count(parts[step.until].samples)
		until = min(until, len(source.pitch))
		made.append((source, now, until, step.tolerance, getattr(step, 'decibels', 1.0)))
		now = until
	last, first, until, *room = made[-1]
	loud = np.nonzero(last.level > max(s.level[a:b].max() for s, a, b, *_ in made) * TAIL)[0]
	made[-1] = last, first, max(first + 1, min(until, loud[-1] + 1)), *room
	return made
