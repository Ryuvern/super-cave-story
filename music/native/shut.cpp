// Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
//
// BRR encoder for a round that is shut: blocks that begin from a given state of the chip (s1, s2: its last two decoded samples) and, if asked, END at exactly given samples. A wave coded from the state it
// ends with decodes the same in every round, sample for sample, although no block of it stands alone (filter 0). Used by music/faithful/shut.py; brrl.cpp does the like for loops (it leads an end near a state, not onto it).
// Beam search over filter, range and nibbles together; in a last block that must end exactly, many more ways are kept, each with another state, and only those that hit both samples are left.
// Built as a shared library (Makefile: shut.so). Samples are in the decoder's scale: 16 bit, even numbers.
#include <algorithm>
#include <cstdint>
#include <cstring>
#include <cmath>
#include <vector>
static inline int clamp16(int v) { return v < -32768 ? -32768 : v > 32767 ? 32767 : v; }
static inline int predict(int f, int p1, int p2) { p2 >>= 1;
	switch(f) { case 1: return (p1 >> 1) + (-p1 >> 5); case 2: return p1 - p2 + (p2 >> 4) + (p1 * -3 >> 6); case 3: return p1 - p2 + (p1 * -13 >> 7) + (p2 * 3 >> 4); } return 0; }
static inline int decode(int n, int shift, int pred) { int s = (n << shift) >> 1; s = clamp16(s + pred); return (int16_t)(s * 2); }
struct Path { double cost; int p1, p2, parent; uint8_t data[9]; };
struct Mini { double cost; int p1, p2; uint8_t data[9]; };
static const double FAR = 30500;		// (no sample beyond: three of them in a row overflow the chip's smoothing)

// want: 16 * blocks samples. first: the first block may predict from (s1, s2); else it has filter 0. pinned: the last two samples must be e2, e1 (the last one). width: ways kept from block to block;
// inner: ways kept inside a block; wide: the same in a last block that is pinned. only: 0-3 = every block has this filter (-1: any). Returns the squared error, or -1: no way ends there.
extern "C" double shut_encode(const double* want, int blocks, int width, int inner, int wide, int s1, int s2, int first, int e1, int e2, int pinned, int only, uint8_t* out) {
	std::vector<std::vector<Path>> beams(blocks + 1);
	Path zero{}; zero.p1 = s1; zero.p2 = s2; beams[0].push_back(zero);
	std::vector<Mini> now, cand;
	for(int b = 0; b < blocks; b++) {
		const bool last = pinned && b == blocks - 1;
		const int keep = last ? wide : inner;
		std::vector<Path> next; double limit = 1e300;
		for(size_t s = 0; s < beams[b].size(); s++) for(int f = 0; f < 4; f++) {
			if(f && b == 0 && !first) break;
			if(only >= 0 && f != only && !(b == 0 && !first)) continue;
			for(int shift = 0; shift <= 12; shift++) {
				const Path& p = beams[b][s];
				now.assign(1, Mini{}); now[0].cost = p.cost; now[0].p1 = p.p1; now[0].p2 = p.p2; now[0].data[0] = shift << 4 | f << 2;
				for(int i = 0; i < 16 && !now.empty(); i++) {
					cand.clear(); const double x = want[16 * b + i];
					const int must = last && i >= 14 ? (i == 14 ? e2 : e1) : 0;
					const int more = last && i >= 8 ? 1 : 0;		// (a step further on both sides: the ways must differ to meet the end)
					for(const Mini& m : now) {
						const int pred = predict(f, m.p1, m.p2);
						const int n0 = (int)std::floor(((last && i >= 14 ? must : x) / 2 - pred) * 2 / (1 << shift));
						int before = 99;
						for(int n = n0 - more; n <= n0 + 1 + more; n++) {
							const int k = n < -8 ? -8 : n > 7 ? 7 : n; if(k == before) continue; before = k;
							const int v = decode(k, shift, pred);
							if(last && i >= 14 && v != must) continue;
							const double e = v - x, cost = m.cost + e * e + (v > FAR || v < -FAR ? 1e12 : 0);
							if(cost >= limit) continue;
							Mini q = m; q.cost = cost; q.p2 = m.p1; q.p1 = v; q.data[1 + i / 2] |= (k & 15) << (i & 1 ? 0 : 4); cand.push_back(q);
						}
					}
					now.clear();
					if(last) {	// one way for each state: the others would only follow it
						std::sort(cand.begin(), cand.end(), [](const Mini& a, const Mini& b) { return a.p1 != b.p1 ? a.p1 < b.p1 : a.p2 != b.p2 ? a.p2 < b.p2 : a.cost < b.cost; });
						size_t kept = 0;
						for(size_t h = 0; h < cand.size(); h++) if(!kept || cand[h].p1 != cand[kept - 1].p1 || cand[h].p2 != cand[kept - 1].p2) cand[kept++] = cand[h];
						cand.resize(kept);
					}
					if((int)cand.size() > keep) { std::nth_element(cand.begin(), cand.begin() + keep - 1, cand.end(), [](const Mini& a, const Mini& b) { return a.cost < b.cost; }); cand.resize(keep); }
					std::sort(cand.begin(), cand.end(), [](const Mini& a, const Mini& b) { return a.cost < b.cost; });
					now = cand;
				}
				for(const Mini& m : now) { Path q; q.cost = m.cost; q.p1 = m.p1; q.p2 = m.p2; memcpy(q.data, m.data, 9); q.parent = (int)s;
					bool twin = false; for(auto& o : next) if(o.p1 == q.p1 && o.p2 == q.p2) { if(q.cost < o.cost) o = q; twin = true; break; }
					if(!twin) next.push_back(q);
					if(last) { limit = std::min(limit, q.cost); break; } }	// (they all end in the same state: only a cheaper way is worth following)
				if((int)next.size() > width * 2) { std::nth_element(next.begin(), next.begin() + width - 1, next.end(), [](const Path& a, const Path& b) { return a.cost < b.cost; }); next.resize(width); limit = 0; for(auto& o : next) limit = std::max(limit, o.cost); }
			}
		}
		if(next.empty()) return -1;
		std::sort(next.begin(), next.end(), [](const Path& a, const Path& b) { return a.cost < b.cost; }); if((int)next.size() > width) next.resize(width);
		beams[b + 1] = next;
	}
	int at = 0; const double cost = beams[blocks][0].cost;
	for(int b = blocks; b > 0; b--) { const Path& p = beams[b][at]; memcpy(out + 9 * (b - 1), p.data, 9); at = p.parent; }
	return cost;
}

// The states in which ONE block for want[0..15] can end, begun from the state (s1, s2): the cheapest `most` of them, by their squared error. ends: [last sample, the one before] each; costs beside. Returns how many.
extern "C" int shut_ends(const double* want, int inner, int s1, int s2, int most, int* ends, double* costs) {
	std::vector<Mini> all, now, cand;
	auto state = [](const Mini& a, const Mini& b) { return a.p1 != b.p1 ? a.p1 < b.p1 : a.p2 != b.p2 ? a.p2 < b.p2 : a.cost < b.cost; };
	auto single = [&](std::vector<Mini>& v) { std::sort(v.begin(), v.end(), state); size_t kept = 0; for(size_t h = 0; h < v.size(); h++) if(!kept || v[h].p1 != v[kept - 1].p1 || v[h].p2 != v[kept - 1].p2) v[kept++] = v[h]; v.resize(kept); };
	for(int f = 0; f < 4; f++) for(int shift = 0; shift <= 12; shift++) {
		now.assign(1, Mini{}); now[0].p1 = s1; now[0].p2 = s2;
		for(int i = 0; i < 16 && !now.empty(); i++) {
			cand.clear();
			for(const Mini& m : now) {
				const int pred = predict(f, m.p1, m.p2), n0 = (int)std::floor((want[i] / 2 - pred) * 2 / (1 << shift));
				int before = 99;
				for(int n = n0 - (i >= 12); n <= n0 + 1 + (i >= 12); n++) {
					const int k = n < -8 ? -8 : n > 7 ? 7 : n; if(k == before) continue; before = k;
					const int v = decode(k, shift, pred); if(v > FAR || v < -FAR) continue;
					Mini q = m; q.cost += (v - want[i]) * (v - want[i]); q.p2 = m.p1; q.p1 = v; cand.push_back(q);
				}
			}
			single(cand);
			std::sort(cand.begin(), cand.end(), [](const Mini& a, const Mini& b) { return a.cost < b.cost; });
			if((int)cand.size() > inner) cand.resize(inner);
			now = cand;
		}
		all.insert(all.end(), now.begin(), now.end());
	}
	single(all);
	std::sort(all.begin(), all.end(), [](const Mini& a, const Mini& b) { return a.cost < b.cost; });
	const int n = std::min(most, (int)all.size());
	for(int i = 0; i < n; i++) { ends[2 * i] = all[i].p1; ends[2 * i + 1] = all[i].p2; costs[i] = all[i].cost; }
	return n;
}
