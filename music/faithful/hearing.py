# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""What can be heard: a model of the ear, small and strict.

	loss(stem, rest)	how much is missing if `stem` is not played while `rest` sounds: dB in each 8 ms, each half Bark, the worse ear
	pattern(audio)		the excitation of the inner ear: power in each 8 ms and half Bark, both ears, spread as the ear spreads it

A sound is taken for inaudible if leaving it out moves no band of the ear by LEAST dB in any 8 ms. One dB is the smallest change that listeners find (Zwicker and Fastl, Psychoacoustics, 8.7: a change is heard
when the excitation moves by 1 dB anywhere). The spreading is the usual one: 27 dB a Bark towards low tones, 24 + 230 / f - 0.2 x level towards high ones (Terhardt 1979; also in ITU-R BS.1387), and behind
a sound the ear falls with 8 to 30 ms. A full wave is taken for 100 dB, which is louder than anybody plays it: so more is heard here than at home.
"""
import ctypes, os, subprocess
import numpy as np

RATE = 32000
SIZE, HOP = 1024, 256			# samples of a look (32 ms) and between two looks (8 ms)
LEAST = 1.0				# dB
FULL = 100				# dB that a full wave is taken for
STEP = 0.5				# Bark

_f = np.fft.rfftfreq(SIZE, 1 / RATE)
bark = lambda f: 13 * np.arctan(0.00076 * f) + 3.5 * np.arctan((f / 7500) ** 2)
_band = np.floor(bark(_f) / STEP).astype(int)
BANDS = int(_band.max()) + 1
MIDDLE = np.interp((np.arange(BANDS) + .5) * STEP, bark(np.linspace(0, 16000, 4000)), np.linspace(0, 16000, 4000))
_k = np.maximum(MIDDLE, 40) / 1000
QUIET = 10 ** ((3.64 * _k ** -.8 - 6.5 * np.exp(-.6 * (_k - 3.3) ** 2) + .001 * _k ** 4) / 10)		# (Terhardt's threshold in quiet, as power)
_first = np.minimum.reduceat(np.arange(len(_f)), np.searchsorted(_band, np.unique(_band)))
_there = np.unique(_band)
_window = np.hanning(SIZE)
_scale = 10 ** (FULL / 10) / (_window.sum() / 2) ** 2 / 1.5
_fall = np.exp(-HOP / RATE / (.008 + (.03 - .008) * np.minimum(1, 100 / np.maximum(MIDDLE, 100))))


def _library():
	here = os.path.dirname(os.path.abspath(__file__))
	made = os.path.join(here, '..', '..', 'build', 'music', 'native', 'ear.so')
	if not os.path.exists(made) or os.path.getmtime(made) < os.path.getmtime(os.path.join(here, 'ear.c')):
		os.makedirs(os.path.dirname(made), exist_ok=True)
		subprocess.run(['gcc', '-O3', '-ffp-contract=off', '-shared', '-fPIC', '-o', f'{made}.{os.getpid()}', os.path.join(here, 'ear.c'), '-lm'], check=True)
		os.replace(f'{made}.{os.getpid()}', made)
	return ctypes.CDLL(made)


_lib = _library()
_pointer = lambda a: a.ctypes.data_as(ctypes.c_void_p)


def looks(samples): return max(1, (samples - SIZE) // HOP + 1)


def pattern(audio):
	"""audio: [samples, 2], 1 = full, 32,000 a second. Returns [look, ear, band]."""
	if len(audio) < SIZE: audio = np.pad(audio, ((0, SIZE - len(audio)), (0, 0)))
	n = looks(len(audio))
	out = np.zeros((n, 2, BANDS), np.float32)
	steep, quick = (24 + 230 / np.maximum(MIDDLE, 50)).astype(np.float32), _fall.astype(np.float32)
	for ear in (0, 1):
		x = np.lib.stride_tricks.sliding_window_view(np.ascontiguousarray(audio[:, ear], np.float32), SIZE)[::HOP][:n]
		e, spread = np.zeros((n, BANDS), np.float32), np.zeros((n, BANDS), np.float32)
		for a in range(0, n, 512):
			power = np.abs(np.fft.rfft(x[a:a + 512] * _window, axis=1)) ** 2 * _scale
			e[a:a + 512, _there] = np.add.reduceat(power, _first, axis=1)
		_lib.spread(_pointer(e), ctypes.c_long(n), BANDS, ctypes.c_float(STEP), _pointer(steep), _pointer(quick), _pointer(spread))
		out[:, ear] = spread
	return out


def loss(stem, rest):
	"""stem, rest: patterns. dB that are missing without the stem: [look, band]; what is softer than the threshold in quiet counts for nothing."""
	return (10 * np.log10((stem + rest + QUIET) / (rest + QUIET))).max(axis=1)
