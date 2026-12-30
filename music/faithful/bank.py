# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""The samples of a song, made from its voices, and how each voice is played with them."""
import collections, math
import join, samples, sounds
from original import drum_rate, program

CLASS = samples.OCTAVE_CLASS
LOST_DB, LONGEST = -28, 384		# for rounds with several notes: what they may leave out (as sounds.LOST_DB), and samples for a cycle


def versions(hits, player, often, limits):
	"""{(drum, key): samples stored for one of the original's}. A drum that is played at keys far apart would need several recordings; the rare ones take the next lower rate that is there anyway, and lose some treble,
	or the next higher one that does not fold back. often: hits for each 100 bytes that a second recording of a drum must have, to be brighter at some keys."""
	out = {}
	for drum in {h.drum for h in hits}:
		count = collections.Counter(h.key for h in hits if h.drum == drum)
		wanted = collections.Counter()
		for k, n in count.items(): wanted[sounds.class_of(drum, k, limits)] += n
		most = max(wanted, key=lambda r: (wanted[r], r))
		size = lambda r: len(player.drums[drum]) * r * 9 / 16
		there = {most} | {r for r, n in wanted.items() if n >= often * size(r) / 100}
		for k in count:
			mine = sounds.class_of(drum, k, limits)
			fits = [r for r in there if r * drum_rate(k) <= 48000 or r <= mine] or [min(there)]
			out[drum, k] = max(fits)
	return out


class Bank:
	def __init__(self, player, song, voices, often, lost, limits, opening):
		"""opening: (steps, samples): until this step each drum has at most so many samples for one of the original's, so that the song need not wait for more before its first note."""
		self.opening, self.early = opening, {}
		self.walked = set()			# names of the rounds that a voice walks through: they keep the plain form (sounds.py)
		self.player, self.song, self.lost, self.sounds, self.of = player, song, lost, [], {}
		rows = collections.defaultdict(list)
		for v in voices: rows[v.what[:2] if v.what[0] != 'chord' else ('chord', v.what[1][0])].append(v)
		loud = lambda vs: max(max(l[1:]) for v in vs for l in v.levels) * join.OVERALL
		for (what, kind), vs in sorted(rows.items(), key=lambda x: str(x[0])):
			if what == 'wave':
				by_class = collections.defaultdict(list)
				for v in vs: by_class[CLASS[min(v.what[2] // 12, 7)]].append(v)
				for octave, mine in sorted(by_class.items()): self.tones(f'w{kind}{"abcdefg"[octave]}', kind, octave, mine, loud(mine))
			elif what == 'chord': self.rounds(f'c{kind[0]}{"abcdefg"[kind[1]]}', kind, vs, loud(vs))
		mixed = []
		self.versions = versions([v.parts[0].hit for v in voices if v.what[0] in ('drum', 'mix')], player, often, limits)
		for (what, kind), vs in sorted(rows.items(), key=lambda x: str(x[0])):
			if what == 'drum':
				for key in {v.what[2] for v in vs}: self.of['drum', kind, key] = self.add(sounds.drum(player, kind, self.versions[kind, key]))
				for v in vs:
					if v.start < opening[0] and self.versions[kind, v.what[2]] > opening[1]: self.early[id(v)] = self.add(sounds.drum(player, kind, opening[1]))
			elif what == 'mix':
				longest = [max(v.parts[i].until for v in vs) for i in range(1, len(kind))]
				d, k, _, since = kind[0]
				mixed.append(kind)
				self.of['mix', kind] = self.add(sounds.mix(player, f'm{len(mixed)}', (d, k, self.versions[d, k], since / 1000),
					[(d, k, 10 ** (db / 20), round(s, 2), since / 1000) for (d, k, db, since), s in zip(kind[1:], longest)]))

	def add(self, sound):
		"""The number of a sound; what is there already is not added again. No two have the same name: a sound is known by it."""
		for i, s in enumerate(self.sounds):
			if s.brr == sound.brr: return i
		same = sum(s.name.split('/')[0] == sound.name for s in self.sounds)
		if same: sound.name += f'/{same + 1}'
		self.sounds.append(sound)
		return len(self.sounds) - 1

	def rows(self, keys, members, lost, most):
		"""The keys, the lowest first, in rows that one length of the samples serves. members: [(wave, class, pitch beside the key)]"""
		hertz = samples.key_pitch
		def good(low, high):
			if high - low <= 3: return True
			if hertz(high) * 16 / 32000 >= 3.99: return False
			able = [x for x in sounds.lengths(hertz(high)) if x <= most] or [16]
			return min(max(sounds.left_out(self.player, w, o, x / r, hertz(low) * r, hertz(high) * r) for w, o, r in members) for x in able) <= lost
		return sounds.split(keys, good)

	def tones(self, name, wave, octave, voices, loudest):
		"""The samples of one wave for all keys at which it is played."""
		for n, row in enumerate(self.rows({v.what[2] for v in voices}, [(wave, octave, 1)], self.lost, 1024)):
			low, high = samples.key_pitch(row[0]), samples.key_pitch(row[-1])
			i = self.add(sounds.wave(self.player, f'{name}{n or ""}', wave, octave, low, high, loudest, self.lost))
			for v in voices:
				if v.what[2] in row: self.of[id(v)] = [(0, i)]

	def rounds(self, name, first, voices, loudest):
		"""The rounds of all voices in which one wave holds the voice."""
		members = {(*first[:2], 1.)} | {(w, o, 2 ** (k / 12)) for v in voices for w, o, k in v.what[1][1:]}
		for n, row in enumerate(self.rows({v.note.key for v in voices}, members, LOST_DB + self.lost - sounds.LOST_DB, LONGEST)):
			mine = [v for v in voices if v.note.key in row]
			low, high = samples.key_pitch(row[0]), samples.key_pitch(row[-1])
			length = sounds.length_for(self.player, members, low, high, LOST_DB + self.lost - sounds.LOST_DB, LONGEST)
			for v in mine:
				most, made = join.patience(v, self.song.wait), []
				for ms, state in v.course:
					there, (cycles, turns) = join.shape(v.what[1], state, most)
					made.append((ms, there, cycles, turns))
				peak = max(sounds.peak(self.player, first, there, cycles, turns, length, high) for _, there, cycles, turns in made)
				own = max(max(l[1:]) for l in v.levels) * join.OVERALL
				gain = 1.
				while gain * peak > .93: gain *= 2 ** -.25		# (in few steps, so that voices share rounds)
				if gain < own: gain = .93 / peak
				self.of[id(v)] = [(ms, self.add(sounds.chord(self.player, f'{name}{n or ""}', first, there, cycles, turns, length, high, gain, len(made) == 1))) for ms, there, cycles, turns in made]
				if len(made) > 1: self.walked.update(self.sounds[i].plain for _, i in self.of[id(v)])

	def play(self, v):
		"""(sound, pitch register, how loud the sound is, [(ms, another sound), ...])"""
		if v.what[0] in ('wave', 'chord'):
			walk = self.of[id(v)]
			s = self.sounds[walk[0][1]]
			hertz = program.pitch(v.note)
			if v.what[0] == 'chord':			# where a note is a little beside its pitch: the worst one as near as possible
				beside = [0.]
				for _, state in v.course:
					there, (cycles, turns) = join.shape(v.what[1], state, join.patience(v, self.song.wait))
					heard = [p.note for p, x in zip(v.parts[1:], state) if x is not None]
					beside += [math.log2(program.pitch(n) / hertz / (t / cycles)) for n, t in zip(heard, turns) if not join.drifting(n.key - v.note.key)]
				hertz *= 2 ** ((max(beside) + min(beside)) / 2)
			return walk[0][1], round(hertz * s.length / sounds.RATE * 4096), s.gain, walk[1:]
		first = v.parts[0].what[1:]
		i = self.of['mix', v.what[1]] if v.what[0] == 'mix' else self.early.get(id(v), self.of['drum', *v.what[1:]])
		return i, round(drum_rate(first[1]) * self.sounds[i].ratio / sounds.RATE * 4096), self.sounds[i].gain, []

	def bytes(self, plain=False):
		"""What the samples take in the sound memory: an end that several of them have stands there once. plain: as if every round had the plain form."""
		ends, total = [], 0 if not plain else -sum(getattr(s, 'more', 0) for s in self.sounds)
		for s in sorted(self.sounds, key=lambda s: -len(s.brr)):
			blocks = [s.brr[i:i + 9] for i in range(0, len(s.brr), 9)]
			same = 0
			if s.loop is None:
				for other in ends:
					n = 0
					while n < min(len(other), len(blocks)) and other[-1 - n] == blocks[-1 - n]: n += 1
					same = max(same, n)
				ends.append(blocks)
			total += 9 * (len(blocks) - (same if same >= 6 else 0))
		return total
