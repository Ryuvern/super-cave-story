# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Memory by section: sounds that are never needed at the same time take turns in one place of the sound memory. samples.py asks for it when a song is too big otherwise.

	found = turns.share(pieces, first, wide, begin, top)	pieces: samples.Piece with `data` and `spans` (when a voice reads them, through the intro and PASSES rounds); first, wide: length of the intro and of the
								round, in steps; begin, top: the free place. None = it does not go in that way
	found.once, found.again		the loads as Pieces, in the order in which they are sent: those that come once, and those that come again in every round
	found.before			so many of the first ones must be there before the first note
	found.end			the first free byte

HOW
- A sound keeps its address for the whole song, for the list of samples says where it is. Two sounds may lie over each other if there is always time between them: the old one has been silent for LEFT steps, the new one
  is on its way (SENT bytes a step) and lies there EARLY steps before its note.
- Where they lie: one after the other each sound gets the lowest place where it meets nobody who is needed at the same time. In which order is tried out, TRIES times with fixed dice; of those that fit, the one that sends the
  fewest bytes in a round wins.
- The loads follow from that. In the round they are those of the second pass: in the first pass some sounds lie there already from the intro, then the same bytes are written once more over themselves, which nobody hears.
- At the end everything is played through on paper (`proof`), with the loads one behind the other as they are really sent: a place that is not proved is not taken."""
import bisect, random

SENT, LEFT = 36, 10			# (samples.py puts its own in here) bytes in a step beside a song, steps for which nobody may write over a sound that a voice has left
EARLY = 65				# steps that a sound lies there before its note: the game may stay away for 130 ms and nobody hears it
PASSES = 4
TRIES = 600


class Found: pass


def lead(piece): return EARLY + -(-3 * len(piece.data) // (2 * SENT)) + 8		# (half as long again as it takes: other loads may be in front of it)


def meet(a, b):
	"""Do two rows of spans meet?"""
	i = j = 0
	while i < len(a) and j < len(b):
		if a[i][0] < b[j][1] and b[j][0] < a[i][1]: return True
		if a[i][1] < b[j][1]: i += 1
		else: j += 1
	return False


def wanted(piece):
	"""When its place belongs to a sound: from the beginning of its way there until it has faded."""
	out = []
	for a, b in piece.spans:
		a, b = a - lead(piece), b + LEFT
		if out and a <= out[-1][1]: out[-1][1] = max(b, out[-1][1])
		else: out.append([a, b])
	return out


def placed(order, foes, begin, limit):
	"""{piece: address}, each at the lowest place where it meets no foe, or None."""
	at = {}
	for p in order:
		here = begin
		for a, b in sorted((at[q], at[q] + len(q.data)) for q in foes[p] if q in at):
			if a - here >= len(p.data): break
			here = max(here, b)
		if here + len(p.data) > limit: return None
		at[p] = here
	return at


def loads(pieces, at, over, first, wide):
	"""(once, again): [(must, after, piece, span)] in the order of `must`. They are sent in one row, first all that come once."""
	line = sorted((a, b, k) for k, p in enumerate(pieces) for a, b in p.spans)
	intact, busy, events = set(), {}, []			# pieces that lie there whole; {piece: end of its last use}
	for a, b, k in line:
		p = pieces[k]
		if p not in intact:
			events.append((a - EARLY, max([busy[q] + LEFT for q in over[p] if q in busy], default=0), p, (a, b)))
			intact -= set(over[p])
			intact.add(p)
		busy[p] = max(b, busy.get(p, 0))
	steady = [(must - wide, max(after - wide, 0), p, s) for must, after, p, s in events if first + wide <= must < first + 2 * wide]
	names = {(must, id(p)) for must, _, p, _ in steady}
	once = [e for e in events if e[0] < first or e[0] < first + wide and (e[0], id(e[2])) not in names]
	return once, steady


def proof(pieces, at, over, once, again, first, wide, before, twice=()):
	"""Are all the notes of PASSES rounds right, if `before` loads are there at the beginning and the others are sent one behind the other? twice: pieces that the first round brings once more over themselves (sooner)."""
	writes, now = {p: [] for p in pieces}, 0.0			# {piece: [(from, to)]}
	for k, (must, after, p, _) in enumerate(once + [(must + r * wide, after + r * wide, p, s) for r in range(PASSES - 1) for must, after, p, s in again]):
		if k < before: writes[p].append((-1 << 20, -1 << 20)); continue
		begin = max(now, after)
		now = begin + len(p.data) / SENT
		if now > must and not (p in twice and len(once) <= k < len(once) + len(again)): return False
		writes[p].append((begin, now))
	end = first + (PASSES - 1) * wide
	for p in pieces:
		others = sorted(w for q in over[p] for w in writes[q])
		mine = [w[1] for w in writes[p]]
		for a, b in p.spans:
			if a >= end - EARLY: break
			k = bisect.bisect_right(mine, a) - 1
			if k < 0: return False
			for x, y in others:
				if x >= b + LEFT: break
				if y > writes[p][k][0] and y > -1 << 20 or x == y == writes[p][k][0]: return False		# (two of those that come before the first note lie over each other, or somebody has written over it)
	return True


def share(pieces, first, wide, begin, top, least=False):
	"""least: not the first way that fits in, but the one that needs the fewest bytes (for people who ask how small a song can be)."""
	dice, best = random.Random(1), None
	pieces = sorted(pieces, key=lambda p: (-len(p.data), p.name))
	own = {p: wanted(p) for p in pieces}
	foes = {p: [q for q in pieces if q is not p and meet(own[p], own[q])] for p in pieces}
	limit = top
	for n in range(TRIES):
		order = pieces if not n else sorted(pieces, key=lambda p: -len(p.data) * dice.uniform(.4, 1.6) * (1 + (dice.random() < .3)))
		at = placed(order, foes, begin, limit)
		if not at: continue
		over = {p: [q for q in pieces if q is not p and at[q] < at[p] + len(p.data) and at[p] < at[q] + len(q.data)] for p in pieces}
		once, again = loads(pieces, at, over, first, wide)
		if len(once) + len(again) > 250: continue
		early = next((k for k, e in enumerate(once) if e[1]), len(once))				# (one that waits for another one cannot be there before the first note)
		before = next((k for k in range(early + 1) if proof(pieces, at, over, once, again, first, wide, k)), None)
		if before is None: continue
		end = max(at[p] + len(p.data) for p in pieces)
		worth = (end, sum(len(e[2].data) for e in again)) if least else (sum(len(e[2].data) for e in again), end)
		if best and best[0] <= worth: continue
		best = worth, at, once, again, before, end
		if least: limit = end
	if not best: return None
	_, at, once, again, before, end = best
	found = Found()
	found.at, found.once, found.again, found.before, found.end = at, once, again, before, end
	return found


def seated(pieces, first, wide, at, top):
	"""The places that the song's maker has found for its sounds ({piece: address}), with the loads and the proof of this file: None if they do not hold here."""
	if any(at[p] + len(p.data) > top for p in pieces): return None
	over = {p: [q for q in pieces if q is not p and at[q] < at[p] + len(p.data) and at[p] < at[q] + len(q.data)] for p in pieces}
	once, again = loads(pieces, at, over, first, wide)
	early = next((k for k, e in enumerate(once) if e[1]), len(once))
	holds = [k for k in range(early + 1) if len(once) + len(again) <= 250 and proof(pieces, at, over, once, again, first, wide, k)]
	if not holds: return None
	found = Found()
	found.at, found.once, found.again, found.before, found.end = at, once, again, holds[0], max(at[p] + len(p.data) for p in pieces)
	return found


def sooner(found, pieces, first, wide):
	"""The same way with a shorter silence before the first note: (another list for found.once, the pieces in it that found.again brings as well); None if there is none. A load of the round that the first round wants early stands in line behind everything that comes
	once, also behind what is wanted much later, so nearly all of that would have to be there before the first note. Here it comes once as well, in the order of the steps. Its bytes are written twice in the first round,
	the second time over themselves."""
	last, there = max((e[0] for e in found.once), default=0), {id(e[2]) for e in found.once}
	more = [e for e in found.again if e[1] == 0 and e[0] < last and id(e[2]) not in there]
	if not more or len(found.once) + len(more) + len(found.again) > 250: return None
	once, at = sorted([*found.once, *more], key=lambda e: e[0]), found.at
	over = {p: [q for q in pieces if q is not p and at[q] < at[p] + len(p.data) and at[p] < at[q] + len(q.data)] for p in pieces}
	early = next((k for k, e in enumerate(once) if e[1]), len(once))
	twice = {e[2] for e in more}
	return (once, twice) if any(proof(pieces, at, over, once, found.again, first, wide, k, twice) for k in range(early + 1)) else None
