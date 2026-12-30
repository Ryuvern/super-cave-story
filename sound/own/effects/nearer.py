# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Nearer forms of the sound effects that players hear most, or whose forms from forms/ are furthest from the original. They take the place of the forms that forms/forms.py makes for them.

	over(facts)		facts = {"samples": {name: {bytes, round, round_at, brr}}, "effects": {number: {"one": [voice], "two": [voice, voice]}}}: the same with PLANS carried out
	made(number, facts)	-> (voice, samples) of one effect

What the forms of forms/ lack is the original's coarseness: it rounds every product to whole numbers of 8 bits, and it reads its waves of 256 steps 22,050 times a second without smoothing. The steps of a soft tone are
as loud as its overtones, and what lies above 11 kHz is folded back. An ideal wave has neither, and the ear hears that at once (most plainly in the letter sound, `msg`).
So all samples here are drawn by the original's own arithmetic, never by an ideal wave. Five kinds:

	rounds		one round of the tone (or some, if one is not a whole number of samples) as the original computes it at a chosen loudness. How much rounding is in it depends on that loudness, so it can be drawn
			in several, each for its part of the way. The score gives level and pitch: 100 to 300 bytes
	start		the original itself for the first moments, and then the form of forms/, or rounds. The first 40 to 100 ms decide what a sound is, and an effect that is asked for again and again is never heard further
	loop		an endless effect: all of its round
	falls		two parts of an effect together, a tone and noise: a round for each time that the tone falls, with the noise that sounds just then on it, and the noise of the form of forms/ when the tone has ended
	beats		two tones that beat against each other: rounds of the first one alone, and the score says the beats

Every plan is a few numbers, and the same numbers always give the same bytes. They are chosen by the gain for the ear, weighted by how often a player hears the effect, for every byte of the
sound memory and the ROM, so that every song keeps the room that it needs."""
import os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path: sys.path.insert(0, HERE)
import numpy as np
import recordings, score				# (recordings.py shows the way to sfx/ and music/)
import native, pixtone, sources
import convert as original				# (sfx/convert.py)
TREBLE = 18						# dB of treble at most that are given back for the chip's smoothing
STEP = pixtone.RATE / 500				# samples of the original in a step of 2 ms
POWER = {k: 1 / 3 for k in range(6)} | {0: 1 / 2, 4: 1}		# mean square of the original's waves at loudness 1
SOFT = 1.2						# drawn softer than this of 128 a wave would be nothing but steps


def rounds(levels, cycles=1, rate=22050, drawn=None, pieces=1, twice=None): return {'kind': 'rounds', 'levels': levels, 'cycles': cycles, 'rate': rate, 'drawn': drawn, 'pieces': pieces, 'twice': twice}


def start(rate, steps, then=None): return {'kind': 'start', 'rate': rate, 'steps': steps, 'then': then}


def loop(samples): return {'kind': 'loop', 'samples': samples}


def falls(rounds, noise, cents, hush=()): return {'kind': 'falls', 'rounds': rounds, 'noise': noise, 'cents': cents, 'hush': hush}


def beats(rounds, within, floor, cents): return {'kind': 'beats', 'rounds': rounds, 'within': within, 'floor': floor, 'cents': cents}


PLANS = {
	1: rounds(2, 1, 22050, .7),					# menu_move
	2: start(24000, 26, rounds(3, 1, 22050, None, 2)),	# msg
	5: rounds(1, 1, 22050, .8),					# menu_prompt
	14: rounds(2, 1, 28000, 1.2),					# get_xp
	18: rounds(1, 2, 28000, 1.2),					# menu_select
	23: rounds(3, twice=33),					# thud: (it drops to a third in step 34. A step later that comes where the wave crosses its middle, as in the original; without the step that is played twice it would be a click at one moment of three)
	45: start(32000, 12, rounds(2, 3)),			# xp_bounce
	46: start(24000, 20),							# ironh_shot_fly
	50: beats([(0, 64, 19, 0), (98, 32, 3, 112)], 1.8, .065, 15),		# enemy_squeak
	52: start(64000 / 3, 14),						# enemy_hurt_big
	55: start(64000 / 3, 40),						# enemy_squeak2
	57: start(64000 / 3, 40),						# enemy_damage
	58: loop(1776),								# propellor
	70: falls([(23, 80, 31)], 45, 12),				# expl_small: (its first fall is that of the form of forms/)
	71: falls([(0, 128, 16), (45, 64, 46), (55, 96, 72)], 90, 10, [45, 55]),	# little_crash: (its second fall has two: in one alone the noise would come almost three times too fast at first)
	114: start(24000, 40),						# core_hurt
	117: start(64000 / 3, 24),					# nemesis_fire
}


# ---- Samples and voices ------------------------------------------------------------------------------------------------

def packed(data, again=None):
	"""The chip's blocks. again: the sample at which its round begins; None: it ends."""
	return bytes(native.brr_encode(data, again)[0])


def entry(data, around=None, at=0): return {'bytes': len(data), 'round': around, 'round_at': at, 'brr': data.hex()}


def voice(rows, sounds, again=None):
	"""rows: [(which sound, pitch, loudness, it begins)] for each step of 2 ms."""
	return {'tick_us': 2000, 'end': len(rows), 'loop': again, 'sounds': sounds, 'notes': [{'at': k, 'sound': s, 'pitch': p, 'gain': 127, **({} if begins else {'tied': True})} for k, (s, p, _, begins) in enumerate(rows)],
		'volume': [[k, 0, 255 * l] for k, (_, _, l, _) in enumerate(rows)]}


# ---- Rounds of a tone --------------------------------------------------------------------------------------------------

def drawn_rounds(n, plan):
	"""Effect n, which has one part, a tone: rows and samples."""
	part, = original.played_parts(n, recordings.parts()[n])
	turns, loud = pixtone.pitch_factor(part), pixtone.volume_factor(part) * pixtone.envelope_factor(part) * part.main.level
	table, rows, sounds, samples = pixtone.WAVE_TABLE[part.main.wave], [], [], {}
	edges = [int(x) for x in np.linspace(0, part.samples, plan['pieces'] + 1)]
	for a, b in zip(edges, edges[1:]):
		weight = (loud[a:b] / part.main.level + 1e-6) ** 2
		turn = float((turns[a:b] * weight).sum() / weight.sum())		# (its pitch in the middle: the round is drawn for this one, and the score bends it)
		size = round(plan['cycles'] * pixtone.RATE / (part.hertz * turn))
		bounds = np.geomspace(loud[a:b].max() * 1.0001, max(SOFT, np.percentile(loud[a:b], 3)), plan['levels'] + 1)
		waves = []
		for above, below in zip(bounds, bounds[1:]):
			inside = np.flatnonzero((loud[a:b] <= above) & (loud[a:b] > below))
			if not len(inside): waves.append(None); continue
			wanted = loud[a:b][inside]
			wanted = float((wanted ** 2).sum() / wanted.sum()) * (plan['drawn'] or 1)
			at = a + (int(np.argmin(np.abs(loud[a:b] - wanted))) if plan['drawn'] else inside[int(np.argmin(np.abs(wanted - loud[a:b][inside])))])
			wave = table[pixtone.truncate(np.arange(size) * 256. * plan['cycles'] / size) & 255]
			for factor in (part.main.level, round(pixtone.volume_factor(part)[at] * 64), round(pixtone.envelope_factor(part)[at] * 64)): wave = pixtone.truncate(wave * factor / 64)
			if not wave.any(): waves.append(None); continue
			wave = wave / 128
			wide = max(16, int(np.ceil(size * plan['rate'] / pixtone.RATE / 16)) * 16)
			data, scale = sources.normalise(sources.compensate(sources.resample_loop(wave - wave.mean(), wide), TREBLE))
			waves.append((len(sounds), scale, float(loud[at]) if plan['drawn'] else wanted, wide * part.hertz * turn / plan['cycles'] / recordings.CHIP * 4096))
			name = f'round{n}' + 'abcdefgh'[len(sounds)]
			sounds.append(name)
			samples[name] = entry(packed(data, 0), name)
		for k in range(int(np.ceil(a / STEP)), int(np.ceil(b / STEP))):
			now = float(loud[max(a, int(k * STEP)):max(a + 1, min(b, int(k * STEP + STEP)))].mean())
			which = next((w for w, below in zip(waves, bounds[1:]) if w and now > below), next((w for w in reversed(waves) if w), None))
			if which is None: rows.append((rows[-1][0], rows[-1][1], 0., False)); continue
			s, scale, height, pitch = which
			rows.append((s, pitch * float(turns[min(int((k + .5) * STEP), part.samples - 1)]) / turn, now / height / scale, not rows))
	while rows[-1][2] < max(r[2] for r in rows) * .004: rows.pop()
	if plan['twice']: rows.insert(plan['twice'], rows[plan['twice']])
	return rows, sounds, samples


# ---- Rounds of effects with several parts ------------------------------------------------------------------------------

def course(part, steps):
	"""Hertz and loudness (of 128) of a part in the first so many steps."""
	turns, loud = pixtone.pitch_factor(part), pixtone.volume_factor(part) * pixtone.envelope_factor(part) * part.main.level
	hertz, height = [], []
	for k in range(steps):
		a, b = min(int(k * STEP), part.samples - 1), min(int(k * STEP + STEP), part.samples)
		hertz.append(float(turns[a:max(a + 1, b)].mean()) * part.hertz)
		height.append(float(loud[a:max(a + 1, b)].mean()) if k * STEP < part.samples else 0.)
	return np.array(hertz), np.array(height)


def drawn_at(parts, which, step, cycles, size):
	"""So many turns of part `which` as the original computes them in this step, together with whatever other `parts` sound there: (the round's blocks, by how much it is louder than it should be)"""
	at = min(int((step + .5) * STEP), parts[which].samples - 1)
	hertz = lambda p: p.hertz * pixtone.pitch_factor(p)[at]
	wide = round(cycles * pixtone.RATE / hertz(parts[which]))
	wave = np.zeros(wide)
	for p in parts:
		if at >= p.samples: continue
		if p.main.wave == pixtone.NOISE_WAVE: turn = np.pad((p.main.offset + np.cumsum(pixtone.pitch_factor(p)) * 256 * p.main.cycles / p.samples)[at:at + wide], (0, max(0, at + wide - p.samples)), 'edge')
		else: turn = np.arange(wide) * 256. * max(1, round(wide * hertz(p) / pixtone.RATE)) / wide + p.main.offset
		one = pixtone.WAVE_TABLE[p.main.wave][pixtone.truncate(turn) & 255]
		for factor in (p.main.level, round(pixtone.volume_factor(p)[at] * 64), round(pixtone.envelope_factor(p)[at] * 64)): one = pixtone.truncate(one * factor / 64)
		wave += one / 128
	wave = sources.resample_loop(wave - wave.mean(), size)
	data, scale = sources.normalise(sources.compensate(np.tile(wave, 3), TREBLE)[size:2 * size])
	return packed(data, 0), scale


def straight(values, near, unit, rows):
	"""The same course in as few straight lines as go between the limits `near`: fewer orders in the score."""
	plan, out, now, slope = {}, [], 0., 0.
	for k, what, x in score.lines(values, near, unit, 2 if unit > 1 else 3, 3, {k for k, r in enumerate(rows) if k and r[0] != rows[k - 1][0] or r[3]}): plan.setdefault(k, []).append((what, x))
	for k in range(len(values)):
		now += slope
		for what, x in plan.get(k, ()): now, slope = (float(x), 0.) if what == 'set' else (now, x)
		out.append(now)
	return out


def bent(rows, cents):
	off = 2 ** (cents / 1200)
	pitch = straight([r[1] for r in rows], [(min(r[1] / off, r[1] - 1), min(16383, max(r[1] * off, r[1] + 1))) for r in rows], 1, rows)
	return [(s, p, l, begins) for (s, _, l, begins), p in zip(rows, pitch)]


def fallen(n, plan, facts):
	"""Noise and a tone that falls several times. Each fall has its own round of the tone, with as much noise on it as there is just then; the score says pitch and loudness."""
	v, = facts['effects'][n]['one']
	older, parts = score.steps(v), original.played_parts(n, recordings.parts()[n])
	tone, end = next(k for k, p in enumerate(parts) if p.main.wave != pixtone.NOISE_WAVE), plan['noise']
	hertz = course(parts[tone], end)[0]
	loud = np.sqrt(sum(POWER[p.main.wave] * course(p, end)[1] ** 2 for p in parts))
	first = plan['rounds'][0][0]
	rows, sounds, samples = older[:first], v['sounds'][:1] if first else [], dict(facts['samples'])
	for (a, size, step), b in zip(plan['rounds'], [r[0] for r in plan['rounds'][1:]] + [end]):
		data, scale = drawn_at(parts, tone, step, 1, size)
		name = f'round{n}' + 'abcdefgh'[len(sounds)]
		rows += [(len(sounds), min(hertz[k] * size / recordings.CHIP * 4096, 16383), loud[k] / loud[step] / scale * (.3 if k in plan['hush'] else 1), k == 0) for k in range(a, b)]		# (hush: a new round is heard only at the end of its first step, and up to there the one before goes on at the new pitch)
		sounds.append(name)
		samples[name] = entry(data, name)
	rows += [(len(sounds), p, l, k == 0) for k, (_, p, l, _) in enumerate(older[end:])]
	return bent(rows, plan['cents']), [*sounds, v['sounds'][older[end][0]]], samples


def beaten(n, plan):
	"""Two tones side by side beat. A round that holds both would have to be as long as a beat; so the round is the first tone's alone, and the score says how loud both are together, in straight lines."""
	parts = original.played_parts(n, recordings.parts()[n])
	steps = -(-max(p.samples for p in parts) // int(STEP)) + 1
	hertz = np.mean([course(p, steps)[0] for p in parts], 0)
	turns = [np.cumsum(pixtone.pitch_factor(p)) * p.main.cycles / p.samples * 2 * np.pi for p in parts]
	height = [pixtone.volume_factor(p) * pixtone.envelope_factor(p) * p.main.level for p in parts]
	both = np.abs(sum(h * np.exp(1j * t) for h, t in zip(height, turns)))
	loud = [float(np.sqrt((both[int(k * STEP):int(k * STEP + STEP)] ** 2).mean())) if k * STEP < len(both) else 0. for k in range(steps)]
	while loud[-1] < max(loud) * .02: loud.pop()
	steps = len(loud)
	top, floor, off = max(loud) / 127, plan['floor'] * 127, 10 ** (plan['within'] / 20)
	near = [(max(0, min(l / off, l - floor)), min(127, max(l * off, l + floor))) for l in (l / top for l in loud)]
	loud = [max(l, 0) * top for l in straight([l / top for l in loud], near, 256, [(0, 0, 0, False)] * steps)]
	rows, sounds, samples = [], [], {}
	for (a, size, cycles, step), b in zip(plan['rounds'], [r[0] for r in plan['rounds'][1:]] + [steps]):
		data, scale = drawn_at(parts[:1], 0, step, cycles, size)
		name = f'round{n}' + 'abcdefgh'[len(sounds)]
		amplitude = height[0][int((step + .5) * STEP)]
		rows += [(len(sounds), min(hertz[k] * size / cycles / recordings.CHIP * 4096, 16383), loud[k] / amplitude / scale, k == 0) for k in range(a, b)]
		sounds.append(name)
		samples[name] = entry(data, name)
	return bent(rows, plan['cents']), sounds, samples


# ---- The original's first moments ----------------------------------------------------------------------------------------

def begun(n, plan, facts):
	"""The original itself, and behind it the form of forms/ or rounds: the sample ends in the other one's round, so there is no gap and no second key."""
	if plan['then']: rows, sounds, samples = drawn_rounds(n, plan['then'])
	else:
		v, = facts['effects'][n]['one']
		rows, sounds, samples = score.steps(v), v['sounds'], facts['samples']
	blocks = next(k for k in range(1, 10000) if k * 16 * 500 >= plan['rate'] * plan['steps'] - 500 and abs(k * 16 * 500 / plan['rate'] - round(k * 16 * 500 / plan['rate'])) < .01)
	steps = round(blocks * 16 * 500 / plan['rate'])
	x = recordings.sound(n)
	x = x[max(0, np.flatnonzero(np.abs(x) > np.abs(x).max() * recordings.QUIET)[0] - 8):][:steps * 64 + 400]
	data = sources.compensate(np.pad(recordings.slower(x, plan['rate']), (0, 32)), TREBLE)[:blocks * 16]
	data, scale = sources.normalise(data)
	data = bytearray(packed(data))
	data[-9] |= 3
	goes = rows[steps][0]
	into = sounds[goes]
	assert samples[into]['round'] == into, f'effect {n}: {into} has no round of its own to go on in'
	alone = next((k for k, r in enumerate(rows) if k >= steps and r[0] != goes or k > steps and r[3]), len(rows))		# up to here it goes on in that round by itself, and the score need not say it
	used = list(dict.fromkeys(r[0] for r in rows[alone:] if r[0] is not None))
	rows = [(0, plan['rate'] / recordings.CHIP * 4096, 1 / scale, k == 0) for k in range(steps)] + [(0, p, l, False) for _, p, l, _ in rows[steps:alone]] + [(None if s is None else used.index(s) + 1, p, l, begins) for s, p, l, begins in rows[alone:]]
	name, used = f'start{n}', [sounds[s] for s in used]
	out = {**{s: samples[s] for s in used}, **{samples[s]['round']: samples[samples[s]['round']] for s in used if samples[s]['round']}}
	around, skip = samples[into], samples[into]['round_at']
	if skip and into not in out: around, into, skip = entry(bytes.fromhex(around['brr'])[skip:], into + 'r'), into + 'r', 0		# (nobody hears what stands before its round)
	return rows, [name, *used], {**out, name: entry(bytes(data), into, skip), into: around}


def whole_round(n, plan):
	"""An endless effect. The score goes round behind the key, which goes down only once."""
	x = pixtone.render(recordings.parts()[n]) / 128
	data = sources.resample_loop(x, plan['samples'])
	data, scale = sources.normalise(sources.compensate(np.tile(data, 3), TREBLE)[len(data):2 * len(data)])
	name = f'round{n}a'
	return [(0, plan['samples'] * pixtone.RATE / len(x) / recordings.CHIP * 4096, 1 / scale, k == 0) for k in range(round(len(x) / STEP) + 2)], [name], {name: entry(packed(data, 0), name)}


# ---- In place of the forms of forms/ -------------------------------------------------------------------------------------

def made(n, facts):
	plan = PLANS[n]
	kind = plan['kind']
	rows, sounds, samples = begun(n, plan, facts) if kind == 'start' else fallen(n, plan, facts) if kind == 'falls' else drawn_rounds(n, plan) if kind == 'rounds' else beaten(n, plan) if kind == 'beats' else whole_round(n, plan)
	return voice(rows, sounds, 2 if plan['kind'] == 'loop' else None), samples


def over(facts):
	"""The facts of all forms (forms.py), with those effects replaced that have a plan here."""
	out = {'samples': dict(facts['samples']), 'effects': dict(facts['effects'])}
	for n in PLANS:
		v, samples = made(n, facts)
		out['samples'] |= samples
		out['effects'][n] = {'one': [v]}
	return out
