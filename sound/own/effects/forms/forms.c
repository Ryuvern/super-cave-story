// Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
//
// The slow parts of the fitting: the cheapest way through a curve of pitch or loudness, in three kinds of orders. form_base.py builds and calls it.
#include <float.h>
#include <math.h>
#include <stdlib.h>

// ---- form_waves.py, form_steps.py: pitch_pieces and volume_pieces of sfx/sequence.py, the same answers in a hundredth of the time
#define LONGEST 255
typedef struct { double cost; int from, kind, x, y, z, end; } Cut;
static int back(Cut *b, int n, int *out) {		// rows: first, end, kind, x, y, z
	int k = 0, i, e = n; while (e) { k++; e = b[e].from; }
	e = n; for (i = k - 1; i >= 0; i--) { int *r = out + 6 * i; r[0] = b[e].from; r[1] = e; r[2] = b[e].kind; r[3] = b[e].x; r[4] = b[e].y; r[5] = b[e].z; e = b[e].from; }
	return k;
}
static void put(Cut *b, int e, double cost, int from, int kind, int x, int y, int z, int end) { if (cost < b[e].cost) { Cut s = {cost, from, kind, x, y, z, end}; b[e] = s; } }
static double cents(double a, double b) { return 1200 * fabs(log2(fmax(a, 1) / fmax(b, 1))); }
static int ramp(int start, int goal, int ticks) { int d = abs(goal - start), s = (d + ticks - 1) / ticks; if (s < 1) s = 1; return s > 255 || goal == start ? 0 : s; }
static int along(int start, int goal, int speed, int k) { int v = goal > start ? start + k * speed : start - k * speed; return goal > start ? (v < goal ? v : goal) : (v > goal ? v : goal); }
// kinds: 0 play x | 1 slide to x at speed y | 2 play x, then slide to y at speed z
int pitch(int n, const double *p, const double *room, int *out) {
	Cut *b = malloc((n + 1) * sizeof(Cut)); int a, e, i; for (i = 0; i <= n; i++) b[i].cost = 1e18;
	b[0].cost = 0; b[0].end = -1;
	for (a = 0; a < n; a++) {
		if (b[a].cost > 1e17) continue;
		double sum = 0, cost = b[a].cost; int before = b[a].end, misses = 0;
		for (e = a + 1; e <= n && e <= a + LONGEST; e++) {
			int m = e - a, ok = 0, last = (int)rint(p[e - 1]), first = (int)rint(p[a]), s, good;
			sum += log(rint(p[e - 1]));
			int hold = (int)rint(exp(sum / m));
			for (good = 1, i = a; i < e && good; i++) good = cents(hold, p[i]) <= room[i];
			if (good) { ok = 1; put(b, e, cost + 4.01, a, 0, hold, 0, 0, hold); }
			if (a && (s = ramp(before, last, m))) {
				for (good = 1, i = a; i < e && good; i++) good = cents(along(before, last, s, i - a + 1), p[i]) <= room[i];
				if (good) { ok = 1; put(b, e, cost + 5, a, 1, last, last > before ? s : -s, 0, last); }
			}
			if (m > 2 && (s = ramp(first, last, m - 1))) {
				for (good = 1, i = a; i < e && good; i++) good = cents(along(first, last, s, i - a), p[i]) <= room[i];
				if (good) { ok = 1; put(b, e, cost + 9.02, a, 2, first, last, last > first ? s : -s, last); }
			}
			misses = ok ? 0 : misses + 1;
			if (misses > 12) break;
		}
	}
	n = back(b, n, out); free(b); return n;
}
static int slid(double start, double step, int k) { double v = (start * 256 + step * k) / 256; return (int)floor(v < 0 ? 0 : v > 255 ? 255 : v); }
// kinds: 0 volume x | 1 slide by x over z ticks | 2 volume x, slide by y over z ticks
int volume(int n, const double *v, const double *room, int *out) {
	Cut *b = malloc((n + 1) * sizeof(Cut)); int a, e, i; for (i = 0; i <= n; i++) b[i].cost = 1e18;
	b[0].cost = 0; b[0].end = -1;
	for (a = 0; a < n; a++) {
		double cost = b[a].cost, sum = 0, low = -1e18, high = 1e18; int before = b[a].end, m0 = (int)rint(v[a]), misses = 0;
		if (cost > 1e17) continue;
		for (e = a + 1; e <= n && e <= a + LONGEST; e++) {
			int m = e - a, goal = (int)rint(v[e - 1]), hold, good, by, ok = 0;
			sum += goal; hold = (int)rint(sum / m); low = fmax(low, v[e - 1] - room[e - 1]); high = fmin(high, v[e - 1] + room[e - 1]);
			if (hold >= low && hold <= high) { ok = 1; put(b, e, cost + 2, a, 0, hold, 0, 0, hold); }
			if (a && (by = goal - before)) {
				double step = rint(by * 256.0 / m);
				for (good = 1, i = 1; i <= m && good; i++) good = fabs(slid(before, step, i) - v[a + i - 1]) <= room[a + i - 1];
				if (good) { ok = 1; put(b, e, cost + (m <= 16 ? 2.5 : 4), a, 1, by, 0, m, slid(before, step, m)); }
			}
			if (n - a > 1 && goal != m0) {
				int start = (int)rint(m0 - (double)(goal - m0) / (m > 1 ? m - 1 : 1)); if (start < 0) start = 0; if (start > 255) start = 255;
				double step = rint((goal - start) * 256.0 / m);
				for (good = 1, i = 1; i <= m && good; i++) good = fabs(slid(start, step, i) - v[a + i - 1]) <= room[a + i - 1];
				if (good && goal != start) { ok = 1; put(b, e, cost + (m <= 16 ? 5 : 6), a, 2, start, goal - start, m, slid(start, step, m)); }
			}
			misses = ok ? 0 : misses + 1;
			if (misses > 60) break;
		}
	}
	n = back(b, n, out); free(b); return n;
}

// ---- form_rounds.py: a curve in holds and slopes
/* The cheapest way through a curve in holds and slopes. pitch: 1 = pitch (t in semitones, y the register), 0 = volume (t in dB, y 0..255 with floor added). */
int cheapest(int n, const double *t, const double *y, const double *w, double worth, double base, int pitch, int *cut, int *kind) {
	static double best[4097], c0[4097], c1[4097], c2[4097]; static int from[4097], how[4097];
	c0[0] = c1[0] = c2[0] = best[0] = 0;
	for (int i = 0; i < n; i++) { c0[i+1] = c0[i] + w[i]; c1[i+1] = c1[i] + w[i]*t[i]; c2[i+1] = c2[i] + w[i]*t[i]*t[i]; best[i+1] = DBL_MAX; }
	for (int b = 1; b <= n; b++) for (int a = b > 256 ? b - 256 : 0; a < b; a++) {
		if (best[a] >= best[b]) continue;
		double m = c0[b]-c0[a], d = c1[b]-c1[a], e = m > 0 ? c2[b]-c2[a] - d*d/m : 0, c; int len = b - a;
		c = best[a] + (pitch ? 2.6 : 2) + (len > 32) + worth * (e > 0 ? e : 0);
		if (c < best[b]) { best[b] = c; from[b] = a; how[b] = 0; }
		if (!a || len < 2) continue;
		double go = y[b-1] - y[a-1], fixed = best[a] + (pitch ? 4 : 3 + (len > 16)) + (len > 32);
		if (fixed >= best[b] || (pitch && (fabs(go) / len > 255 || fabs(go) < len))) continue;
		double sum = 0, room = (best[b] - fixed) / worth;
		for (int i = a; i < b && sum < room; i++) { double v = y[a-1] + go * (i - a + 1) / len; v = pitch ? 12 * log2(v < 1 ? 1 : v) : 20 * log10(v + base); sum += w[i] * (v - t[i]) * (v - t[i]); }
		c = fixed + worth * sum;
		if (c < best[b]) { best[b] = c; from[b] = a; how[b] = 1; }
	}
	int k = 0; for (int b = n; b; b = from[b]) { cut[k] = from[b]; kind[k++] = how[b]; }
	return k;
}

// ---- form_pieces.py: a pitch curve and a volume curve in rows of plain orders. One row: 1 head byte (1 to 16 ticks; volume set or slides, pitch set or slides),
// 1 byte volume (0 to 255), pbytes bytes pitch. A slide reaches its value at the row's last tick
typedef struct { double cost; int from, v, vk, pk; double p; } Row;		// kinds: 0 as before, 1 set, 2 slides
int rows(int n, const double *P, const double *ptol, const double *V, const double *vtol, double low, double cents, int pbytes, double fine, int *out, double *pout, double *vout) {
	Row *b = malloc((n + 1) * sizeof(Row)); int i, a, len;
	for (i = 0; i <= n; i++) b[i].cost = 1e18;
	b[0].cost = 0; b[0].from = -1; b[0].v = -1; b[0].p = -1;
	double k = cents / 1200;
	for (a = 0; a < n; a++) {
		if (b[a].cost > 1e17) continue;
		double sv = 0, sp = 0;
		for (len = 1; len <= 16 && a + len <= n; len++) {
			int e = a + len - 1; sv += V[e]; sp += log2(P[e]);
			// candidate goals
			int vg[3] = {b[a].v, (int)floor(sv / len + .5), (int)floor(V[e] + .5)}; double pg[3] = {b[a].p, 0, 0};
			for (i = 1; i < 3; i++) {
				double l = i == 1 ? sp / len : log2(P[e]);
				pg[i] = low > 0 ? low * exp2(fmin(255, fmax(0, floor((l - log2(low)) / k + .5))) * k) : floor(exp2(l) + .5);
				if (pg[i] > 16383) pg[i] = 16383;
				if (vg[i] > 255) vg[i] = 255;
			}
			double ve[3], pe[3];
			for (int j = 0; j < 3; j++) {
				ve[j] = pe[j] = 0;
				if (j != 1 && b[a].v < 0) { ve[j] = pe[j] = 1e18; continue; }
				for (i = 0; i < len; i++) {
					double v = j == 2 ? b[a].v + (double)(vg[2] - b[a].v) * (i + 1) / len : vg[j], p = j == 2 ? b[a].p + (pg[2] - b[a].p) * (i + 1) / len : pg[j];
					double dv = fabs(v - V[a + i]) / vtol[a + i], dp = P[a + i] > 0 ? fabs(1200 * log2(p / P[a + i])) / ptol[a + i] : 0;
					if (dv > 1) ve[j] = 1e18; else ve[j] += fine * dv * dv;
					if (dp > 1) pe[j] = 1e18; else pe[j] += fine * dp * dp;
				}
				if (j) ve[j] += 1, pe[j] += pbytes;
			}
			int bv = 0, bp = 0;
			for (i = 1; i < 3; i++) { if (ve[i] < ve[bv]) bv = i; if (pe[i] < pe[bp]) bp = i; }
			double c = b[a].cost + 1 + ve[bv] + pe[bp];
			if (c < b[a + len].cost) { Row s = {c, a, vg[bv], bv, bp, pg[bp]}; b[a + len] = s; }
		}
	}
	int count = 0, at = n;
	if (b[n].cost > 1e17) { free(b); return -1; }
	while (at > 0) { count++; at = b[at].from; }
	at = n; i = count;
	while (at > 0) {
		Row s = b[at], q = b[s.from]; int l = at - s.from; i--;
		out[i * 5] = l; out[i * 5 + 1] = s.vk; out[i * 5 + 2] = s.v; out[i * 5 + 3] = s.pk; out[i * 5 + 4] = (int)(s.p + .5);
		for (int t = 0; t < l; t++) { vout[s.from + t] = s.vk == 2 ? q.v + (double)(s.v - q.v) * (t + 1) / l : s.v; pout[s.from + t] = s.pk == 2 ? q.p + (s.p - q.p) * (t + 1) / l : s.p; }
		at = s.from;
	}
	free(b); return count;
}
