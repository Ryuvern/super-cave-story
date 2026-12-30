// Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
//
// The slow inner loops of the music converter: mixing one voice of the original player, resampling, and BRR encoding.
// Built as a shared library and called from Python (native.py).

#include <math.h>
#include <stdint.h>
#include <string.h>

// Adds one voice to a stereo mix, with straight lines between its samples.
//
//	out          stereo mix, `first` and `count` in frames
//	wave, length the buffer that is played, looped if `loops`, else silent after its end
//	*position    where in the buffer to start; updated to where it stopped
//	step         buffer samples per output frame
void mix_voice(float *out, long first, long count, const float *wave, int length, int loops, double *position, double step,
		float left, float right) {
	double at = *position;
	for (long i = first; i < first + count; i++) {
		if (at >= length) {
			if (!loops) break;
			at = fmod(at, length);
		}
		int index = (int)at;
		float value = wave[index];
		int next = index + 1 < length ? index + 1 : loops ? 0 : index;
		value += (wave[next] - value) * (float)(at - index);
		out[2 * i] += value * left;
		out[2 * i + 1] += value * right;
		at += step;
	}
	*position = at;
}

// Filters a stereo signal with `taps` (length `count`) and keeps every `factor`-th frame.
void decimate(const float *in, long frames, const float *taps, int count, int factor, float *out) {
	for (long o = 0; o * factor < frames; o++) {
		float left = 0, right = 0;
		long start = o * factor - count / 2;
		int from = start < 0 ? -start : 0, to = start + count > frames ? frames - start : count;
		const float *at = in + 2 * start;
		for (int t = from; t < to; t++) {
			left += taps[t] * at[2 * t];
			right += taps[t] * at[2 * t + 1];
		}
		out[2 * o] = left;
		out[2 * o + 1] = right;
	}
}

static int clamp16(int v) { return v < -32768 ? -32768 : v > 32767 ? 32767 : v; }

// The S-DSP's prediction from the two samples before it (stored doubled, as in the hardware).
static int predict(int filter, int p1, int p2) {
	p2 >>= 1;
	switch (filter) {
		case 1: return (p1 >> 1) + (-p1 >> 5);
		case 2: return p1 - p2 + (p2 >> 4) + (p1 * -3 >> 6);
		case 3: return p1 - p2 + (p1 * -13 >> 7) + (p2 * 3 >> 4);
	}
	return 0;
}

// Decodes one nibble as the S-DSP does. `p1` and `p2` are the stored (doubled) samples before it.
static int decode(int nibble, int shift, int filter, int p1, int p2) {
	int s = shift <= 12 ? (nibble << shift) >> 1 : (nibble < 0 ? -2048 : 0);
	s = clamp16(s + predict(filter, p1, p2));
	return (int16_t)(s * 2);
}

// Decodes a whole BRR sample to doubled 15-bit values, starting from the history (*p1, *p2), which is updated.
void brr_decode(const uint8_t *brr, int blocks, int *p1, int *p2, int16_t *out) {
	for (int b = 0; b < blocks; b++) {
		int shift = brr[9 * b] >> 4, filter = brr[9 * b] >> 2 & 3;
		for (int i = 0; i < 16; i++) {
			int byte = brr[9 * b + 1 + i / 2], nibble = i & 1 ? byte & 15 : byte >> 4;
			int v = decode(nibble > 7 ? nibble - 16 : nibble, shift, filter, *p1, *p2);
			*p2 = *p1; *p1 = v;
			if (out) out[16 * b + i] = v;
		}
	}
}

#define BEAM 48
typedef struct { double error; int p1, p2; uint8_t data[9]; int parent; } State;

// Encodes `blocks` blocks of 16 samples with a beam search over filter, shift and nibbles.
//
//	in        wanted samples, in the same doubled 15-bit scale the decoder gives
//	loop      first block of the loop, or -1. That block uses filter 0, so every pass of the loop decodes the same.
//	Returns the squared error. Three samples in a row at the most negative value cannot occur: values stay within +-30000.
double brr_encode(const double *in, int blocks, int loop, uint8_t *out) {
	enum { MAXBLOCKS = 4096 };
	static __thread State beam[MAXBLOCKS + 1][BEAM];
	static __thread int counts[MAXBLOCKS + 1];
	if (blocks > MAXBLOCKS) return -1;
	beam[0][0] = (State){0};
	counts[0] = 1;
	for (int b = 0; b < blocks; b++) {
		counts[b + 1] = 0;
		State *next = beam[b + 1];
		int *found = &counts[b + 1];
		for (int s = 0; s < counts[b]; s++) for (int filter = 0; filter < 4; filter++) {
			if (filter && (b == 0 || b == loop)) break;
			for (int shift = 0; shift <= 12; shift++) for (int bias = 0; bias < 2; bias++) {
				State c = beam[b][s];
				c.parent = s;
				memset(c.data, 0, 9);
				c.data[0] = shift << 4 | filter << 2;
				double limit = *found == BEAM ? next[BEAM - 1].error : 1e300;
				for (int i = 0; i < 16 && c.error < limit; i++) {
					double want = in[16 * b + i];
					int f = predict(filter, c.p1, c.p2);
					double exact = (want / 2 - f) * 2 / (1 << shift);
					int n0 = (int)floor(exact), best = 0, bestv = 0;
					double beste = 1e300;
					// Look at the two nearest nibbles; with bias, also weigh in where the next sample can go.
					for (int n = n0; n <= n0 + 1; n++) {
						int k = n < -8 ? -8 : n > 7 ? 7 : n;
						int v = decode(k, shift, filter, c.p1, c.p2);
						double e = (v - want) * (v - want);
						if (v > 30000 || v < -30000) e += 1e9;
						if (bias && i < 15) {
							int g = predict(filter, v, c.p1);
							double r = (in[16 * b + i + 1] / 2 - g) * 2 / (1 << shift);
							int m = (int)floor(r + 0.5);
							m = m < -8 ? -8 : m > 7 ? 7 : m;
							int w = decode(m, shift, filter, v, c.p1);
							e += (w - in[16 * b + i + 1]) * (w - in[16 * b + i + 1]);
						}
						if (e < beste) { beste = e; best = k; bestv = v; }
					}
					c.error += (bestv - want) * (bestv - want) + (bestv > 30000 || bestv < -30000 ? 1e9 : 0);
					c.data[1 + i / 2] |= (best & 15) << (i & 1 ? 0 : 4);
					c.p2 = c.p1; c.p1 = bestv;
				}
				if (c.error >= limit) continue;
				int at = *found, twin = 0;
				for (int k = 0; k < *found; k++) if (next[k].p1 == c.p1 && next[k].p2 == c.p2) { twin = 1; at = k; break; }
				if (twin) { if (next[at].error <= c.error) continue; memmove(&next[at], &next[at + 1], (*found - at - 1) * sizeof(State)); (*found)--; }
				at = *found < BEAM ? (*found)++ : BEAM - 1;
				while (at > 0 && next[at - 1].error > c.error) { next[at] = next[at - 1]; at--; }
				next[at] = c;
			}
		}
	}
	double error = beam[blocks][0].error;
	int s = 0;
	for (int b = blocks; b > 0; b--) {
		memcpy(out + 9 * (b - 1), beam[b][s].data, 9);
		s = beam[b][s].parent;
	}
	out[9 * (blocks - 1)] |= loop >= 0 ? 3 : 1;
	return error;
}
