// Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
//
// The slow part of hearing.py: spreads the power of each band over its neighbours as the ear does.
// e: looks x bands, power; apart: Bark between two bands; steep[f] = 24 + 230 / f; quick[f]: what is left of a band's excitation after one look.
#include <math.h>

void spread(const float *e, long looks, int bands, float apart, const float *steep, const float *quick, float *out) {
	float down[128];
	for (int d = 0; d < bands; d++) down[d] = powf(10, -2.7f * apart * d);
	for (long t = 0; t < looks; t++) {
		const float *in = e + t * bands;
		float *to = out + t * bands;
		for (int g = 0; g < bands; g++) to[g] = 0;
		for (int f = 0; f < bands; f++) {
			if (in[f] <= 0) continue;
			float slope = steep[f] - 2 * log10f(in[f] + 1e-3f);
			if (slope < 4) slope = 4;
			float part = powf(10, -slope * apart / 10), x = in[f];
			for (int g = f; g < bands && x > 1e-4f; g++, x *= part) to[g] += x;
			for (int g = f - 1; g >= 0; g--) to[g] += in[f] * down[f - g];
		}
		if (t) for (int g = 0; g < bands; g++) { float before = to[g - bands] * quick[g]; if (before > to[g]) to[g] = before; }
	}
}
