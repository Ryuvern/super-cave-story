# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Changes the sample rate of a sound."""
import numpy as np

RATE = 32000


def to_rate(samples, old, new=RATE):
	"""Changes the sample rate through the spectrum (no aliases). Silence is added so that the ends do not touch."""
	pad = old // 5
	padded = np.concatenate([samples, np.zeros(pad + (-(len(samples) + pad)) % 441)])
	size = int(round(len(padded) * new / old))
	spectrum = np.fft.rfft(padded)
	out = np.zeros(size // 2 + 1, complex)
	keep = min(len(out), len(spectrum))
	out[:keep] = spectrum[:keep]
	return (np.fft.irfft(out, size) * size / len(padded))[:int((len(samples) + pad // 4) * new / old)]
