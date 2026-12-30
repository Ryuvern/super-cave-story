# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Recordings: sound effects (and jingles) that come out of the ROM through ring E, played with score_ring.

	blocks, steps, volume = record(n)			effect n of the original, computed as its program does it, without the end that nobody hears
	blocks, steps, volume = encode(sound)			any sound at 32,000 Hz, mono, 1 = the loudness of a voice at volume FULL
	python3 sound/own/effects/recordings.py			writes build/own/effects/recordings/NNN.brr and says how big they are

blocks	the chip's packed samples at pitch 2728 = 21,312.5 a second: 9 bytes for 16 samples. The header of every 108th block has its lowest two bits set (end, loop), all others have them clear:
	so the ring of 108 blocks closes by itself, and nobody has to change a byte on the way
steps	of 2 ms until its last block has sounded: a voice reads 341 / 128 blocks a step
volume	what TAKE gives the voice for both sides, 0 to 127

The chip smooths between two samples and so takes away treble: 61 f^2 + 32 f^4 dB, f = frequency / rate (sfx/sources.py). That is made up for beforehand, up to TREBLE dB."""
import functools, os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.realpath(os.path.join(HERE, '..', '..', '..'))
sys.path[:0] = [os.path.join(ROOT, 'sfx'), os.path.join(ROOT, 'music')]
import numpy as np
import native, pixtone, recipes, sources
import convert as original				# (sfx/convert.py: it says how the original's own program sounds)
PITCH, RING, BLOCK = 2728, 108, 16
CHIP = 32000						# samples a second at pitch 4096
RATE = PITCH / 4096 * CHIP
TREBLE = 18
FULL = 255 * 64 / 256					# (score.py)
QUIET = 10 ** (-54 / 20)				# what is softer than this beside its loudest moment is cut off at both ends
# Where the end of an effect may go: from the moment on in which it has fallen so many dB under its loudest 5 ms for good. Chosen for each one so that the ear finds at most 0.03 more
# between it and the original, where 1 can hardly be told apart. Together that is 4,518 bytes of the ROM
ENDS = {6: 30, 11: 33, 17: 33, 25: 30, 27: 24, 29: 27, 35: 27, 38: 27, 44: 24, 56: 24, 62: 24, 63: 24, 64: 24, 72: 36, 101: 30, 103: 27, 104: 30, 115: 33, 116: 24}
# What a recording may hold, as a part of half its rate; the rest is left out. 65 has an overtone at 10,545 Hz, which .97 (10,337 Hz) would cut off
WIDE, WIDER = .97, {65: .99}
PROGRAM = os.path.join(ROOT, 'build', 'original', 'game', 'Doukutsu.exe')
OUT = os.path.join(ROOT, 'build', 'own', 'effects', 'recordings')


@functools.lru_cache(None)
def parts(): return {n: p for n, p in pixtone.load_effects(PROGRAM).items() if n in recipes.NAMES}


@functools.lru_cache(None)
def sound(n):
	"""Effect n as the original's program computes it, at 32,000 Hz; 1 = the amplitude 128 of its 8 bits."""
	return np.asarray(original.original_sound(n, parts()[n]), float)


def ended(n):
	"""Effect n without the end that nobody hears (ENDS); it fades in the last 4 ms."""
	x = sound(n)
	if n not in ENDS: return x
	loud = np.sqrt(np.convolve(x ** 2, np.ones(160) / 160, 'same'))
	end = np.flatnonzero(loud > loud.max() * 10 ** (-ENDS[n] / 20))[-1]
	x = x[:end].copy()
	x[-128:] *= np.linspace(1, 0, 128)
	return x


def slower(x, rate=None, wide=WIDE):
	"""32,000 samples a second become `rate` of them (RATE, if nothing is said), with nothing left above `wide` of half of that."""
	rate = rate or RATE
	step = CHIP / rate
	count = max(-(-int(len(x) / step) // BLOCK), 1) * BLOCK
	padded = np.pad(x, (0, int(count * step) + 65 - len(x)))
	padded = np.pad(padded, (0, len(padded) & 1))
	spectrum, size = np.fft.rfft(padded), len(padded)
	spectrum[np.fft.rfftfreq(size, 1 / CHIP) > rate / 2 * wide] = 0
	fine = np.fft.irfft(np.concatenate([spectrum, np.zeros(3 * size // 2)]), 4 * size) * 4		# (four times as many samples in between: straight lines are enough then)
	return np.interp(np.arange(count) * step * 4, np.arange(4 * size), fine)


def encode(x, treble=TREBLE, wide=WIDE):
	"""(blocks, steps, volume) of a sound for ring E. x: samples at the chip's 32,000 Hz. The silence at both ends goes, the treble that the chip
	takes away is given back, and the loop flags stand on the last block of every ring."""
	x = np.asarray(x, float)
	loud = np.flatnonzero(np.abs(x) > np.abs(x).max() * QUIET)
	if not len(loud): raise SystemExit('recordings.py: silence cannot be a recording')
	x = x[max(0, loud[0] - 8):loud[-1] + 33]
	data, scale = sources.normalise(sources.compensate(slower(x, wide=wide), treble))
	volume = FULL / scale
	if volume > 127: raise SystemExit(f'recordings.py: too loud, the volume would have to be {volume:.0f}')
	volume = max(1, round(volume))
	blocks = np.frombuffer(native.brr_encode(data, None)[0], np.uint8).reshape(-1, 9).copy()
	blocks[:, 0] &= 0xfc
	blocks[RING - 1::RING, 0] |= 3
	return blocks.tobytes(), steps(len(blocks)), volume


def steps(count): return -(-count * 128 // 341)


def record(n): return encode(ended(n), wide=WIDER.get(n, WIDE))


def main():
	import effects
	os.makedirs(OUT, exist_ok=True)
	total = 0
	for n in sorted(effects.ROM):
		blocks, wide, volume = record(n)
		open(os.path.join(OUT, f'{n:03}.brr'), 'wb').write(blocks)
		total += len(blocks)
		print(f'{n:4} {recipes.NAMES[n]:18}{len(blocks):7} bytes{wide * .002:7.3f} s  volume {volume}')
	print(f'{len(effects.ROM)} recordings, {total:,} bytes')


if __name__ == '__main__': main()
