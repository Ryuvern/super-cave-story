# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Which sounds the original plays, how long each is needed, and which of them can share a voice.

A sound needs a voice from its beginning until nobody would hear any more whether it goes on: a note until its end, a drum until its rest is covered by the others (hearing.py, stems.py).
Where that makes more than eight at a time, sounds join, the ones first that relieve most for their bytes:

NOTES. One note holds the voice, others at the same place sound inside its time: from its beginning or later, to its end or shorter. The voice plays a round of a few cycles with all that sound now (sounds.py); when a
note comes or goes, or the balance changes, it goes on to another round. The chip does that at the end of the round, where every note begins its cycle, so it does not click, but the change comes up to LATE ms late.

DRUMS. Drums that begin together are one recording. Where a drum begins while another one is still heard, the voice of the first plays a recording of the second with the rest of the first in it.
"""
import collections, functools, math
import numpy as np
import arrange, samples, sounds
from original import decibels, drum_rate, level, program, sides

VOICES = 8
OVERALL = 63 / 128			# the level of a sound effect at full volume, so music and effects keep the original's balance
CLASS = samples.OCTAVE_CLASS
FINE, COARSE = 32, 16			# steps of a beat
LATE = 16				# ms that a note may come and go too late, at most (half of it on the average)
SOFT = -45				# dB beside the loudest note of a round from which on a note is left out
TOP = .97				# of the chip's largest level, for a voice alone


# ---- The sounds of a song -------------------------------------------------------------------------------------------------

def voices_of(player, song, roles, need, stop):
	"""Every sound from the song's beginning to the step `stop`, as ../arrange.py's Voice; the unit of time is the song's step. Notes may last over `stop`."""
	out, following = [], {}
	for n in song.notes:
		if n.start >= stop: continue
		levels, before = [], None
		for i, state in enumerate(zip(n.volumes, n.pans)):
			if state != before:
				left, right = sides(state[1])
				levels.append((n.start + i, level(state[0]) * left, level(state[0]) * right))
				before = state
		end = n.start + n.length
		v = arrange.Voice(n.start, end, end, ('wave', n.wave, n.key, n.tune), levels, (n.track,), roles.priority(n.track, n.start))
		v.note, v.parts = n, [v]
		out.append(v)
	for h in reversed(song.hits):
		cut = following.get(h.drum, 1 << 30)
		following[h.drum] = h.start
		if h.start >= stop: continue
		lasts = 1000 * sounds.quiet_from(player.drums[h.drum], 50) / drum_rate(h.key)
		natural = h.start * song.wait + lasts
		until = need.until(8 + h.drum, h.start * song.wait, min(natural, cut * song.wait))
		left, right = sides(h.pan)
		v = arrange.Voice(h.start, max(h.start + 1, math.ceil(until / song.wait - .05)), min(math.ceil(natural / song.wait), cut), ('drum', h.drum, h.key),
			[(h.start, level(h.volume) * left, level(h.volume) * right)], (8 + h.drum,), arrange.DRUM_PRIORITY[h.drum])
		v.end = min(v.end, v.ring)
		v.hit, v.until, v.since, v.parts = h, max(until / 1000 - h.start * song.wait / 1000, .02), 0, [v]
		out.append(v)
	return sorted(out, key=lambda v: (v.start, -v.priority))


def around(voices, song, stop):
	"""How many voices are needed in each step up to `stop`, in the first pass and in the later ones, whichever is more. What lasts longer than `stop` goes on at the round's beginning."""
	begin = stop - (song.loop_end - song.loop_start)
	first = arrange.demand(voices, stop)
	again = arrange.demand([v for v in voices if v.start >= begin], stop + 400)
	later = again[:stop].copy()
	n = min(400, stop - begin)
	later[begin:begin + n] += again[stop:stop + n]
	# What crosses the round's beginning in the first pass comes again before `stop` and is counted there.
	first[begin:] = np.maximum(first[begin:], later[begin:])
	return first


# ---- Notes that share a voice ------------------------------------------------------------------------------------------------

@functools.lru_cache(None)
def fit(members, most):
	"""(cycles of the holding note, turns of each other one) in a round of at most `most` cycles: as near to their pitches as sounds.CENTS, or twice that if the round would be too long. None: too far beside."""
	if not members: return 1, ()
	for cents in (sounds.CENTS, 2 * sounds.CENTS):
		found = sounds.together((0, *members), cents)
		if found and found[0] <= most: return found[0], tuple(found[1][1:])
	return None


def drifting(semitones): return semitones % 12 == 0


def above(n, a):
	"""Semitones from note a to n. Same keys and octaves: whole numbers, their beat is walked. Else with what the original's tuning adds, if that is more than 3 cents."""
	k = n.key - a.key
	real = 12 * math.log2(program.pitch(n) / program.pitch(a))
	return k if drifting(k) or abs(real - k) < .03 else round(real, 2)


def course(parts, wait, grain=1):
	"""What a voice plays that holds parts[0] and has the others in it: [(ms from its beginning, state), ...], or None if they do not go together.
	grain: dB in which the balance is told.
	state: for each other note None (silent) or (dB beside the holder, how far it has drifted in its own cycles)."""
	a = parts[0].note
	hertz = program.pitch(a)
	loud = [decibels(x) for x in a.volumes]
	rows = []
	for v in parts[1:]:
		n = v.note
		at = n.start - a.start
		if at < 0 or at + n.length > a.length: return None
		if any(p != a.pans[at + i] for i, p in enumerate(n.pans)): return None
		db = [grain * round((decibels(x) - loud[at + i]) / grain) for i, x in enumerate(n.volumes)]
		if max(db) > 14: return None
		rows.append((at, n, [None if x < SOFT else x for x in db]))
	still = [tuple(db[s - at] if 0 <= s - at < n.length else None for at, n, db in rows) for s in range(a.length)]
	moments = {0.}
	for s in range(1, a.length):
		if still[s] != still[s - 1]: moments.add(float(s * wait))
	most = max(1, int(LATE / 1000 * hertz)) if len(moments) > 1 else 99
	seconds = a.length * wait / 1000
	drift = []
	for at, n, _ in rows:
		k = n.key - a.key
		if not drifting(k): drift.append(None); continue
		d = program.pitch(n) - hertz * 2 ** (k / 12)
		steps = FINE if abs(d) * n.length * wait / 1000 <= .4 else COARSE
		drift.append((d, steps, at * wait / 1000))
		if d: moments |= {1000 * (at * wait / 1000 + (i + .5) / steps / abs(d)) for i in range(int(abs(d) * n.length * wait / 1000 * steps + .5))}
	out = []
	for t in sorted(moments):
		if t >= 1000 * seconds - 4: break
		now = still[min(int(t / wait + 1e-6), a.length - 1)]
		state = tuple(None if x is None else (x, 0. if d is None else round(round(d[0] * (t / 1000 - d[2] + 1e-7) * d[1]) / d[1] % 1, 5)) for x, d in zip(now, drift))
		there = tuple(above(n, a) for (_, n, _), x in zip(rows, now) if x is not None)
		if fit(there, most) is None: return None
		if not out or state != out[-1][1]: out.append((t, state))
	return out


def cast(parts):
	"""The voices of the notes in a round: ((wave, class of its octave, semitones above the holder), ...), the holder first."""
	a = parts[0].note
	return tuple((v.note.wave, CLASS[min(v.note.key // 12, 7)], above(v.note, a)) for v in parts)


def shape(who, state, most):
	"""What sounds in a round: ((wave, class, semitones, dB, phase), ...) without what is silent, and (cycles, turns)."""
	there = tuple((*w, *x) for w, x in zip(who[1:], state) if x is not None)
	return there, fit(tuple(x[2] for x in there), most)


def patience(v, wait):
	"""Cycles that a round of this voice may have: few if notes come and go in it."""
	changes = len({tuple(x and x[0] for x in s) for _, s in v.course}) > 1
	return max(1, int(LATE / 1000 * program.pitch(v.parts[0].note))) if changes else 99


@functools.lru_cache(None)
def highest(player, first, there, cycles, turns):
	"""The peak of a round, the holder alone being about 1."""
	members = [(*first, cycles, 1.)] + [(w, o, t, 10 ** (db / 20)) for (w, o, _, db, _), t in zip(there, turns)]
	return float(np.abs(sounds.round_of(player, members, cycles, 64, 200, [0] + [x[4] for x in there])).max())


def notes_together(player, a, b, wait, grain=1):
	"""The voice that plays both, or None. a holds."""
	parts = a.parts + b.parts
	if b.start < a.start or b.end > a.end or len(parts) > 6: return None
	way = course(parts, wait, grain)
	if way is None: return None
	who = cast(parts)
	v = arrange.Voice(a.start, a.end, a.end, ('chord', who), a.levels, a.tracks + b.tracks, max(a.priority, b.priority))
	v.parts, v.note, v.course = parts, a.note, way
	most = patience(v, wait)
	loudest = max(max(l[1:]) for l in a.levels) * OVERALL
	for s in {s for _, s in way}:
		there, (cycles, turns) = shape(who, s, most)
		if loudest * highest(player, who[0][:2], there, cycles, turns) > TOP: return None
	return v


def note_price(vs, wait, each=8):
	"""About how many bytes the rounds of these voices take. each: what a sound more is worth in bytes besides."""
	top = max(v.note.key for v in vs)
	length = min(32000 / samples.key_pitch(top), 256)
	rounds = {}
	for v in vs:
		most = patience(v, wait)
		for _, s in v.course:
			there, (cycles, _) = shape(v.what[1], s, most)
			rounds[there] = max(64, cycles * length) * 9 / 16
	return sum(rounds.values()) + each * len(rounds)


# ---- Drums that share a voice --------------------------------------------------------------------------------------------------

def hit_level(h): return decibels(h.volume)


def rest(v, seconds, until=1e9):
	"""The drums of a voice so many seconds after its beginning, as far as they are still needed then; until: s from there on at which all of them are over."""
	out = []
	for p in v.parts:
		q = arrange.Voice(p.start, p.end, p.ring, p.what, p.levels, p.tracks, p.priority)
		q.hit, q.until, q.since = p.hit, min(p.until - seconds, until), p.since + seconds
		if q.until > .004: out.append(q)
	return out


def drums_together(a, b, wait):
	"""The voice that plays b and what is still needed of a, from b's beginning on, or None."""
	parts = rest(a, (b.start - a.start) * wait / 1000) + rest(b, 0)
	if len({p.hit.pan for p in parts}) > 1 or len(parts) > 4: return None
	return assemble(parts, b.start, wait) if parts else None


def up_to(v, step, wait):
	"""The voice, over at this step."""
	out = arrange.Voice(v.start, step, step, v.what, v.levels, v.tracks, v.priority)
	out.parts = rest(v, 0, (step - v.start) * wait / 1000) or v.parts[:1]
	for p in out.parts: p.end = min(p.end, step)
	first = out.parts[0]
	if len(out.parts) > 1: out = assemble(out.parts, v.start, wait); out.end = out.ring = step
	elif first.since > 0 or v.what[0] == 'mix': out.what = 'mix', ((first.hit.drum, first.hit.key, 0, round(1000 * first.since)),)
	out.hit, out.until, out.since = out.parts[0].hit, out.parts[0].until, out.parts[0].since
	return out


def assemble(parts, start, wait):
	"""The voice that plays these drums from this step on; p.since: s that a drum has already sounded then, p.until: s for which it is still needed. First in the list: the one whose plain recording goes on behind the others."""
	parts = sorted(parts, key=lambda p: (-p.until * drum_rate(p.hit.key) if len({q.hit.key for q in parts}) == 1 else -p.until, p.hit.drum))
	base = parts[0]
	what = 'mix', tuple((p.hit.drum, p.hit.key, round(hit_level(p.hit) - hit_level(base.hit)), round(1000 * p.since)) for p in parts)
	end = max(start + 1, *(p.end for p in parts))
	v = arrange.Voice(start, end, max(base.ring, end), what, [(start, *base.levels[0][1:])], tuple(t for p in parts for t in p.tracks), max(p.priority for p in parts))
	v.parts, v.hit, v.until, v.since = parts, base.hit, base.until, base.since
	return v


def drum_price(vs, each=8):
	first = vs[0].what[1][0]
	seconds = max(max((p.until for p in v.parts[1:]), default=0) for v in vs)
	return seconds * drum_rate(first[1]) * sounds.class_of(*first[:2]) * 9 / 16 + 52 + each


# ---- Which ones join -----------------------------------------------------------------------------------------------------------------

def fewer(player, voices, song, stop, each=8, grain=1, limit=VOICES):
	"""Joins sounds until no more than `limit` voices are needed anywhere, or nothing is left to join. Returns (voices, {what: bytes})."""
	spent, wait, begin = {}, song.wait, stop - (song.loop_end - song.loop_start)
	tried = {}
	def pair(a, b):
		key = id(a), id(b)
		if key not in tried: tried[key] = (a, b, notes_together(player, a, b, wait, grain) if a.what[0] in ('wave', 'chord') else drums_together(a, b, wait))
		return tried[key][2]
	while True:
		over = np.maximum(around(voices, song, stop) - limit, 0)
		if not over.any(): break
		over = np.concatenate([over, over[begin:begin + 400]])			# (behind the round's end it begins again)
		near = np.concatenate([[0], np.cumsum(over > 0)])
		clip = lambda x: min(x, len(near) - 1)
		some = [v for v in voices if near[clip(v.end)] > near[v.start]]
		kinds = collections.defaultdict(list)
		tones = [v for v in some if v.what[0] in ('wave', 'chord')]
		hits = [v for v in some if v.what[0] in ('drum', 'mix')]
		for mine in (tones, hits):
			for a in mine:
				for b in mine:
					if a is b or not a.start <= b.start < a.end or near[clip(min(a.end, b.end))] == near[b.start]: continue
					if a.start == b.start and mine is hits and id(a) > id(b): continue
					if mine is tones and (b.end > a.end or a.start == b.start and a.end == b.end and (a.note.key, a.note.track) > (b.note.key, b.note.track)): continue
					v = pair(a, b)
					if v: kinds[v.what].append((int(near[clip(min(a.end, b.end))] - near[b.start]), a, b, v))
		best = None
		for what, rows in kinds.items():
			dear = 40 if what in spent and what[0] == 'mix' else note_price([r[3] for r in rows], wait, each) if what[0] == 'chord' else drum_price([r[3] for r in rows], each)
			worth = sum(r[0] for r in rows) / dear
			if best is None or worth > best[0]: best = worth, what, rows, dear
		if best is None: break
		_, what, rows, dear = best
		spent[what] = spent.get(what, 0) + dear
		gone, new = set(), []
		for _, a, b, v in sorted(rows, key=lambda r: -r[0]):			# (two pairs may want the same sound)
			if id(a) in gone or id(b) in gone: continue
			gone |= {id(a), id(b)}
			new.append(v)
			if a.start < b.start and what[0] == 'mix':
				first = up_to(a, b.start, wait)
				new.append(first)
		voices = [v for v in voices if id(v) not in gone] + new
	return sorted(voices, key=lambda v: (v.start, -v.priority)), spent
