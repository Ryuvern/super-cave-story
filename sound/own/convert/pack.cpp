// Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
//
// The packer of strokes and voice tables; pack.py compiles and calls it, and says what the packed form is.
//
// In (stdin):  words of 32 bits: kind (0 strokes, 1 voice table), window, contexts, stretches; for each stretch its bytes' number; the bytes.
// Out:         words: tables; for each context the number of its table; each table: 256 entries of 16 bits; for each stretch the number of its packed bytes; the packed bytes.
//
// First everything is packed with guessed prices, then the codes are made from what was used, then packed again with their true prices, ROUNDS times. The last codes are the ones that are written, and the last
// packing uses only symbols that they have.
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <thread>
#include <atomic>
#include <vector>
using namespace std;
typedef vector<uint8_t> Bytes;

const int LONGEST = 8, ROUNDS = 7, WAYS = 6, TRIES = 4000;
const int LENGTHS = 21, BASE[LENGTHS] = {1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 12, 14, 18, 22, 30, 38, 54, 70, 102, 134, 198}, EXTRA[LENGTHS] = {0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6};
const int MOST = 255, SAME = 256, NEW = SAME + LENGTHS, SYMBOLS = NEW + LENGTHS;	// copies from as far back as the last one, and from a new distance
const double NEVER = 1e6;
int kind, window_, contexts, length_of[MOST + 1];

// ---- What may stand where: the context of each byte, and what is taken from it before it is written (pack.py has the same)
struct Marks { Bytes context, less; };
Marks marks(const Bytes &d) {
	Marks m{Bytes(d.size() + 1, 0), Bytes(d.size() + 1, 0)};
	if (kind) {
		for (size_t i = 0; i < d.size(); i++) m.context[i] = i && d[i - 1];
		return m;
	}
	uint8_t have[128] = {0};
	int before = 0;
	for (size_t i = 0; i < d.size();) {
		int x = d[i];
		m.context[i++] = before;
		if (i == d.size()) break;
		int order = d[i];
		m.context[i++] = 5 + (x & 15);
		if (order < 16) for (int k = 0; k <= order / 2 && i < d.size(); k++, i++) {
			int at = (x + k) & 127, r = at & 7;
			m.context[i] = 21 + r;
			if (r < 2) m.less[i] = have[at];
			have[at] = d[i];
		}
		else if (order == 20 && i < d.size()) m.context[i++] = 29;
		else if (order == 24 && i < d.size()) m.context[i++] = 30;
		before = order == 16 ? 0 : order < 16 ? 1 : order == 18 ? 2 : order == 20 ? 3 : 4;
	}
	return m;
}

// ---- Codes
struct Code {
	vector<double> count, price;
	vector<int> bits, code;
	int plain = 0, plain_code = 0;			// length of the mark "the next 8 bits are the byte itself", 0 = there is none
	int most_plain = 256;				// symbols below this may be written that way
	Code(int n) : count(n, 0), price(n, 9), bits(n, 0), code(n, 0) {}
};

// lengths of at most LONGEST bits for these counts (package-merge)
vector<int> lengths(const vector<double> &count) {
	int n = count.size();
	vector<int> out(n, 0);
	if (n == 1) { out[0] = 1; return out; }
	typedef pair<double, vector<int>> Pack;
	vector<Pack> one, line;
	for (int i = 0; i < n; i++) one.push_back({count[i], {i}});
	sort(one.begin(), one.end());
	for (int level = 0; level < LONGEST; level++) {
		vector<Pack> next;
		for (size_t i = 0; i + 1 < line.size(); i += 2) {
			next.push_back(line[i]);
			next.back().first += line[i + 1].first;
			next.back().second.insert(next.back().second.end(), line[i + 1].second.begin(), line[i + 1].second.end());
		}
		line.resize(one.size() + next.size());
		merge(one.begin(), one.end(), next.begin(), next.end(), line.begin());
	}
	for (int i = 0; i < 2 * n - 2; i++) for (int x : line[i].second) out[x]++;
	return out;
}

double total(const vector<double> &count, const vector<int> &bits) { double s = 0; for (size_t i = 0; i < count.size(); i++) s += count[i] * bits[i]; return s; }

void make(Code &c, bool last) {
	vector<int> there;
	for (size_t i = 0; i < c.count.size(); i++) if (c.count[i] > 0) there.push_back(i);
	sort(there.begin(), there.end(), [&](int a, int b) { return c.count[a] != c.count[b] ? c.count[a] > c.count[b] : a < b; });
	fill(c.bits.begin(), c.bits.end(), 0);
	c.plain = 0;
	if (there.empty()) { fill(c.price.begin(), c.price.end(), last ? NEVER : 12); return; }
	// The rarest plain bytes have no code of their own: how many, is tried out
	double best = 1e18;
	vector<int> kept, best_bits;
	for (int some = min<int>(there.size(), 255);; some = some * 9 / 10) {
		vector<int> mine;
		double rare = 0;
		for (size_t i = 0; i < there.size(); i++) if ((int)mine.size() < some || there[i] >= c.most_plain) mine.push_back(there[i]); else rare += c.count[there[i]];
		if (mine.size() <= 255) {
			vector<double> n;
			for (int s : mine) n.push_back(c.count[s]);
			n.push_back(rare + .3);
			vector<int> b = lengths(n);
			double all = total(n, b) + 8 * rare;
			if (all < best) best = all, kept = mine, best_bits = b;
		}
		if (some < 2) break;
	}
	for (size_t i = 0; i < kept.size(); i++) c.bits[kept[i]] = best_bits[i];
	c.plain = best_bits.back();
	for (size_t i = 0; i < c.price.size(); i++) c.price[i] = c.bits[i] ? c.bits[i] : (int)i < c.most_plain ? c.plain + 8 : last ? NEVER : 11;
	int code = 0;
	for (int l = 1; l <= LONGEST; l++, code <<= 1) {
		for (size_t i = 0; i < c.bits.size(); i++) if (c.bits[i] == l) c.code[i] = code++;
		if (c.plain == l) c.plain_code = code++;
	}
}

// ---- One stretch
struct Way { int back; double bits; int from, was, length, far; };		// (length 0 = the byte itself)
struct Step { int length, far; };
vector<Code> code;
vector<int> table_of;
Code far_code(256), near_code(256);

double parse(const Bytes &d, vector<Step> &out) {
	int n = d.size();
	Marks m = marks(d);
	vector<vector<Way>> ways(n + 1);
	ways[0].push_back({0, 0, -1, 0, 0, 0});
	vector<int> head(65536, -1), before(n, -1), fars, longs;
	auto put = [&](int at, Way w) {
		for (Way &x : ways[at]) if (x.back == w.back) { if (w.bits < x.bits) x = w; return; }
		ways[at].push_back(w);
	};
	for (int i = 0; i < n; i++) {
		vector<Way> now = ways[i];
		stable_sort(now.begin(), now.end(), [](const Way &a, const Way &b) { return a.bits < b.bits; });
		if (now.size() > WAYS) now.resize(WAYS);
		ways[i] = now;
		fars.clear(); longs.clear();
		if (i + 1 < n) {
			int key = d[i] | d[i + 1] << 8, most = 1, room = min(MOST, n - i);
			int j = head[key];
			for (int k = 0; j >= 0 && i - j <= window_ && k < TRIES && most < room; k++, j = before[j]) {
				if (d[j + most] != d[i + most]) continue;
				int l = 2;
				while (l < room && d[j + l] == d[i + l]) l++;
				if (l > most) { fars.push_back(i - j); longs.push_back(most = l); }
			}
			before[i] = head[key];
			head[key] = i;
		}
		const Code &c = code[table_of[m.context[i]]];
		for (size_t w = 0; w < now.size(); w++) {
			const Way &x = now[w];
			if (x.bits > now[0].bits + 20) break;
			put(i + 1, {x.back, x.bits + c.price[(d[i] - m.less[i]) & 255], i, x.back, 0, 0});
			if (x.back) for (int k = 0; k < MOST && i + k < n && d[i + k] == d[i + k - x.back]; k++) {
				int s = length_of[k + 1];
				put(i + k + 1, {x.back, x.bits + c.price[SAME + s] + EXTRA[s], i, x.back, k + 1, x.back});
			}
			if (w) continue;
			for (size_t f = 0, l = 2; f < fars.size(); f++) {
				int far = fars[f] - 1;
				double price = x.bits + far_code.price[far >> 8] + (far >> 8 ? 8 : near_code.price[far]);
				for (; (int)l <= longs[f]; l++) { int s = length_of[l]; put(i + l, {far + 1, price + c.price[NEW + s] + EXTRA[s], i, x.back, (int)l, far + 1}); }
			}
		}
	}
	int at = n, back = 0;
	double least = 1e18;
	for (Way &x : ways[n]) if (x.bits < least) least = x.bits, back = x.back;
	out.clear();
	while (at) {
		const Way *x = 0;
		for (Way &y : ways[at]) if (y.back == back) x = &y;
		out.push_back({x->length, x->far});
		at = x->from, back = x->was;
	}
	reverse(out.begin(), out.end());
	return least;
}

struct Writer {
	Bytes out;
	int bit = 0;
	void put(int value, int bits) {
		while (bits--) { if (!bit) out.push_back(0); out.back() |= (value >> bits & 1) << (7 - bit); bit = (bit + 1) & 7; }
	}
	void put(const Code &c, int symbol) {
		if (c.bits[symbol]) put(c.code[symbol], c.bits[symbol]);
		else { if (symbol >= c.most_plain || !c.plain) { fprintf(stderr, "pack.cpp: a symbol without a code\n"); exit(1); } put(c.plain_code, c.plain); put(symbol, 8); }
	}
};

Bytes write(const Bytes &d, const vector<Step> &steps) {
	Marks m = marks(d);
	Writer w;
	int i = 0, back = 0;
	for (const Step &s : steps) {
		const Code &c = code[table_of[m.context[i]]];
		if (!s.length) { w.put(c, (d[i] - m.less[i]) & 255); i++; continue; }
		int l = length_of[s.length];
		w.put(c, (s.far == back ? SAME : NEW) + l);
		w.put(s.length - BASE[l], EXTRA[l]);
		if (s.far != back) {
			w.put(far_code, (s.far - 1) >> 8);
			if ((s.far - 1) >> 8) w.put((s.far - 1) & 255, 8); else w.put(near_code, s.far - 1);
			back = s.far;
		}
		i += s.length;
	}
	return w.out;
}

template <class F> void each(int n, F f) {
	atomic<int> next(0);
	vector<thread> all;
	const char *jobs = getenv("PACK_JOBS");
	for (int k = 0; k < min(n, jobs ? atoi(jobs) : 4); k++) all.emplace_back([&] { for (int i; (i = next++) < n;) f(i); });
	for (auto &t : all) t.join();
}

double entropy(const vector<double> &count) { double n = 0, s = 0; for (double x : count) n += x; for (double x : count) if (x > 0) s += x * log2(n / x); return s; }

int main() {
	auto word = [] { uint32_t x; if (fread(&x, 4, 1, stdin) != 1) exit(2); return (int)x; };
	auto say = [](uint32_t x) { fwrite(&x, 4, 1, stdout); };
	kind = word(); window_ = word(); contexts = word();
	int n = word();
	vector<int> sizes(n);
	for (int &x : sizes) x = word();
	vector<Bytes> data;
	for (int x : sizes) { data.push_back(Bytes(x)); if (x && fread(data.back().data(), 1, x, stdin) != (size_t)x) return 2; }
	for (int l = 1, s = 0; l <= MOST; l++) { while (s + 1 < LENGTHS && BASE[s + 1] <= l) s++; length_of[l] = s; }
	vector<int> order(n);
	for (int i = 0; i < n; i++) order[i] = i;
	stable_sort(order.begin(), order.end(), [&](int a, int b) { return sizes[a] > sizes[b]; });
	vector<vector<Step>> steps(n);
	code.assign(contexts, Code(SYMBOLS));
	for (int i = 0; i < contexts; i++) table_of.push_back(i);
	for (Code &c : code) for (int s = SAME; s < SYMBOLS; s++) c.price[s] = 6;
	fill(far_code.price.begin(), far_code.price.end(), 6);
	for (int round = 0; round <= ROUNDS; round++) {
		each(n, [&](int i) { parse(data[order[i]], steps[order[i]]); });
		if (round == ROUNDS) break;
		vector<Code> all(contexts, Code(SYMBOLS));
		fill(far_code.count.begin(), far_code.count.end(), 0); fill(near_code.count.begin(), near_code.count.end(), 0);
		for (int i = 0; i < n; i++) {
			Marks m = marks(data[i]);
			int at = 0, back = 0;
			for (const Step &s : steps[i]) {
				vector<double> &c = all[m.context[at]].count;
				if (!s.length) { c[(data[i][at] - m.less[at]) & 255]++; at++; continue; }
				c[(s.far == back ? SAME : NEW) + length_of[s.length]]++;
				if (s.far != back) { far_code.count[(s.far - 1) >> 8]++; if (!((s.far - 1) >> 8)) near_code.count[s.far - 1]++; back = s.far; }
				at += s.length;
			}
		}
		// Contexts that are much alike share a table: each costs 512 bytes
		vector<vector<int>> mine;
		vector<vector<double>> counts;
		for (int i = 0; i < contexts; i++) { mine.push_back({i}); counts.push_back(all[i].count); }
		while (mine.size() > 1) {
			double least = 512 * 8;
			int a = -1, b = -1;
			for (size_t i = 0; i < mine.size(); i++) for (size_t j = i + 1; j < mine.size(); j++) {
				vector<double> both = counts[i];
				for (int s = 0; s < SYMBOLS; s++) both[s] += counts[j][s];
				double more = entropy(both) - entropy(counts[i]) - entropy(counts[j]);
				if (more < least) least = more, a = i, b = j;
			}
			if (a < 0) break;
			for (int s = 0; s < SYMBOLS; s++) counts[a][s] += counts[b][s];
			mine[a].insert(mine[a].end(), mine[b].begin(), mine[b].end());
			mine.erase(mine.begin() + b); counts.erase(counts.begin() + b);
		}
		bool last = round == ROUNDS - 1;
		code.assign(mine.size(), Code(SYMBOLS));
		for (size_t i = 0; i < mine.size(); i++) { code[i].count = counts[i]; make(code[i], last); for (int c : mine[i]) table_of[c] = i; }
		make(far_code, last); make(near_code, last);
	}
	vector<Bytes> packed(n);
	each(n, [&](int i) { packed[i] = write(data[i], steps[i]); });
	code.push_back(far_code); code.push_back(near_code);
	say(code.size());
	for (int i : table_of) say(i);
	for (const Code &c : code) {
		uint16_t entry[256] = {0};
		auto fill_ = [&](int bits, int value, int what) { for (int k = 0; k < 1 << (8 - bits); k++) entry[value << (8 - bits) | k] = what | bits << 9; };
		for (size_t s = 0; s < c.bits.size(); s++) if (c.bits[s]) fill_(c.bits[s], c.code[s], s < 256 ? s : (s - 256) | 0x4000);
		if (c.plain) fill_(c.plain, c.plain_code, 0x8000);
		fwrite(entry, 2, 256, stdout);
	}
	for (Bytes &p : packed) say(p.size());
	for (Bytes &p : packed) fwrite(p.data(), 1, p.size(), stdout);
	return 0;
}
