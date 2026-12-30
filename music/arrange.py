# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""What is told about the notes and drums of an Organya song before they get their voices (faithful/): which track leads and
which one is the bass, how much each sound matters, and on which channel each track is at home.

The unit of time is the song's step.
"""
import collections, math
import numpy as np
from original import level, sides
import samples

CHANNELS = 8

# Priorities as the driver takes them: 1 is borrowed first by a sound effect, 15 last.
LEAD, BASS, HIGHEST_PART, DOUBLING = 15, 14, 11, 2
DRUM_PRIORITY = [12, 12, 4, 5, 8, 8]


class Voice:
	"""One sound on one channel.

	start, end   steps; `end` is where a note stops, or for a drum the point from which it may be cut
	ring         step at which the sound is over by itself (notes: same as `end`)
	what         ('wave', wave, key, tune), ('drum', drum, key), ('chord', its notes) or ('mix', its drums): faithful/join.py
	levels       [(step, left, right)]: level changes, the first at `start`; 1.0 is the original's full scale
	tracks       the tracks it plays (0-7 melody, 8-13 drums)
	priority     1 to 15
	"""
	def __init__(self, start, end, ring, what, levels, tracks, priority):
		self.start, self.end, self.ring, self.what, self.levels, self.tracks, self.priority = start, end, ring, what, levels, tracks, priority


def loudness(original, note):
	"""Returns the A-weighted level in dB of a melody note's start, both sides together."""
	h = np.abs(samples.harmonics(original.buffer(note.wave, note.key // 12)))
	weight = samples.hearing_weight(np.arange(len(h)) * samples.key_pitch(note.key))
	left, right = sides(note.pans[0])
	return 20 * math.log10(max(1e-6, level(note.volumes[0]) * math.sqrt(((h * weight) ** 2).sum() * (left ** 2 + right ** 2) / 2)))


class Roles:
	"""Finds which track is the lead melody and which the bass in every stretch of four bars, and gives priorities.

	Bass is the lowest track, if it lies at least five semitones under the others on average and mostly below 262 Hz.
	Lead is the track with the most of: loudness, height (4 dB per octave), and different notes (up to 4 dB).
	A track that doubles another one (same key at the same time or a fixed delay later, and no louder) is never lead.
	"""
	def __init__(self, original, song, bar):
		self.window = 4 * bar
		self.copies = self._copies(song)
		self.table = {}
		notes, lead_before = collections.defaultdict(lambda: collections.defaultdict(list)), None
		for n in song.notes:
			for w in range(n.start // self.window, (n.start + n.length - 1) // self.window + 1):
				notes[w][n.track].append(n)
		for w, tracks in sorted(notes.items()):
			height = {t: np.average([n.key for n in ns], weights=[n.length for n in ns]) for t, ns in tracks.items()}
			low = min(height, key=height.get)
			others = [h for t, h in height.items() if t != low]
			bass = low if height[low] < 36 and (not others or min(others) - height[low] >= 5) else None
			score = {}
			for t, ns in tracks.items():
				covered = min(1, sum(n.length for n in ns) / self.window)
				power = np.average([10 ** (loudness(original, n) / 10) for n in ns], weights=[n.length for n in ns])
				score[t] = 10 * math.log10(power) + 5 * math.log10(max(covered, 0.05)) + height[t] / 3 + min(4, len({n.key for n in ns}) / 2)
				score[t] -= 20 * (t in self.copies) + 100 * (t == bass)
				score[t] += 2 * (t == lead_before)
			ranked = sorted(score, key=score.get, reverse=True)
			lead_before = ranked[0] if ranked[0] != bass else None
			self.table[w] = {t: LEAD if i == 0 else max(DOUBLING + 1, HIGHEST_PART + 1 - i) for i, t in enumerate(ranked)}
			for t in self.copies & set(ranked[1:]):
				self.table[w][t] = DOUBLING
			if bass is not None:
				self.table[w][bass] = BASS

	@staticmethod
	def _copies(song):
		"""Returns the tracks of which at least 60 % of the notes repeat another track's note, up to 240 ms later."""
		by_track, found = collections.defaultdict(list), set()
		for n in song.notes:
			by_track[n.track].append(n)
		for copy, copied in sorted(by_track.items(), reverse=True):
			for source, original in by_track.items():
				if source == copy or source in found:
					continue
				at = {n.start: n for n in original}
				for delay in range(0, 240 // song.wait + 1):
					before = [(n, at.get(n.start - delay)) for n in copied]
					same = sum(1 for n, b in before if b and b.key == n.key and b.volumes[0] >= n.volumes[0] - 2)
					if same >= 0.6 * len(copied):
						found.add(copy)
		return found

	def priority(self, track, step):
		"""Returns the priority of a melody track at a step."""
		return self.table[step // self.window][track]


def demand(voices, stop):
	"""Returns how many voices are needed at every step."""
	change = np.zeros(stop + 2, int)
	for v in voices:
		change[min(v.start, stop)] += 1
		change[min(v.end, stop)] -= 1
	return np.cumsum(change)[:stop]


def _homes(voices):
	"""Returns {track: channel} in the standard order, which is the same in every song.

	The track that leads for the longest time is on A, the one that is the bass for the longest time on B, and the others follow by
	their priority averaged over playing time. Tracks beyond the eighth share the channel, from C on, whose track plays least
	at the same time; of equal ones the last.
	"""
	time, weight, leads, basses = (collections.Counter() for _ in range(4))
	spans = collections.defaultdict(list)
	for v in voices:
		for part in getattr(v, 'parts', [v]):
			track, length = part.tracks[0], part.end - part.start
			time[track] += length
			weight[track] += length * part.priority
			leads[track] += length * (part.priority == LEAD)
			basses[track] += length * (part.priority == BASS)
			spans[track].append((part.start, part.end))
	order = sorted(time, key=lambda t: (-weight[t] / time[t], t))
	lead, bass = (max(order, key=lambda t: count[t]) if any(count.values()) else None for count in (leads, basses))
	if lead == bass and lead is not None:	# one track is both, in different passages: it is what it is for longer
		lead, bass = (lead, None) if leads[lead] >= basses[lead] else (None, bass)
	order = [t for t in order if t not in (lead, bass)]
	order.insert(0, order.pop(0) if lead is None and order else lead)
	if bass is not None:
		order.insert(1, bass)
	order = [t for t in order if t is not None]
	homes = {t: c for c, t in enumerate(order[:CHANNELS])}
	for t in order[CHANNELS:]:
		together = lambda c: sum(max(0, min(e, f) - max(s, r)) for s, e in spans[t] for u, home in homes.items() if home == c for r, f in spans[u])
		homes[t] = min(range(2, CHANNELS), key=lambda c: (together(c), -c))
	return homes
