# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Gives every sound of a song one of the eight voices of the chip.

Where a voice has to end a drum that still rings but is no longer needed, or a sound has to give way, it is the one that is heard least (stems.py). What sounds over the round's end keeps its voice at the
round's beginning. As there is more than one way, many are tried, and the best is taken.
"""
import collections, copy, random
import arrange

VOICES = 8
TRIES = 200


class Placed:
	"""channels [[Voice, ...]]; losses [(what happens, (track, ...), step, ms, dB that are missing at the worst moment)]"""
	def __init__(self): self.channels, self.losses, self.moved = [[] for _ in range(VOICES)], [], 0


def missing(v, step, end, wait, need):
	"""dB that are missing if this voice falls silent from one step to another."""
	worst = 0
	for p in v.parts:
		last = min(end * wait, p.start * wait + 1000 * (p.until + p.since) if hasattr(p, 'hit') and p.what[0] == 'drum' else p.end * wait)
		if last > step * wait: worst = max(worst, need.most(p.tracks[0], step * wait, last))
	return worst


def once(voices, stop, cut, wait, need, homes, blocked, chance):
	out = Placed()
	channels, period = out.channels, stop - cut
	home = lambda v: min(homes[t] for t in v.tracks)
	pairs = {(v.start, v.what, v.tracks): None for v in voices if v.start < cut < v.end}		# what sounds over the round's beginning: its voice
	starts = collections.defaultdict(list)
	for v in voices: starts[home(v)].append(v.start)
	def next_home(c, step): return min((s for s in starts[c] if s > step), default=1 << 30)
	over = [0] * VOICES			# (steps for which what began before the round's end goes on at its beginning)
	def free(c, v):
		if v.start >= cut and v.start < cut + blocked[c]: return False
		return not channels[c] or channels[c][-1].end <= v.start
	for v in voices:
		v = copy.copy(v)
		able = [c for c in range(VOICES) if free(c, v)]
		twin = pairs.get((v.start - period, v.what, v.tracks)) if v.end > stop else None
		if able:
			def cost(c):
				last = channels[c][-1] if channels[c] else None
				ringing = max(0, last.ring - v.start) if last else 0
				soon = max(0, v.end - next_home(c, v.start)) if c != home(v) else 0
				follows = bool(last and last.end == v.start and last.tracks == v.tracks and v.what[0] not in ('drum', 'mix'))
				return (c != twin if twin is not None else 0, chance.random() < .1, c != home(v), not follows, soon > 0, ringing > 0, -min(next_home(c, v.start), stop))
			c = min(able, key=cost)
			if twin is not None and c != twin: out.moved += 1
		else:
			choice = [(missing(v, v.start, v.end, wait, need), -1)]
			for c in range(VOICES):
				if v.start >= cut and v.start < cut + blocked[c]: continue
				choice.append((missing(channels[c][-1], v.start, channels[c][-1].end, wait, need), c))
			db, c = min(choice)
			gone = v if c < 0 else channels[c][-1]
			out.losses.append(('left out' if c < 0 else 'cut short', gone.tracks, v.start, (gone.end - v.start) * wait, round(db, 1)))
			if c < 0: continue
		if channels[c] and channels[c][-1].ring > v.start:
			last = channels[c][-1]
			last.ring, last.end = v.start, min(last.end, v.start)
			last.levels = [l for l in last.levels if l[0] < v.start]
			if last.start == v.start: channels[c].pop()
		channels[c].append(v)
		if (v.start, v.what, v.tracks) in pairs: pairs[v.start, v.what, v.tracks] = c
		if v.end > stop: over[c] = max(over[c], v.end - stop)
	return out, over


def uneven(channels, stop, cut):
	"""Steps behind the round's beginning until every voice has begun something: only then nothing is left of what it did before for the first time. A voice that did the same before the round's end does not count."""
	out = 0
	for c in channels:
		last = lambda step: next(((v.what, v.levels[-1][1:]) for v in reversed(c) if v.start < step), None)
		if last(cut) != last(stop): out = max(out, next((v.start for v in c if v.start >= cut), stop) - cut)
	return out


def place(voices, stop, cut, wait, need):
	homes = arrange._homes(voices)
	best = None
	chance = random.Random(1)
	for k in range(TRIES):
		blocked = [0] * VOICES
		for _ in range(4):
			found, over = once(voices, stop, cut, wait, need, homes, blocked, chance if k else Never())
			if over == blocked: break
			blocked = over
		else: continue
		late = uneven(found.channels, stop, cut) * wait // 4000		# (up to 4 s do no harm)
		worth = sum(l[4] for l in found.losses if l[4] >= 1), len(found.losses), late, found.moved, k
		if best is None or worth < best[0]: best = worth, found
		if worth[1:3] == (0, 0): break
	return best[1]


class Never:
	def random(self): return 1.
