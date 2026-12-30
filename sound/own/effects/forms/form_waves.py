# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Forms from a recipe of sfx/recipes.py: one voice or two, whose samples and level are then drawn towards the original by what is heard of them.

	make(number, plan)	a Form. A plan is a dictionary, everything but `steps` can be left out:
		steps		recipes (sfx/recipes.py), one after the other	with		a second plan: the second voice
		tick		ms between two orders (2)			finer		times the samples a second of every sample (1)
		top		dB made up for the chip's smoothing (12)	coarse		the original's rounding inside the samples
		start		ms of the original itself before the round of the first sample, start_rate samples a second of it
		cents, db	how far the orders may be off			fit		how many times it is played and corrected"""
import copy, ctypes, hashlib
import numpy as np
from form_base import C, HERTZ, Settings, brr, convert, cut, effects, measure_to_rate, original, others, picture, play, smooth, sources
import sequence
import form_steps

# The common waves: what is one of them keeps its name and its bytes
SHARED = {'noise1024': 576, 'noise256': 144, 'noise512': 288, 'sine16': 9, 'square128': 72, 'tri32': 18, 'tri64': 36}


# ---- Orders: the two slow parts of sfx/sequence.py in C (forms.c) --------------------------------------------------------

def pointer(a): return a.ctypes.data_as(ctypes.c_void_p)


def _rows(function, curve, room):
	curve, room, out = np.ascontiguousarray(curve, float), np.ascontiguousarray(room, float), np.zeros((len(curve), 6), np.int32)
	return out[:function(len(curve), pointer(curve), pointer(room), pointer(out))].tolist()


def pitch_pieces(pitch, level, tolerance):
	room = tolerance * np.where(level > level.max() * .1, 1, np.where(level > level.max() * .03, 2, 8)) + 2
	return [(a, b, [('play', x)] if k == 0 else [('slide', x, y)] if k == 1 else [('play', x), ('slide', y, z)]) for a, b, k, x, y, z in _rows(C.pitch, pitch, room)]


def volume_pieces(volume, decibels):
	room = np.maximum(volume * (10 ** (decibels / 20) - 1), volume.max() * .02 + .6)
	return [(a, b, [('volume', x)] if k == 0 else [('volume slide', x, z)] if k == 1 else [('volume', x), ('volume slide', y, z)]) for a, b, k, x, y, z in _rows(C.volume, volume, room)]


def bytecode(pieces):
	"""sequence.bytecode with them."""
	kept = sequence.pitch_pieces, sequence.volume_pieces
	sequence.pitch_pieces, sequence.volume_pieces = pitch_pieces, volume_pieces
	try: return sequence.bytecode(pieces)
	finally: sequence.pitch_pieces, sequence.volume_pieces = kept


# ---- What is played to hear how it is ------------------------------------------------------------------------------

def gain_volume(facts):
	"""[(pitch or None, noise or None, volume 0 to 63, gain, wave number, new start)] for every tick, as a driver would compute them."""
	out, volume, slide, pitch, glide = [], 0.0, None, 0, None
	notes, volumes = {n['at']: n for n in facts['notes']}, {}
	for t, over, v in facts['volume']: volumes.setdefault(t, []).append((over, v))
	now = None
	for t in range(facts['end']):
		for over, v in volumes.get(t, ()):			# at one tick the volume can be set and then begin to slide
			if over: slide = [round((v - volume) * 256 / over), over, v]
			else: volume, slide = float(v), None
		if slide:
			volume = min(max(volume + slide[0] / 256, 0), 255)
			slide[1] -= 1
			if not slide[1]: volume, slide = float(slide[2]), None
		begin = False
		if t in notes:
			now = notes[t]
			begin = not now.get('tied')
			if 'glide' in now: glide = now['glide'], now['pitch']
			else: pitch, glide = now['pitch'], None
		if glide:
			pitch += glide[0]
			if (pitch - glide[1]) * glide[0] >= 0: pitch, glide = glide[1], None
		noise = now['sound'] is None
		out.append((None if noise else pitch, pitch if noise else None, int(volume) * 64 >> 8, now['gain'], now['sound'], begin))
	return out


def sheet(facts, waves, tick):
	"""The facts as writes for the chip. waves: {name: {"brr", "loop"}}."""
	steps, before = [], {}
	if any(n['sound'] is None for n in facts['notes']): waves = {**waves, 'quiet': {'brr': '03' + '00' * 8, 'loop': 0}}		# behind the chip's noise a sample has to go round, or its end silences the voice
	for t, (pitch, noise, volume, gain, wave, begin) in enumerate(gain_volume(facts)):
		want = dict(gain=gain, volume=volume, noise=noise)
		if pitch is not None: want['pitch'] = pitch
		if wave is not None: want['wave'] = facts['sounds'][wave]
		else: want['wave'] = 'quiet'
		new = {k: v for k, v in want.items() if before.get(k, 'x') != v}
		if begin: new['on'] = 1
		before |= want
		if new: steps.append([t * tick, new])
	steps.append([facts['end'] * tick, {'off': 1}])
	return {'waves': waves, 'steps': steps}


# ---- A voice -----------------------------------------------------------------------------------------------------------

def start_piece(number, source, first, last, tick, seconds, rate):
	"""The original's own first moments as a one-shot sample that goes over into the round of `source`. It is played at one speed and one volume, so it
	needs no orders of its own; the courses of the source are set flat for that time. Returns the samples."""
	count = max(1, int(round(seconds / tick)))
	seconds = count * tick
	size = max(16, int(round(seconds * rate / 16)) * 16)
	pitch = min(size / seconds / 32000 * 4096, 0x3fff)
	sound = np.pad(original(number), (0, 6400))
	begin = max(0, np.nonzero(np.abs(sound) > .001)[0][0] - 1)
	piece = measure_to_rate(sound[begin:begin + int(seconds * 32000) + 3200], pitch / 4096 * 32000)[:size]
	piece = sources.compensate(np.concatenate([piece, piece[::-1]]))[:size]
	peak = np.abs(piece).max() / .97
	level = min(peak, 1)
	after = first + count
	if after < last:
		fade = min(24, size // 4)
		ramp = np.linspace(0, 1, fade, endpoint=False)
		piece[-fade:] = piece[-fade:] * (1 - ramp) + np.tile(source.data, fade // len(source.data) + 1)[-fade:] * ramp * source.level[after]
	source.pitch[first:after], source.level[first:after] = pitch, level
	return np.clip(piece / peak, -.98, .98)


def named(data): return f'x{len(data)}_' + hashlib.md5(np.round(data, 6).tobytes()).hexdigest()[:6]		# the same samples get the same name


class Voice:
	"""A voice as it is made: pieces of (source, first tick, last tick + 1, cents, dB), and what belongs before the first one's round."""
	def __init__(self, number, plan):
		"""Makes the pieces with the tools of sfx/ under the plan's settings, and the original's own first moments if the plan has a `start`."""
		self.number, self.plan = number, plan
		self.tick = plan.get('tick', 2)
		with Settings(self.tick, plan.get('top', 12), plan.get('finer', 1), plan.get('coarse', False)):
			pieces = convert.make_sources(number, effects()[number], plan['steps'])
			self.start = None
			if plan.get('start') and pieces[0][0].speed is None:
				s, a, b, *_ = pieces[0]
				s.pitch, s.level = s.pitch.copy(), s.level.copy()
				self.start = start_piece(number, s, a, b, self.tick / 1000, min(plan['start'] / 1000, (b - a) * self.tick / 1000), plan.get('start_rate', 22050))
				self.flat = a + int(round(min(plan['start'], (b - a) * self.tick) / self.tick))
		self.pieces = [[s, a, b, plan.get('cents') or c, plan.get('db') or d] for s, a, b, c, d in pieces]
		for s, *_ in self.pieces:
			known = s.name in SHARED and plan.get('top', 12) == 12 and SHARED[s.name] == len(s.data) // 16 * 9
			if not known: s.shared = False
			if not s.shared: s.name = named(s.data)
			s.level = s.level.copy()

	def orders(self):
		"""The orders of sfx/sequence.py for this voice. If the original's first moments last as long as the first piece, they take its place
		and need no round."""
		pieces = [tuple(p) for p in self.pieces]
		if self.start is not None and self.flat >= pieces[0][2]:
			first = copy.copy(pieces[0][0]); first.name = f'start{self.number}'
			pieces[0] = (first, *pieces[0][1:])
		return bytecode(pieces)

	def samples(self):
		"""{name: (data, loop, bytes that must be there for it: {part of the memory: bytes})}"""
		out = {}
		for i, (s, *_) in enumerate(self.pieces):
			body = {s.name: len(s.data) // 16 * 9}
			if i == 0 and self.start is not None and self.flat >= self.pieces[0][2]:		# nothing but the one-shot piece: it needs no round
				size = len(self.start)
				out[f'start{self.number}'] = self.start, None, {f'start{self.number}{size}': size // 16 * 9}
			elif i == 0 and self.start is not None:
				# the one-shot piece ends in a jump into the round, which may be a sample that others use: the chip's list has a place for each
				out[s.name] = np.concatenate([self.start, s.data]), len(self.start), {**body, f'start{self.number}{len(self.start)}': len(self.start) // 16 * 9}
			elif s.name not in out: out[s.name] = s.data, 0, body
		return out

	def make(self):
		"""(voice as form_steps.py describes it, waves, {part of the memory: bytes})"""
		voice = form_steps.of_orders(self.orders(), int(self.tick * 1000))
		waves, memory = {}, {}
		for name, (data, loop, parts) in self.samples().items():
			if loop:		# the one-shot piece and the round are two samples in the memory: the piece's last block says "end, go round", and its round is the other sample's begin
				a, b = brr(data[:loop], None)['brr'], brr(data[loop:], 0)['brr']
				a = a[:-18] + f'{int(a[-18:-16], 16) & 0xfc:02x}' + a[-16:]
				waves[name] = {'brr': a + b, 'loop': len(a) // 2}
			else: waves[name] = brr(data, loop)
			memory |= parts
		return voice, waves, memory

	def fit(self, wanted, ours, colour=.6, loud=.7):
		"""Draws the volume course and the colour of own samples towards the original. wanted: pictures [time, band] of the original (mean of several), ours: of what the voice gave."""
		n = min(len(wanted), len(ours))
		a, b = wanted[:n], ours[:n]
		ta, tb = (smooth(p.sum(1)[:, None], 24)[:, 0] for p in (a, b))
		floor = ta.max() * .02
		more = np.clip(((ta + floor) / (tb + floor)) ** (loud / .46), .5, 2)
		for k, (s, first, last, *_) in enumerate(self.pieces):
			ticks = np.arange(len(s.level))
			factor = np.interp((ticks + .5) * self.tick / 2, np.arange(n), more)
			if k == 0 and self.start is not None: factor[:self.flat] = 1; first = min(self.flat, last - 1)
			s.level = np.clip(s.level * factor, 0, 1)
			if s.shared or s.speed is not None : continue
			i, j = int(first * self.tick / 2), max(int(first * self.tick / 2) + 4, int(last * self.tick / 2))
			pa, pb = a[i:j].mean(0), b[i:j].mean(0)
			if not len(a[i:j]): continue
			low = max(pa.max(), pb.max()) * .04
			db = 43.5 * np.log10((pa + low) / (pb + low)) * colour
			db = np.clip(np.convolve(np.pad(db, 1, 'edge'), [.25, .5, .25], 'valid'), -6, 6)
			weight = s.level[first:last] ** 2 + 1e-9
			mean = np.exp((np.log(s.pitch[first:last]) * weight).sum() / weight.sum()) / 4096 * 32000
			def colour_of(data):
				f = np.fft.rfftfreq(len(data)) * mean
				return np.fft.irfft(np.fft.rfft(data) * 10 ** (np.interp(f, HERTZ, db) / 20), len(data))
			new = colour_of(s.data)
			scale = np.sqrt((s.data ** 2).mean() / (new ** 2).mean())
			new *= scale
			peak = np.abs(new).max() / sources.PEAK
			if peak > 1:
				new /= peak; s.level = np.clip(s.level * peak, 0, 1)
			s.data = new
			s.name = named(new)


def make(number, plan):
	"""The effect as a Form. With `fit` it is played, compared with the original by the ear's picture and corrected, so many times."""
	seconds, second = len(original(number)) / 32000 + .1, plan.get('with')
	voices = [Voice(number, p) for p in ([plan, {**{k: v for k, v in plan.items() if k in ('tick', 'coarse', 'finer', 'cents', 'db')}, **second}] if second else [plan])]
	wanted = np.mean([picture(np.pad(s, (0, 1600))) for s in (original(number), *others(number))], 0) if plan.get('fit') else None
	for turn in range(plan.get('fit', 0) + 1):
		made = [v.make() for v in voices]
		if turn == plan.get('fit', 0): break
		heard = picture(np.pad(cut(sum(play(sheet(*m[:2], v.tick), seconds) for m, v in zip(made, voices)), number), (0, 3200)))
		for v in voices: v.fit(wanted, heard)
	out, samples = [], {}
	for voice, waves, memory in made:
		names = store(waves, memory, samples)
		out.append({**voice, 'sounds': [names[s] for s in voice['sounds']]})
	return form_steps.Form(out, {n: {'brr': d.hex(), 'round': then} for n, (d, then) in samples.items()})


def store(waves, memory, samples):
	"""Puts the samples of a voice into `samples` {name: (bytes, name of the round behind it)}, and returns {name in the orders: name of the sample}. A one-shot piece and the round behind it are two samples."""
	out = {}
	for name, w in waves.items():
		data = bytes.fromhex(w['brr'])
		first = next((m for m in memory if m.startswith('start')), None)
		if w['loop'] is None: pieces = [(first, data, None)]
		elif w['loop']:
			body = next(m for m in memory if not m.startswith('start'))
			a = bytearray(data[:w['loop']]); a[-9] |= 3			# "end, go round": to the first block of the other sample
			pieces = [(first, bytes(a), name), (name, data[w['loop']:], name)]
		else: pieces = [(name, data, name)]
		for n, d, then in pieces:
			if n.startswith('start'): n += '_' + hashlib.md5(d).hexdigest()[:4]
			assert samples.get(n, (d,))[0] == d, f'two samples named {n}'
			samples[n] = d, then
			out.setdefault(name, n)
	return out
