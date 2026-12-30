# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Forms of effects as steps, and any form again in steps of another length.

A Form has `voices` and `samples` {name: {"brr": hex text, "round": the sample whose round follows (mostly itself, None = it plays once), "loop": byte of the round in it}}. A voice, as score.py wants it:
	tick_us, end (ticks), loop (tick from which it repeats, or None)	sounds		names of its samples
	notes		[{at, sound (number in `sounds`, None = the chip's noise), pitch (or clock of the noise), gain, glide, tied}]: glide = steps a tick, already in the note's first tick, until `pitch` is reached
	volume		[[tick, over, volume 0 to 255]]: at once (over = 0) or in a line over so many ticks

	of_orders(lines)	the orders of sfx/sequence.py as a voice		of_rows(sheet)	the rows of form_pieces.py as a voice
	again(form, tick, ...)	the form fitted anew with sfx/sequence.py		from_sheet(sheet)	a sheet (form_base.py) as a form that again() can take"""
import numpy as np
from form_base import sources
import sequence
FINE = .5		# ms


class Form:
	def __init__(self, voices, samples, raw=None): self.voices, self.samples, self.raw = voices, samples, raw


def of_orders(lines, tick_us=8000):
	"""The orders of sfx/sequence.py as a voice."""
	e = {'tick_us': tick_us, 'end': 0, 'loop': None, 'sounds': [], 'notes': [], 'volume': []}
	at, sound, gain, start, volume = 0, None, None, True, None

	def play(sound_, pitch, ticks, **more):
		nonlocal at, start
		n = {'at': at, 'sound': sound_, 'pitch': pitch, 'gain': gain, **more}
		if not start:
			n['tied'] = True
		start = False
		e['notes'].append(n)
		at += ticks

	for line in lines:
		word, *rest = line.split()
		if word == 'set_instrument_and_gain':
			sound, gain = rest[0], int(rest[1][1:])
		elif word == 'set_volume':
			volume = int(rest[0])
			e['volume'].append([at, 0, volume])
		elif word == 'volume_slide':
			volume += int(rest[0])
			e['volume'].append([at, int(rest[1]), volume])
		elif word == 'wait':
			at += int(rest[0])
		elif word == 'keyon_next_note':
			start = True
		elif word == 'play_pitch':
			assert rest[1] == 'no_keyoff'
			play(_number(e, sound), int(rest[0]), int(rest[2]))
		elif word == 'portamento_pitch':
			assert rest[1] == 'no_keyoff' and not start
			play(_number(e, sound), int(rest[0]), int(rest[3]), glide=int(rest[2]))
		elif word == 'play_noise':
			assert rest[1] == 'no_keyoff'
			play(None, int(rest[0]), int(rest[2]))
		else:
			raise ValueError(line)
	e['end'] = at
	return e


def _number(e, name):
	"""The number of a sample in the effect's own list; it stands there only if a note uses it."""
	if name not in e['sounds']:
		e['sounds'].append(name)
	return e['sounds'].index(name)


def course(e, ticks):
	"""[(name of the sound or None, pitch or clock of the noise, gain, volume 0 to 255, starts)] for each tick. Slides reach their value in their last tick, glides step from the note's first tick on."""
	notes = {n['at']: n for n in e['notes']}; vols = {}
	for t, over, v in e['volume']: vols.setdefault(t, []).append((over, v))
	out, pitch, vol, slide, now = [], 0, 0.0, None, None
	for t in range(ticks):
		at = t
		if e.get('loop') is not None and t >= e['end']: at = e['loop'] + (t - e['loop']) % (e['end'] - e['loop'])
		if at >= e['end']: break
		start = False
		if at in notes:
			now = notes[at]; start = not now.get('tied') and (t == at or at > 0)
			if 'glide' not in now: pitch = now['pitch']
		g = now.get('glide')
		if g: pitch = min(pitch + g, now['pitch']) if g > 0 else max(pitch + g, now['pitch'])
		for over, v in vols.get(at, ()):
			if over: slide = (vol, v, over, 0)
			else: vol, slide = float(v), None
		if slide:
			a, b, over, k = slide; k += 1; vol = a + (b - a) * k / over; slide = (a, b, over, k) if k < over else None
		s = now['sound']
		out.append((None if s is None else e['sounds'][s], pitch, now['gain'], vol, start))
	return out


def of_rows(s):
	"""The rows of form_pieces.py (1 to 16 ticks, volume and pitch each kept, set, or going in a line to a value) as a voice. s["rows"]: [(sound, scale, [[ticks, kind, volume, kind, pitch]])]"""
	e = dict(tick_us=int(round(s['tick'] * 1000)), end=0, loop=None, sounds=[], notes=[], volume=[]); at = 0
	for i, (sound, scale, rows) in enumerate(s['rows']):
		gain = max(1, min(127, int(np.ceil(127 * min(scale['peak'], 1))))); k = scale['peak'] * 127 / gain; vol = pitch = None		# level = volume / 255 * peak
		e['sounds'] += [sound] if sound not in e['sounds'] else []; number = e['sounds'].index(sound); first = True
		for l, vk, v, pk, p in rows:
			v2 = min(255, int(round(v * k)))
			if vk == 1: e['volume'].append([at, 0, v2])
			elif vk == 2: e['volume'].append([at, l, v2])
			if pk == 1 or first: e['notes'].append(dict(at=at, sound=number, pitch=p, gain=gain, **({} if first else {'tied': True})))
			elif pk == 2 and p != pitch:
				g = -(-abs(p - pitch) // l); parts = [(l, p)] if g <= 255 else []
				if not parts:		# steeper than a glide can go: set in every tick
					for t in range(l): e['notes'].append(dict(at=at + t, sound=number, pitch=int(round(pitch + (p - pitch) * (t + 1) / l)), gain=gain, tied=True))
				else: e['notes'].append(dict(at=at, sound=number, pitch=p, gain=gain, glide=g if p > pitch else -g, tied=True))
			pitch = p
			first = False; at += l
	e['end'] = at; e['notes'].sort(key=lambda x: x['at'])
	return e


def fine(form):
	"""A voice on a grid of half a millisecond: names of the sounds, pitch, level (1 = volume 63 at gain 127), new starts."""
	if form.raw: return form.raw
	e = form.voices[0]
	k, c = int(round(e['tick_us'] / 1000 / FINE)), course(e, e['end'])
	return ([x[0] for x in c for _ in range(k)], np.repeat([float(x[1]) for x in c], k), np.repeat([(int(x[3]) * 64 >> 8) / 63 * x[2] / 127 for x in c], k), [i * k for i, x in enumerate(c) if x[4]])


def again(form, tick, cents, decibels, tied, tail=.02):
	"""tick in ms. tied: True = a sample follows without a new start."""
	names, pitch, level, starts = fine(form)
	k = int(round(tick / FINE))
	n = max(1, int(round(len(names) / k)))
	pad = max(0, n * k - len(names))
	names, pitch, level = names + [names[-1]] * pad, np.pad(pitch, (0, pad), 'edge'), np.pad(level, (0, pad))
	pick = [max(dict.fromkeys(names[i * k:i * k + k]), key=names[i * k:i * k + k].count) for i in range(n)]
	begins = {int(round(s / k)) for s in starts}
	P = np.array([np.exp(np.log(np.maximum(pitch[i * k:i * k + k], 1)).mean()) for i in range(n)])
	L = np.array([np.sqrt((level[i * k:i * k + k] ** 2).mean()) for i in range(n)])
	n = min(n, np.nonzero(L > L.max() * tail)[0][-1] + 1)
	made, keys, a = [], [], 0
	for b in range(1, n + 1):
		if b < n and pick[b] == pick[a] and b not in begins: continue
		w = pick[a]
		made.append((sources.Source(w or 'quiet', np.zeros(16), True, np.round(P), L, noisy=w is None or 'noise' in w, speed=None if w else np.round(P).astype(int)), a, b, cents, decibels))
		keys.append(a in begins)
		a = b
	lines, piece = [], 0
	for line in sequence.bytecode(made):
		if line == 'keyon_next_note':
			piece += 1
			if tied or not keys[piece]: continue
		lines.append(line)
	return Form([of_orders(lines, int(tick * 1000))], form.samples)


def from_sheet(sheet):
	"""A sheet laid out over steps of half a ms (FINE), sample, pitch and level for each: the raw form that `again` fits anew. It has no orders
	of its own yet."""
	steps, now, starts = sheet['steps'], {}, []
	size = int(round(steps[-1][0] / FINE))
	names, pitch, level = [None] * size, np.zeros(size), np.zeros(size)
	for (t, changes), after in zip(steps, [s[0] for s in steps[1:]] + [steps[-1][0]]):
		a, b, now = int(round(t / FINE)), int(round(after / FINE)), {**now, **changes}
		if changes.get('on') and a < size: starts.append(a)
		noise = now.get('noise')
		for i in range(a, min(b, size)): names[i], pitch[i], level[i] = None if noise is not None else 'h' + now['wave'], now['pitch'] if noise is None else noise, now['volume'] / 63 * now['gain'] / 127
	return Form([{'tick_us': 2000, 'loop': None, 'sounds': []}], {'h' + k: {'brr': w['brr'], 'round': 'h' + k if w['loop'] is not None else None, 'loop': w['loop'] or 0} for k, w in sheet['waves'].items()}, (names, pitch, level, starts))
