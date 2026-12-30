# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""What the makers of the effects' forms share: the original's effects, the tools of sfx/ with other settings, the chip that plays a form, and the ear's picture of a sound.

	original(n)		effect n as the original's program computes it, at 32,000 Hz; 1 = the amplitude 128 of its 8 bits
	play(sheet, seconds)	what the chip makes of a sheet, in the same scale
	picture(sound)		how loud it is for the ear, [2 ms, half a Bark]

A sheet is a dictionary:	waves	{name: {"brr": hex text, "loop": first byte of the round or None}}
			steps	[[time in ms, {what changes}], ...]: wave (its name), pitch, volume (0 to 127, both sides), gain (0 to 127), noise (clock 0 to 31, None = the wave again), on, off"""
import ctypes, functools, os, subprocess, sys
for limit in ('OPENBLAS_NUM_THREADS', 'OMP_NUM_THREADS'): os.environ.setdefault(limit, '1')
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.realpath(os.path.join(HERE, '..', '..', '..', '..'))
for folder in ('music', 'sfx', os.path.join('sound', 'own', 'chip'), os.path.join('sound', 'own', 'effects', 'forms')):
	if os.path.join(ROOT, folder) not in sys.path: sys.path.insert(0, os.path.join(ROOT, folder))
from dataclasses import replace
import numpy as np
import chip, measure, native, pixtone, recipes, sources
import convert						# (sfx/convert.py)

PROGRAM = os.path.join(ROOT, 'build', 'original', 'game', 'Doukutsu.exe')
BUILT = os.path.join(ROOT, 'build', 'own', 'effects', 'forms')
# Three random orders of 256 steps, for originals with other noise: what is chance shows between them. They stand here so that no version of numpy can change them
ORDERS = (
	'1d8a0d4e9b78cc07b799a77c502b63159c7f965617690e5a067e0116436edc54cf08ac98e2eb053bb518137b576a7d1f49c36ce48514b2e0df34ce3f58c1c675c9fcaa88f26761d92fcb09bd9f1b46e7976b2895ab83862c043df9a679125351b84fc4106f821aa24a36413942d72677c0dab471a3fac52220afad60e930f7871e5e25e88f8d946d91476570dbed11d81c938ce6b09023c8f19d4b8bec8ef83759d02d9edd80fdbebcde3c72d5b640d15cb1c20f27fbeff07a38d45b0352bf3ebab35fa1d3446821e129ee731989b9e5647400d6c7764de331928455a55d810b0ceafef4a80a3af59aa42e353262022a4cca33244548a0a9aed2f6cdbb66f3ff',
	'e688b6874378a24e1a7f2aeb8bad3dda610bccf6fa30d6f0bbee91ea597e568ae86e2f05fdb17427845df476c24a20e2b88c35517224c9dd008f2d2634473bf8a1b071bd81ff17d3452332f9020a931b52c06242c7f30fe19697b490044bd26b50edd80eabde70b30d73cd688e7bc45c993833dfeff7a84cf528c65fb5f18d6c467760869492f207369a831954fb1cdcdb41750985d79b2c5513cefc3112aee9aaaf9cc5a93e08e5b73f06ec221d951589a75b66fee703d94fa30ca021a65714495a9e447c65d129ba379867a52bbf80bc3cace3bec33acad040cfa46a2e105e186f7dc84d58d43916018279b9b2cb7a6de09fe411536925d59d1f1e636448c1',
	'7b7248633cdcfabcd8928fb485b53e78566817b6ac75067c18bdadcca4cdc86c2a9f1c9c555ca3f2aa2213f0a91b8370c02bb720e8a74d625d7a016f60152d0c47d2f9539baedfa2b019c38afb573f79c612a591977674f184eeb2fcb371528d235b80f64088696aca43e5f36454250b963a7ee951ed82141641eacefdddbb3559d48b30d58eff382e3381299877d0111fd61ec402654b0f8c45af449ede0342abda0087d3c2cf4ebea6cbe1bfba2c6e9ab16604e7c97d31ebe05a5f0afeece626e3b8d737995ea127d17f86346bd9e4091d3d67efc56d4cb973c1f40d289594584fa049f74a612f5010a8db9d08893246211ae23b07900e3924c73605f593f8',
)


def library():
	"""forms.c, built when it has changed."""
	source, made = os.path.join(HERE, 'forms.c'), os.path.join(BUILT, 'forms.so')
	if not os.path.exists(made) or os.path.getmtime(made) < os.path.getmtime(source):
		os.makedirs(BUILT, exist_ok=True)
		subprocess.run(['gcc', '-O2', '-ffp-contract=off', '-shared', '-fPIC', '-o', f'{made}.{os.getpid()}', source, '-lm'], check=True)
		os.replace(f'{made}.{os.getpid()}', made)
	return ctypes.CDLL(made)


C = library()


# ---- The original ------------------------------------------------------------------------------------------------

@functools.lru_cache(None)
def effects(): return {n: p for n, p in pixtone.load_effects(PROGRAM).items() if n in recipes.NAMES}


@functools.lru_cache(None)
def original(number): return convert.original_sound(number, effects()[number])


@functools.lru_cache(None)
def others(number):
	"""The original again, its noise in another order (none if it has no noise)."""
	if not any(p.main.wave == pixtone.NOISE_WAVE for p in effects()[number]): return ()
	parts = [replace(p, main=replace(p.main, wave=6)) if p.main.wave == pixtone.NOISE_WAVE else p for p in effects()[number]]
	kept, out = pixtone.WAVE_TABLE, []			# (the noise that swings the pitch stays: it is a little tune of its own)
	try:
		for order in ORDERS:
			pixtone.WAVE_TABLE = np.vstack([kept, kept[pixtone.NOISE_WAVE][list(bytes.fromhex(order))]])
			out.append(convert.original_sound(number, parts))
	finally: pixtone.WAVE_TABLE = kept
	return tuple(out)


def cut(sound, number):
	"""Ours from its first sound on, no longer than the original and 50 ms."""
	loud = np.nonzero(np.abs(sound) > .001)[0]
	begin = loud[0] if len(loud) else 0
	want = original(number)
	first = np.nonzero(np.abs(want) > .001)[0][0]
	return sound[max(0, begin - first):][:len(want) + 1600]


def brr(data, loop=0):
	data = np.asarray(data, float)
	return {'brr': native.brr_encode(data, loop)[0].hex(), 'loop': None if loop is None else loop // 16 * 9}


def loudness_pair(level):
	"""(gain, volume) for a level: 1 is volume 63 at full gain. The gain has 128 steps, and quiet moments get a smaller volume and so finer steps."""
	level = min(max(float(level), 0), 2)
	volume = 127 if level > 1 else 63 if level > .12 else 16
	return min(127, round(level * 63 / volume * 127)), volume


def sheet_from(pieces, tick):
	"""A sheet from [(Source, first tick, last tick + 1, ...)] as convert.make_sources gives them. Pitch and level are set in every tick."""
	waves, steps, now = {}, [], 0.0
	for source, first, last, *_ in pieces:
		if source.name not in waves: waves[source.name] = brr(source.data, 0 if source.loop else None)
		before = {}
		for i in range(first, last):
			gain, volume = loudness_pair(source.level[i])
			want = dict(gain=gain, volume=volume, pitch=int(round(source.pitch[i])))
			if source.speed is not None: want['noise'] = int(source.speed[i])
			elif i == first: want['noise'] = None
			new = {k: v for k, v in want.items() if before.get(k, 'x') != v}
			if i == first: new |= {'wave': source.name, 'on': 1}
			before |= want
			if new: steps.append([round(now, 3), new])
			now += tick * 1000
	steps.append([round(now, 3), {'off': 1}])
	return {'waves': waves, 'steps': steps}


# ---- The tools of sfx/ with other settings ---------------------------------------------------------------------------

class Settings:
	"""Changes the tools of sfx/ for a while: tick in ms, top in dB, finer = how many times the samples a second of every sample."""
	def __init__(self, tick=8, top=12, finer=1, coarse=False): self.new, self.coarse = (tick / 1000, top, finer), coarse
	def __enter__(self):
		"""Keeps the tools' own settings and puts ours in their place; __exit__ puts them back."""
		self.old = sources.TICK, sources.TICK_SAMPLES, sources.FAST_TREMOLO, sources.compensate, sources.wave, sources.mix
		tick, top, finer = self.new
		sources.COARSE = self.coarse
		sources.TICK, sources.TICK_SAMPLES, sources.FAST_TREMOLO = tick, pixtone.RATE * tick, .32 / tick
		plain, wave, mix = self.old[3:]
		sources.compensate = lambda data, limit=top: plain(data, limit)
		if finer != 1:
			sources.wave = lambda parts, index, size=None: wave(parts, index, int(round(wave(parts, index, size).data.size * finer / 16)) * 16)
			sources.mix = lambda parts, which, lead=0, rate=16000, *a, **k: mix(parts, which, lead, rate * finer, *a, **k)
	def __exit__(self, *_):
		sources.COARSE = False
		sources.TICK, sources.TICK_SAMPLES, sources.FAST_TREMOLO, sources.compensate, sources.wave, sources.mix = self.old


def with_start(number, source, first, tick, seconds):
	"""Puts the original's own first `seconds` before the round of a source. The sample then has a one-shot piece and the round. Returns the wave."""
	at = np.arange(int(seconds / tick) + 2) * tick
	speed = np.interp(np.arange(0, seconds, 1 / 32000), at, source.pitch[first:first + len(at)][np.minimum(np.arange(len(at)), len(source.pitch) - first - 1)]) / 4096
	place = np.concatenate([[0], np.cumsum(speed)])
	size = max(16, int(place[-1]) // 16 * 16)
	sound = np.pad(original(number), (0, 3200))
	begin = np.nonzero(np.abs(sound) > .001)[0][0]
	ratio = min(1, speed.min())			# what the sample can not hold is taken out before, or it would come back as another tone
	if ratio < 1: sound = band(sound, 0, 16000 * ratio)
	when = np.interp(np.arange(size), place, np.arange(len(place)))
	level = source.level[np.minimum((when / 32000 / tick).astype(int) + first, len(source.level) - 1)]
	piece = np.interp(when + begin, np.arange(len(sound)), sound) / np.maximum(level, source.level.max() * .02)
	piece = sources.compensate(np.concatenate([piece, np.zeros(size)]))[:size]
	fade = min(48, size // 2)
	ramp = np.linspace(0, 1, fade, endpoint=False)
	piece[-fade:] = piece[-fade:] * (1 - ramp) + np.tile(source.data, fade // len(source.data) + 1)[-fade:] * ramp
	piece = np.clip(piece, -.98, .98)
	return brr(np.concatenate([piece, source.data]), size)


def measure_to_rate(sound, rate): return measure.to_rate(sound, 32000, rate)


# ---- The ear's picture of a sound: after Zwicker, simplified; no standard's exact numbers ------------------------------

RATE, HOP = 32000, 64				# 2 ms
LEVEL = 86.0						# dB SPL of a mean square of 1: the loudest effects then play at about 75 to 80 dB
DZ = .5
Z = np.arange(.25, 23.6, DZ)
WINDOWS = ((2048, 0, 300), (1024, 300, 900), (512, 900, 2500), (256, 2500, 16001))		# samples, from Hz, to Hz


def bark(f): return 13 * np.arctan(.00076 * f) + 3.5 * np.arctan((f / 7500) ** 2)


def _tables():
	"""What `picture` needs once and for all: (windows and their bands, the quietest that is heard in each band, what the outer ear adds, how
	much each band covers of the others, the middle of each band in Hz)."""
	banks = []
	for size, low, high in WINDOWS:
		f = np.fft.rfftfreq(size, 1 / RATE)
		w = np.hanning(size)
		z = bark(f)
		fine = np.zeros((len(Z), len(f)))
		for i, c in enumerate(Z):
			fine[i] = np.clip(1 - np.abs(z - c) / DZ, 0, 1)
			if fine[i].sum() == 0: fine[i, np.abs(z - c).argmin()] = min(1, DZ / max(np.diff(z)[max(0, np.abs(z - c).argmin() - 1)], 1e-9))
		fine[:, f < 25] = 0
		centre = np.interp(Z, bark(np.arange(16001.)), np.arange(16001.))
		use = (centre >= low) & (centre < high)
		banks.append((size, w, fine * use[:, None] * 2 / (w ** 2).sum() / size))
	centre = np.interp(Z, bark(np.arange(16001.)), np.arange(16001.)) / 1000
	quiet = 3.64 * centre ** -.8 - 6.5 * np.exp(-.6 * (centre - 3.3) ** 2) + 1e-3 * centre ** 4
	ear = np.where(centre > 1, 6.0 * np.exp(-.6 * (centre - 3.3) ** 2), 0)
	d = Z[:, None] - Z[None, :]			# from band j into band i
	spread = 10 ** np.where(d < 0, 2.7 * d, -1.2 * d)
	return banks, 10 ** (np.minimum(quiet, 60) / 10), 10 ** (ear / 10), spread, centre * 1000


BANKS, QUIET, EAR, SPREAD, HERTZ = _tables()
FALL = np.exp(-HOP / RATE / np.interp(Z, [0, 24], [.012, .006]))		# energy that goes on covering after a loud moment


def power(x):
	"""Energy per band and 2 ms [time, band]."""
	n = len(x) // HOP + 1
	total = np.zeros((n, len(Z)))
	for size, w, bank in BANKS:
		padded = np.concatenate([np.zeros(size // 2), x, np.zeros(size)])
		block = padded[np.arange(n)[:, None] * HOP + np.arange(size)] * w
		total += (np.abs(np.fft.rfft(block, axis=1)) ** 2) @ bank.T
	return total


def picture(x):
	"""N'(time, band) in sone per Bark."""
	e = power(x) * 10 ** (LEVEL / 10) * EAR
	e = e @ SPREAD.T
	for i in range(1, len(e)): e[i] = np.maximum(e[i], e[i - 1] * FALL)
	return .08 * QUIET ** .23 * (np.maximum(.5 + .5 * e / QUIET, 1) ** .23 - 1)


def smooth(image, ms):
	width = max(1, int(round(ms / 2)) | 1)
	if width == 1: return image
	padded = np.pad(np.cumsum(np.pad(image, ((width // 2 + 1, width // 2), (0, 0))), axis=0), ((0, 0), (0, 0)))
	return (padded[width:] - padded[:-width]) / width


def band(x, low, high):
	s, f = np.fft.rfft(x), np.fft.rfftfreq(len(x), 1 / RATE)
	return np.fft.irfft(s * ((f >= low) & (f < high)), len(x))


# ---- The chip ----------------------------------------------------------------------------------------------------

DIRECTORY, SAMPLES, FIRST = 0x0300, 0x0800, 200		# first: ms of silence before step 0
FULL = 63 / 128				# what amplitude 1 of the original becomes at the chip's output


def memory(sheet):
	"""64 KB with the samples of the sheet, and {wave: its number}."""
	ram, at, numbers, known = bytearray(65536), SAMPLES, {}, {}
	for name, wave in sheet['waves'].items():
		key = wave['brr'], wave['loop']
		if key not in known:
			data, n = bytes.fromhex(wave['brr']), len(known)
			if at + len(data) > 65536: raise SystemExit('form_base.py: the samples do not fit into the sound memory')
			loop = at + (wave['loop'] or 0)
			ram[at:at + len(data)] = data
			ram[DIRECTORY + 4 * n:DIRECTORY + 4 * n + 4] = bytes([at & 255, at >> 8, loop & 255, loop >> 8])
			known[key], at = n, at + len(data)
		numbers[name] = known[key]
	return bytes(ram), numbers


def writes(sheet, numbers):
	"""The register writes of the sheet, played by the first voice: [(cycle, register, value)]."""
	out = []
	for time, changes in sheet['steps']:
		at = int(round((FIRST + time) * 1024))
		put = lambda register, value: out.append((at, register, int(value) & 255))
		if 'wave' in changes: put(4, numbers[changes['wave']])
		if 'pitch' in changes:
			pitch = int(np.clip(round(changes['pitch']), 0, 0x3fff))
			put(2, pitch); put(3, pitch >> 8)
		if 'volume' in changes: put(0, changes['volume']); put(1, changes['volume'])
		if 'gain' in changes: put(5, 0); put(7, changes['gain'])
		if 'noise' in changes:
			if changes['noise'] is not None: put(0x6c, 0x20 | changes['noise'])
			put(0x3d, int(changes['noise'] is not None))
		if changes.get('off'): put(0x5c, 1)
		if changes.get('on'): put(0x5c, 0); put(0x4c, 1)
	return out


def play(sheet, seconds):
	"""What the chip makes of a sheet, from step 0 on. Nothing goes to a loudspeaker."""
	ram, numbers = memory(sheet)
	rows = [(0, 0x6c, 0x20), (0, 0x5d, DIRECTORY >> 8), (0, 0x0c, 127), (0, 0x1c, 127), (0, 0x2c, 0), (0, 0x3c, 0), (0, 0x4d, 0), (0, 0x2d, 0), (0, 0x3d, 0), (0, 0x5c, 255)] + writes(sheet, numbers)
	log = np.zeros(len(rows), chip.LOG)
	log['cycle'], log['register'], log['value'] = zip(*rows)
	return chip.play(ram, log, FIRST / 1000 + seconds)[FIRST * 32:].mean(1) / 32768 / FULL


def sixteen(data): return np.round(np.clip(data, -1, 1) * 32767).astype('<i2').astype(float) / 32768		# as a WAV file holds it
