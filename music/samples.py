# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""What the S-DSP and the ear do to a waveform of the original, and the pitches of its keys."""
import functools, math
import numpy as np
from original import program

# Octaves that play the same buffer in the original program can share a sample.
OCTAVE_CLASS = [0, 0, 2, 2, 4, 5, 6, 6]


@functools.lru_cache(None)
def gaussian_table():
	"""Returns the S-DSP's 512 interpolation weights, by the formula of the ares emulator."""
	k = 0.5 + np.arange(512)
	r = np.sin(math.pi * k * 1.280 / 1024) * ((np.cos(math.pi * k * 2 / 1023) - 1) * 0.5 + (np.cos(math.pi * k * 4 / 1023) - 1) * 0.08 + 1) / k
	return r[::-1]


def interpolation_gain(frequency):
	"""Returns what the S-DSP's interpolation leaves of a frequency, given in cycles per stored sample (0 to 0.5)."""
	half = gaussian_table()	# rises from the edge of the window to its middle
	t = (np.arange(512) - 511.5) / 256
	f = np.atleast_1d(np.asarray(frequency, float))
	return (half[None] * np.cos(2 * math.pi * f[:, None] * t[None])).sum(1) / half.sum()


def hearing_weight(frequency):
	"""Returns the A-weighting gain of a frequency in Hz."""
	f2 = np.maximum(np.asarray(frequency, float), 1) ** 2
	return 1.2589 * 12194 ** 2 * f2 ** 2 / ((f2 + 20.6 ** 2) * np.sqrt((f2 + 107.7 ** 2) * (f2 + 737.9 ** 2)) * (f2 + 12194 ** 2))


def harmonics(buffer):
	"""Returns the complex harmonics of one cycle as the original plays it, with straight lines between its samples."""
	size = len(buffer)
	h = np.fft.rfft(buffer)[:size // 2] / size * 2
	h[0] = 0	# a constant offset is silent but costs range
	return h * np.sinc(np.arange(size // 2) / size) ** 2


def key_pitch(key):
	"""Returns the frequency in Hz of an Organya key without its track's tuning."""
	return program.NOTE_NAMES_HZ[key % 12] * program.OCTAVE[min(key // 12, 7)] / 8
