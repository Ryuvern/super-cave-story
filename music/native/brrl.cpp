// Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
//
// BRR encoder for the inside of a loop: it may begin from a given state of the chip (s1, s2: the last two decoded samples; past0: the last errors), so that a loop's first block can predict from the
// loop's own end instead of starting anew with filter 0. Used by music/loops.py. The error may be weighed by a short filter (w, taps; {1} is the plain squared error) before it is counted.
// Beam search over filter, range and nibbles together. Built as a shared library (Makefile: brrl.so).
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <vector>
static inline int clamp16(int v) { return v < -32768 ? -32768 : v > 32767 ? 32767 : v; }
static inline int predict(int f, int p1, int p2) { p2 >>= 1;
	switch(f) { case 1: return (p1 >> 1) + (-p1 >> 5); case 2: return p1 - p2 + (p2 >> 4) + (p1 * -3 >> 6); case 3: return p1 - p2 + (p1 * -13 >> 7) + (p2 * 3 >> 4); } return 0; }
static inline int decode(int n, int shift, int pred) { int s = (n << shift) >> 1; s = clamp16(s + pred); return (int16_t)(s * 2); }
enum { MAXT = 32 };
struct Path { double cost; int p1, p2; double e[MAXT]; uint8_t data[9]; int parent; };
extern "C" double brrl_encode(const double* want, int blocks, int loop, const double* w, int taps, int width, int inner, uint8_t* out, int freeloop, int s1, int s2, const double* past0, const double* aimend) {	// aimend: {last sample, the one before it, weight}: where the loop should end, so that its first block, which predicts from there, finds what it was coded for
	std::vector<std::vector<Path>> beams(blocks + 1); Path zero{}; zero.p1 = s1; zero.p2 = s2; if(past0) memcpy(zero.e, past0, sizeof(double) * taps); beams[0].push_back(zero);
	struct Mini { double cost; int p1, p2; double e[MAXT]; uint8_t data[9]; };
	for(int b = 0; b < blocks; b++) {
		std::vector<Path> next; double limit = 1e300;
		for(size_t s = 0; s < beams[b].size(); s++) for(int f = 0; f < 4; f++) {
			if(f && ((b == 0 && !past0) || (b == loop && !freeloop))) break;
			for(int shift = 0; shift <= 12; shift++) {
				Mini now[8], cand[24]; int have = 1; const Path& p = beams[b][s];
				now[0].cost = p.cost; now[0].p1 = p.p1; now[0].p2 = p.p2; memcpy(now[0].e, p.e, sizeof p.e); memset(now[0].data, 0, 9); now[0].data[0] = shift << 4 | f << 2;
				for(int i = 0; i < 16 && have; i++) {
					int c = 0; const double x = want[16 * b + i];
					for(int h = 0; h < have; h++) {
						Mini& m = now[h]; double past = 0; for(int t = 1; t < taps; t++) past += w[t] * m.e[t - 1];
						const int pred = predict(f, m.p1, m.p2); const double aim = x - past;	// the value that would make the weighed error zero
						int n0 = (int)floor((aim / 2 - pred) * 2 / (1 << shift)); 
						for(int n = n0; n <= n0 + 1; n++) {
							int k = n < -8 ? -8 : n > 7 ? 7 : n; if(n == n0 + 1 && k == (n0 < -8 ? -8 : n0 > 7 ? 7 : n0)) continue;
							int v = decode(k, shift, pred); double e = v - x, ew = e + past; double cost = m.cost + ew * ew + (aimend && b == blocks - 1 && i >= 14 ? aimend[2] * (v - aimend[15 - i]) * (v - aimend[15 - i]) : 0) + (v > 30500 || v < -30500 ? 1e12 : 0);
							if(cost >= limit) continue;
							Mini& q = cand[c++]; q = m; q.cost = cost; memmove(q.e + 1, q.e, sizeof(double) * (MAXT - 1)); q.e[0] = e; q.p2 = m.p1; q.p1 = v; q.data[1 + i / 2] |= (k & 15) << (i & 1 ? 0 : 4);
						}
					}
					std::sort(cand, cand + c, [](const Mini& a, const Mini& b) { return a.cost < b.cost; });
					have = std::min(c, inner); for(int h = 0; h < have; h++) now[h] = cand[h];
				}
				for(int h = 0; h < have; h++) { Path q; q.cost = now[h].cost; q.p1 = now[h].p1; q.p2 = now[h].p2; memcpy(q.e, now[h].e, sizeof q.e); memcpy(q.data, now[h].data, 9); q.parent = s;
					bool twin = false; for(auto& o : next) if(o.p1 == q.p1 && o.p2 == q.p2) { if(q.cost < o.cost) o = q; twin = true; break; }
					if(!twin) next.push_back(q); }
				if((int)next.size() > width * 2) { std::nth_element(next.begin(), next.begin() + width - 1, next.end(), [](const Path& a, const Path& b) { return a.cost < b.cost; }); next.resize(width); limit = 0; for(auto& o : next) limit = std::max(limit, o.cost); }
			}
		}
		std::sort(next.begin(), next.end(), [](const Path& a, const Path& b) { return a.cost < b.cost; }); if((int)next.size() > width) next.resize(width);
		beams[b + 1] = next;
	}
	int at = 0; double cost = beams[blocks][0].cost;
	for(int b = blocks; b > 0; b--) { const Path& p = beams[b][at]; memcpy(out + 9 * (b - 1), p.data, 9); at = p.parent; }
	out[9 * (blocks - 1)] |= loop >= 0 ? 3 : 1;
	return cost;
}
