# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""The sounds of the original songs as samples of the chip: waves, several notes in one wave, drums, several drums in one recording. All of them come from the original's own waves and drums.

WAVES. One cycle of a track's wave goes round. Many of them do not lie around zero, and so every note of the original begins and ends with a soft thump below 100 Hz: the mean value stays in. It holds every partial that is heard up to 16 kHz, and those that the original's own playing adds (it draws straight lines between its samples); where the notes of a
wave lie so far apart that one sample would leave some out, it gets several.

SEVERAL NOTES IN ONE WAVE. Notes that begin and end together, at the same place and with the same balance, are one round of a few cycles. Two notes of the same key (or an octave apart) are never quite in tune in
the original, and beat slowly. Here the beat is walked: the same two notes as a row of rounds, in each of them the second note a 16th or a 32nd of its cycle further, and the voice goes from one to the next at the
moments at which the original's notes have drifted that far. The chip goes over at the end of a round, where all of them have the same place, so there is no click. Other chords stand still, with every note
within CENTS of its pitch.

THE FORM OF A ROUND. A round that goes round from its first block has one coarse block in every pass: the first block of a sample must stand alone (shut.py says why), and that is 8 times coarser than a block
that predicts. FORMS names the rounds that stand otherwise: their first two blocks once more before the round, which is then coded shut, so that every pass is the same and none of its blocks stands alone.
forms.json lists them, chosen by the original's own sound; without the list every round has the plain form. Rounds that a voice walks through keep that form: the chip goes over into the other round's loop, and a
block there that predicts would go on from the wrong round.

DRUMS. Each drum is stored at one, one and a half, two, three, four or six samples for each of the original's, so that it always plays at 29,000 a second and more, as far as LIMITS allow: at a lower rate its treble is
gone. The same bytes serve all songs, so they stand in the cartridge once.

SEVERAL DRUMS IN ONE RECORDING. Only the beginning is recorded, as long as the shorter drum is heard: then the voice runs on into the plain recording of the longer one, from the same place on. The song's file has the
whole of it; sound/own/convert/samples.py sees that the ends are equal, and stores the beginning only.
"""
import functools, hashlib, math
import numpy as np
import native, samples, shut
from original import drum_rate, program

RATE, NYQUIST = native.SPC_RATE, 16000
LOST_DB = -36				# partials that a wave leaves out are together so much softer than all of them, weighted as the ear does
MOST_BOOST_DB = 9			# ... that a partial is raised against the chip's interpolation
BRIGHT_DB = 17				# ... in a round whose form ends in '+': all that the interpolation takes (16.5 dB at half the stored rate)
BRIGHT_PEAK = .97			# ... as far as the round stays below this
CENTS = 2.5				# that a note of a standing chord may be beside its pitch
WAVE_PEAK = .85
DRUM_GAIN = .3				# of every drum, in all songs: with the loudest hit the chip's volume is at 120 of 127
CLASSES = ((29000, 1), (19300, 1.5), (14500, 2), (9700, 3), (7300, 4), (0, 6))		# (playing rate in the original from which on, samples stored for one of the original's)
LIMITS = [3, 2, 4, 2, 2, 4]		# ... at most, for each drum: a long one takes too much room
FADE = .004				# seconds in which a drum in a mix ends that nobody hears any more
FORMS = {}				# {name of a round (sha1 of its bytes in the plain form): form of shut.py}; build.py reads it from forms.json


_F = np.linspace(0, .5, 2049)
_PASSES = samples.interpolation_gain(_F)


def passes(f):
	"""What the chip's interpolation leaves of a tone with f cycles a stored sample."""
	return np.interp(f, _F, _PASSES)


# ---- Waves ----------------------------------------------------------------------------------------------------------

@functools.lru_cache(None)
def partials(player, wave, octave, most=1200):
	"""The complex partials of one cycle as the original plays it, with what its straight lines add above half its own rate."""
	buffer = player.buffer(wave, octave)
	size = len(buffer)
	h = np.fft.fft(buffer) / size * 2
	n = np.arange(most)
	out = h[n % size] * np.sinc(n / size) ** 2
	return out


@functools.lru_cache(None)
def left_out(player, wave, octave, length, low, top):
	"""How loud the partials are that a round leaves out, in dB beside all of them, for a note of `low` Hz. length: samples for one cycle of the note; top: the highest note that uses the sample."""
	h = partials(player, wave, octave)
	n = np.arange(len(h))
	power = (np.abs(h) * (n > 0) * samples.hearing_weight(n * low)) ** 2 * (n * low < NYQUIST)
	place = n / length
	kept = np.minimum(1, passes(place) * 10 ** (MOST_BOOST_DB / 20)) * (place < .5) * (n * top < NYQUIST)
	return 10 * np.log10(max((power * (1 - kept) ** 2).sum(), 1e-12) / power.sum())


def lengths(top, turns=1):
	"""Samples for one cycle of the lowest note: every length that the chip can play at `top` Hz."""
	return [x for x in (16, 32, 48, 64, 96, 128, 192, 256, 384, 512, 768, 1024) if top * x / RATE < 3.99]


def split(keys, good):
	"""Cuts the keys into as few rows as possible, each one good(lowest, highest)."""
	out = []
	for k in sorted(keys):
		if out and good(out[-1][0], k): out[-1].append(k)
		else: out.append([k])
	return out


@functools.lru_cache(None)
def together(members, tolerance=CENTS):
	"""(cycles of the lowest note in a round, turns of each note) for notes so many semitones above it. None: no round is short enough."""
	for c in range(1, 100):
		turns = [round(c * 2 ** (m / 12)) for m in members]
		if min(turns) and all(abs(1200 * math.log2(t / (c * 2 ** (m / 12)))) <= tolerance for t, m in zip(turns, members)): return c, turns
	return None


def round_of(player, parts, cycles, length, top, phases, most=None):
	"""One round. parts: [(wave, octave, turns, gain)], the lowest note first; phases: how far each has drifted, in its own cycles. most: dB that a partial is raised at most (MOST_BOOST_DB)."""
	size = cycles * length
	spectrum = np.zeros(size // 2 + 1, complex)
	for (wave, octave, turns, gain), phase in zip(parts, phases):
		h = partials(player, wave, octave)
		n = np.arange(len(h))
		n = n[(n * turns < size / 2) & (n * turns / cycles * top < NYQUIST)]
		boost = np.minimum(1 / passes(n * turns / size), 10 ** ((MOST_BOOST_DB if most is None else most) / 20))
		np.add.at(spectrum, n * turns, gain * h[n] * boost * np.exp(2j * np.pi * n * phase))
	return np.fft.irfft(spectrum * size / 2, size)


class Sound:
	"""name; brr; loop: its first sample, or None; gain: how much of the original's strength it has; length: samples for one cycle of the (lowest) note, or ratio: samples stored for one of the original's; snr.
	A round also has: x (what went into the coder), bright (the same with its partials raised by all that the chip's interpolation takes, or None), plain (its name: sha1 of its bytes in the plain form), form (of shut.py, or None), more (bytes that the form costs), back (the sample at which a
	held note begins again behind a sound effect, if that is not its loop)"""
	def __init__(self, name, brr, loop, gain, snr, **more): self.name, self.brr, self.loop, self.gain, self.snr = name, brr, loop, gain, snr; self.__dict__.update(more)


def bright(make, x):
	"""The round with its partials raised by all that the chip's interpolation takes of them (BRIGHT_DB), or by as much of it as stays below BRIGHT_PEAK. make(dB): the round with at most so much; x: the
	round as it is made otherwise (MOST_BOOST_DB). None if nothing more fits, or if nothing of it was held back."""
	for db in range(BRIGHT_DB, MOST_BOOST_DB, -1):
		y = make(db)
		if np.abs(y).max() <= BRIGHT_PEAK: return None if np.abs(y - x).max() < 1e-4 else y
	return None


def formed(x, brr, snr, may=True, make=None):
	"""The round x, whose bytes in the plain form are brr, as FORMS wants it: what a Sound needs besides its name and gain. may: False for a round that a voice walks through; make(dB): the same round
	with its partials raised by at most so much."""
	plain = hashlib.sha1(bytes(brr)).hexdigest()
	form = FORMS.get(plain) if may else None
	more = bright(make, x) if make and may else None
	made = None
	if form and (more is not None or form[-1] != '+'): made = kept((VERSION, 'shut', shut.VERSION, plain, form), lambda: shut.shut(more if form[-1] == '+' else x, form.rstrip('+')))
	if made is None: return {'brr': brr, 'loop': 0, 'snr': snr, 'x': x, 'bright': more, 'plain': plain, 'form': None, 'more': 0, 'back': None}
	return {'brr': made.brr, 'loop': made.loop, 'snr': -made.told['steady_db'], 'x': x, 'bright': more, 'plain': plain, 'form': form, 'more': len(made.brr) - len(brr), 'back': made.back}


def length_for(player, members, low, top, lost, most):
	"""Samples for one cycle at the lowest cost that is good for all members [(wave, octave, pitch beside the note)] at notes from low to top Hz."""
	def bad(length): return max(left_out(player, w, o, length / r, low * r, top * r) for w, o, r in members)
	able = [x for x in lengths(top) if x <= most] or [16]
	return next(x for x in able if bad(x) <= max(lost, min(map(bad, able)) + 1))


def wave(player, name, wave_, octave, low, top, loudest, lost=LOST_DB):
	"""One wave for the notes from low to top Hz. loudest: the highest level it is played at."""
	length = length_for(player, [(wave_, octave, 1)], low, top, lost, 1024)
	make = lambda most=None: np.tile(round_of(player, [(wave_, octave, 1, 1.)], 1, length, top, [0], most), max(1, 64 // length))	# (a round of 16 samples is coarse: several cycles are finer)
	x = make()
	gain = min(loudest * 128 / 120, WAVE_PEAK / np.abs(x).max())
	brr, snr = kept((VERSION, 'wave', player.waves[wave_].tobytes(), octave, length, top, gain, MOST_BOOST_DB), lambda: native.brr_encode(x * gain, 0))
	return Sound(name, gain=gain, length=length, cycles=1, low=low, top=top, **formed(x * gain, brr, snr, True, lambda most: make(most) * gain))


@functools.lru_cache(None)
def round_with(player, first, there, cycles, turns, length, top, most=None):
	members = [(*first[:2], cycles, 1.)] + [(w, o, t, 10 ** (db / 20)) for (w, o, _, db, _), t in zip(there, turns)]
	return round_of(player, members, cycles, length, top, [0] + [x[4] for x in there], most)


def peak(*what): return np.abs(round_with(*what)).max()


def chord(player, name, first, there, cycles, turns, length, top, gain, may=True):
	"""A round of several notes. first: (wave, octave) of the one that holds the voice, with `cycles` turns; there: [(wave, octave, semitones, dB, phase)] the others. may: it may have another form than the plain
	one (not if a voice walks through it)."""
	x = round_with(player, first, there, cycles, turns, length, top)
	many = 1
	while len(x) * many % 16 or len(x) * many < 64: many += 1
	x = np.tile(x, many)
	brr, snr = kept((VERSION, 'chord', *(player.waves[w[0]].tobytes() for w in (first, *there)), first, there, cycles, turns, length, top, gain, MOST_BOOST_DB), lambda: native.brr_encode(x * gain, 0))
	return Sound(name + ''.join(f'+{k}' for _, _, k, _, _ in there), gain=gain, length=length, cycles=cycles, top=top, **formed(x * gain, brr, snr, may, lambda most: np.tile(round_with(player, first, there, cycles, turns, length, top, most), many) * gain))


# ---- Drums ----------------------------------------------------------------------------------------------------------

def class_of(drum, key, limits=LIMITS):
	"""How many samples are stored for one of the original's, for a drum at this key."""
	return min(next(r for rate, r in CLASSES if drum_rate(key) >= rate), limits[drum])


def resampled(signal, by):
	"""A signal at `by` times its rate as the chip shall have it: with the images of the original's straight lines, raised against the chip's interpolation."""
	size = int(round((len(signal) + 256) * by))
	size += size % 2
	pad = np.concatenate([signal, np.zeros(max(int(round(size / by)) - len(signal), 0))])
	m = len(pad)
	h = np.fft.fft(pad)
	k = np.arange(size // 2 + 1)
	f = k / size
	boost = np.minimum(1 / np.maximum(passes(f), 1e-3), 10 ** (MOST_BOOST_DB / 20))
	x = h[k % m] * np.sinc(k / m) ** 2 * boost * np.clip((.5 - f) / .03, 0, 1)
	return np.fft.irfft(x, size) * size / m, size / m


@functools.lru_cache(None)
def _quiet(data, drop): return program.samples_until(np.frombuffer(data, float) * 127, drop)


def quiet_from(x, drop=40):
	"""The sample from which on x stays `drop` dB under its loudest 5 ms (110 samples of the original's)."""
	return _quiet(np.asarray(x, float).tobytes(), drop)


def kept(key, make):
	"""Samples that many songs use are encoded once."""
	import hashlib, os, pickle
	folder = os.path.join(native.BUILD, 'faithful', 'kept')
	path = os.path.join(folder, hashlib.sha1(repr(key).encode()).hexdigest())
	if os.path.exists(path): return pickle.load(open(path, 'rb'))
	made = make()
	os.makedirs(folder, exist_ok=True)
	pickle.dump(made, open(f'{path}.{os.getpid()}', 'wb'))
	os.replace(f'{path}.{os.getpid()}', path)
	return made


VERSION = 3


@functools.lru_cache(None)
def drum_shape(player, drum, by):
	"""(samples, real ratio) of a plain drum, whole blocks, before it is encoded; 1 = the original's full strength."""
	data = player.drums[drum]
	x, by_ = resampled(data[:quiet_from(data)], by)
	x = x[:math.ceil(quiet_from(data) * by_ / 16) * 16]
	return np.concatenate([x, np.zeros(-len(x) % 16)]), by_


@functools.lru_cache(None)
def drum(player, drum, by):
	def make():
		x, real = drum_shape(player, drum, by)
		return (*native.brr_encode(x * DRUM_GAIN), real)
	brr, snr, real = kept((VERSION, 'drum', drum, by, DRUM_GAIN, MOST_BOOST_DB), make)
	return Sound(f'd{drum}x{by:g}'.replace('.', '_'), brr, None, DRUM_GAIN, snr, ratio=real)


def mix(player, name, base, others):
	"""Drums that sound together. base: (drum, key, by, seconds that it has sounded already); others: [(drum, key, gain beside the base, seconds that it is needed, seconds that it has sounded already)].
	The end is that of the plain base, byte for byte."""
	def make():
		number, key, by, since = base
		plain = drum(player, number, by)
		x, real = drum_shape(player, number, by)
		rate = drum_rate(key) * real					# stored samples a second
		gone = min(round(since * rate / 16), len(x) // 16 - 1)		# (whole blocks: up to a quarter of a ms beside)
		x, tail = x[16 * gone:], plain.brr[9 * gone:]
		wanted, head = x.copy(), 0
		for other, its, gain, seconds, since_ in others:
			y, _ = resampled(player.drums[other], rate / drum_rate(its))
			y = y[int(since_ * rate):]
			n = min(len(y), int(seconds * rate) + 1)
			fade = min(n, int(FADE * rate))
			y = y[:n].copy(); y[n - fade:] *= np.linspace(1, 0, fade)
			head = max(head, n)
			if n > len(wanted): wanted = np.concatenate([wanted, np.zeros(math.ceil(n / 16) * 16 - len(wanted))])
			wanted[:n] += y * gain
		first = math.ceil(head / 16)
		if len(wanted) > len(x) or first >= len(x) // 16 - 4:		# nothing of the plain one is left
			brr, snr = native.brr_encode(wanted * DRUM_GAIN)
			return brr, snr, real, 0
		best = None
		for k in range(first, min(first + 4, len(x) // 16 - 1)):	# the place at which the plain one goes on with the least noise
			brr = bytearray(native.brr_encode(wanted[:16 * k] * DRUM_GAIN)[0])
			brr[-9] &= 0xfc
			whole = bytes(brr) + tail[9 * k:]
			got = native.brr_decode(whole)
			error = ((got - wanted * DRUM_GAIN)[16 * k:16 * k + 480] ** 2).sum()
			if best is None or error < best[0]: best = error, whole, got, k
		_, whole, got, k = best
		return whole, 10 * np.log10(((wanted * DRUM_GAIN) ** 2).sum() / ((got - wanted * DRUM_GAIN) ** 2).sum()), real, len(tail) // 9 - k
	brr, snr, real, shared = kept((VERSION, 'mix', base, tuple(others), DRUM_GAIN, MOST_BOOST_DB, FADE), make)
	return Sound(name, brr, None, DRUM_GAIN, snr, ratio=real, shared=shared)
