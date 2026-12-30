# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Python side of the helpers in native/: voice mixing, resampling and BRR."""
import ctypes, os, subprocess
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
BUILD = os.path.join(HERE, '..', 'build', 'music')
NATIVE = os.path.join(BUILD, 'native')
SPC_RATE = 32000


def _make(what):
	"""Builds a helper if its source is newer."""
	subprocess.run(['make', '-s', '-C', os.path.join(HERE, 'native'), '../../build/music/native/' + what], check=True)


def _library():
	_make('fast.so')
	lib = ctypes.CDLL(os.path.join(NATIVE, 'fast.so'))
	lib.brr_encode.restype = ctypes.c_double
	return lib


_lib = _library()
_pointer = lambda a: a.ctypes.data_as(ctypes.c_void_p)


def mix_voice(out, first, count, wave, loops, position, step, left, right):
	"""Adds one voice to the stereo float32 mix `out`. Returns the buffer position where it stopped."""
	at = ctypes.c_double(position)
	count = min(count, len(out) - first)
	if count > 0:
		_lib.mix_voice(_pointer(out), ctypes.c_long(first), ctypes.c_long(count), _pointer(wave), len(wave), int(loops),
			ctypes.byref(at), ctypes.c_double(step), ctypes.c_float(left), ctypes.c_float(right))
	return at.value


def lowpass(factor, taps_per_side=24):
	"""Returns the filter used before keeping one frame in `factor`: a Kaiser-windowed sinc, flat to 0.9 of the new limit."""
	n = np.arange(-taps_per_side * factor, taps_per_side * factor + 1)
	h = np.sinc(n * 0.95 / factor) * np.kaiser(len(n), 8)
	return (h / h.sum()).astype(np.float32)


def decimate(mix, factor):
	"""Lowers the rate of a stereo float32 signal by a whole factor."""
	taps, out = lowpass(factor), np.zeros(((len(mix) + factor - 1) // factor, 2), np.float32)
	mix = np.ascontiguousarray(mix, np.float32)
	_lib.decimate(_pointer(mix), ctypes.c_long(len(mix)), _pointer(taps), len(taps), factor, _pointer(out))
	return out


def brr_encode(samples, loop=None, closed=True):
	"""Encodes float samples (full scale 1.0, a whole number of blocks) to BRR. `loop` is the first looped sample.

	Returns (brr bytes, signal-to-noise ratio in dB).

	A loop that begins behind the first block is coded so that it does not tick each time it comes round (loops.py: its first block predicts from the loop's own end). closed=False
	gives the bytes of the plain coder (the loop's first block with filter 0). A sample that plays once, and one that loops from its first block, are coded by native/fast.c alone.
	"""
	if loop and closed:
		import loops
		return loops.closed(samples, loop)
	wanted = np.ascontiguousarray(samples, np.float64) * 32768
	assert len(wanted) % 16 == 0 and (loop is None or loop % 16 == 0)
	out = np.zeros(len(wanted) // 16 * 9, np.uint8)
	error = _lib.brr_encode(_pointer(wanted), len(wanted) // 16, -1 if loop is None else loop // 16, _pointer(out))
	return out.tobytes(), 10 * np.log10(max((wanted ** 2).sum(), 1e-9) / max(error, 1e-9))


def brr_decode(data, passes=1):
	"""Decodes BRR to floats (full scale 1.0) the way the S-DSP does. With `passes` > 1 the whole sample is repeated."""
	brr = np.frombuffer(data, np.uint8)
	p1, p2, parts = ctypes.c_int(0), ctypes.c_int(0), []
	for _ in range(passes):
		out = np.zeros(len(brr) // 9 * 16, np.int16)
		_lib.brr_decode(_pointer(brr), len(brr) // 9, ctypes.byref(p1), ctypes.byref(p2), _pointer(out))
		parts.append(out)
	return np.concatenate(parts) / 32768
