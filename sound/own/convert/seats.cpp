// Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
//
// Looks for places in the sound memory for the sounds of a song that is too big otherwise. seats.py asks and says what it means.
//
//	seats FILE TRIES GOAL DICE WEIGHT SPARE HEAT	FILE: units pieces first wide SENT EARLY LEFT PASSES, then for each unit: its piece, bytes, spans, wanted spans (a count, then from and to); then how many sounds the song has, how many bytes one costs in the list, and for each sound how its notes find it (a count, then a unit and the one it goes on in, or -1)
//					prints how many bytes the places take with the list's new entries, how many loads there are, the bytes that come again in every round, then one place for each unit; nothing if there is none. WEIGHT: how many bytes of the memory a byte is worth
//					that comes again in every round. SPARE: how many bytes of new entries the list can have (a sound has a number of one byte, so there is an end to them). HEAT: a change that is so much worse is kept now and then at the beginning
//
// A unit is a sound in one part of the song. Units are laid down one after the other, each where a unit of the same sound lies already, or at the lowest free place. The order is what is searched: a small change is kept
// if it is better, and at the beginning also if it is somewhat worse. The same DICE (a number) always fall the same way. Every order is played through on paper as turns.py does it (loads, proof): what comes too late or lies under something
// else costs so much that it does not stay.
#include <algorithm>
#include <array>
#include <climits>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <numeric>
#include <random>
#include <set>
#include <vector>
using namespace std;
typedef pair<int, int> Span;

struct Unit { int piece, size; vector<Span> spans, wanted; };
struct Piece { int size, at; vector<Span> spans; };			// a sound at one place, with everything that is read there
struct Load { int must, after, piece; };
struct Worth { int late = 0, clash = 0, loads = 0, extra = 0; long long again = 0; };

const int MOST = 250;							// loads of a song (turns.py)
int units, sounds, first_, wide, EARLY, LEFT, PASSES, entry;
double SENT;
vector<Unit> unit;
vector<vector<int>> foes, same;
vector<vector<Span>> uses;						// for each sound of the song
vector<char> alone;							// this unit takes the lowest place even if its sound lies somewhere already

static bool meet(const vector<Span> &a, const vector<Span> &b) {
	for (size_t i = 0, j = 0; i < a.size() && j < b.size();) {
		if (a[i].first < b[j].second && b[j].first < a[i].second) return true;
		if (a[i].second < b[j].second) i++; else j++;
	}
	return false;
}

// Units order[0 .. from - 1] keep their places
static int lay(const vector<int> &order, vector<int> &at, int from = 0) {
	static vector<Span> taken;
	int end = 0;
	for (int k = 0; k < from; k++) end = max(end, at[order[k]] + unit[order[k]].size);
	for (int k = from; k < units; k++) at[order[k]] = -1;
	for (int k = from; k < units; k++) {
		int i = order[k];
		int size = unit[i].size, place = -1;
		taken.clear();
		for (int j : foes[i]) if (at[j] >= 0) taken.push_back({at[j], at[j] + unit[j].size});
		sort(taken.begin(), taken.end());
		if (!alone[i]) for (int j : same[i]) {
			if (at[j] < 0 || (place >= 0 && at[j] >= place)) continue;
			if (none_of(taken.begin(), taken.end(), [&](const Span &x) { return x.first < at[j] + size && at[j] < x.second; })) place = at[j];
		}
		if (place < 0) {
			place = 0;
			for (auto &x : taken) { if (x.first - place >= size) break; place = max(place, x.second); }
		}
		at[i] = place;
		end = max(end, place + size);
	}
	return end;
}

static Worth worth(const vector<int> &at) {
	static vector<vector<Span>> places;				// {sound: (address, its piece)}
	static vector<Piece> piece;
	static vector<vector<int>> over;
	static vector<Load> all, once, again;
	static vector<vector<pair<double, double>>> writes;
	static vector<array<int, 3>> line;
	static vector<pair<double, double>> others;
	static vector<Span> pairs;
	Worth r;
	places.assign(sounds, {}); piece.clear();
	for (int i = 0; i < units; i++) {
		auto &mine = places[unit[i].piece];
		int k = -1;
		for (auto &x : mine) if (x.first == at[i]) k = x.second;
		if (k < 0) {
			k = piece.size(); mine.push_back({at[i], k}); piece.push_back({unit[i].size, at[i], {}});
		}
		piece[k].spans.insert(piece[k].spans.end(), unit[i].spans.begin(), unit[i].spans.end());
	}
	for (auto &sound : uses) {					// (a sound of the song has a number for each pair of places)
		pairs.clear();
		for (auto &x : sound) pairs.push_back({at[x.first], x.second < 0 ? -1 : at[x.second]});
		sort(pairs.begin(), pairs.end());
		r.extra += entry * max(int(unique(pairs.begin(), pairs.end()) - pairs.begin()) - 1, 0);
	}
	int n = piece.size();
	over.assign(n, {}); line.clear();
	for (int i = 0; i < n; i++) {
		sort(piece[i].spans.begin(), piece[i].spans.end());
		for (int j = 0; j < n; j++) if (i != j && piece[j].at < piece[i].at + piece[i].size && piece[i].at < piece[j].at + piece[j].size) over[i].push_back(j);
		for (auto &s : piece[i].spans) line.push_back({s.first, s.second, i});
	}
	// The loads (turns.py, loads)
	sort(line.begin(), line.end());
	vector<char> whole(n, 0);
	vector<int> busy(n, INT_MIN);
	all.clear(); once.clear(); again.clear();
	for (auto &l : line) {
		int k = l[2];
		if (!whole[k]) {
			int after = INT_MIN;
			for (int q : over[k]) if (busy[q] != INT_MIN) after = max(after, busy[q] + LEFT);
			all.push_back({l[0] - EARLY, after == INT_MIN ? 0 : after, k});
			for (int q : over[k]) whole[q] = 0;
			whole[k] = 1;
		}
		busy[k] = max(busy[k], l[1]);
	}
	set<Span> names;
	for (auto &e : all) if (first_ + wide <= e.must && e.must < first_ + 2 * wide) { again.push_back({e.must - wide, max(e.after - wide, 0), e.piece}); names.insert({e.must - wide, e.piece}); r.again += piece[e.piece].size; }
	for (auto &e : all) if (e.must < first_ || (e.must < first_ + wide && !names.count({e.must, e.piece}))) once.push_back(e);
	r.loads = once.size() + again.size();
	// ... and the proof (turns.py, proof), with as many of them before the first note as there can be
	size_t before = 0;
	while (before < once.size() && !once[before].after) before++;
	writes.assign(n, {});
	double now = 0;
	size_t k = 0;
	auto send = [&](const Load &e, int later) {
		if (k++ < before) { writes[e.piece].push_back({-1 << 20, -1 << 20}); return; }
		double begin = max(now, double(e.after + later));
		now = begin + piece[e.piece].size / SENT;
		if (now > e.must + later) r.late += int(ceil(now - e.must - later));
		writes[e.piece].push_back({begin, now});
	};
	for (auto &e : once) send(e, 0);
	for (int q = 0; q < PASSES - 1; q++) for (auto &e : again) send(e, q * wide);
	int end = first_ + (PASSES - 1) * wide;
	for (int i = 0; i < n; i++) {
		others.clear();
		for (int q : over[i]) others.insert(others.end(), writes[q].begin(), writes[q].end());
		sort(others.begin(), others.end());
		for (auto &s : piece[i].spans) {
			if (s.first >= end - EARLY) break;
			int mine = -1;
			for (size_t q = 0; q < writes[i].size(); q++) if (writes[i][q].second <= s.first) mine = q;
			if (mine < 0) { r.clash++; continue; }
			double from = writes[i][mine].first;
			for (auto &x : others) {
				if (x.first >= s.second + LEFT) break;
				if ((x.second > from && x.second > -(1 << 20)) || (x.first == x.second && x.second == from)) { r.clash++; break; }
			}
		}
	}
	return r;
}

int main(int count, char **said) {
	if (count < 8) return 2;
	ifstream in(said[1]);
	long long tries = atoll(said[2]);
	double goal = atof(said[3]), weight = atof(said[5]);
	int spare = atoi(said[6]);
	double heat = atof(said[7]);
	in >> units >> sounds >> first_ >> wide >> SENT >> EARLY >> LEFT >> PASSES;
	unit.resize(units);
	auto spans = [&](vector<Span> &x) { int n; in >> n; x.resize(n); for (auto &s : x) in >> s.first >> s.second; };
	for (auto &x : unit) { in >> x.piece >> x.size; spans(x.spans); spans(x.wanted); }
	int songs;
	in >> songs >> entry;
	uses.resize(songs);
	for (auto &x : uses) spans(x);
	if (!in) return 2;
	foes.resize(units); same.resize(units); alone.assign(units, 0);
	for (int i = 0; i < units; i++) for (int j = 0; j < units; j++) if (i != j) {
		if (unit[i].piece == unit[j].piece) same[i].push_back(j);
		else if (meet(unit[i].wanted, unit[j].wanted)) foes[i].push_back(j);
	}
	mt19937_64 dice(atoi(said[4]));
	auto part = [&] { return (dice() >> 11) * 0x1p-53; };
	auto high = [&](const vector<int> &at) {			// (a low pile is better than a high one with the same top)
		double sum = 0;
		for (int i = 0; i < units; i++) { double z = at[i] + unit[i].size; sum += z * z * z * z; }
		return sqrt(sqrt(sum)) * .02;
	};
	auto cost = [&](const vector<int> &at, int end, const Worth &w) {
		return max(double(end + w.extra), goal) + high(at) + w.extra * .5 + max(0, w.extra - spare) * 20. + w.late * 3. + w.clash * 150. + max(0, w.loads - MOST) * 50. + w.again * weight;
	};
	vector<int> order(units), at(units), new_(units), best;
	iota(order.begin(), order.end(), 0);
	stable_sort(order.begin(), order.end(), [&](int a, int b) { return unit[a].size > unit[b].size; });
	int end = lay(order, at);
	double now = cost(at, end, worth(at)), least = 1e18;
	Worth of;
	int top = 0;
	for (long long k = 0; k < tries; k++) {
		auto was = order;
		auto apart = alone;
		int i = dice() % units, from = i;
		if (part() < .2) alone[order[i]] ^= 1;
		else {
			int j = dice() % units;
			from = min(i, j);
			if (part() < .5) swap(order[i], order[j]);
			else { int x = order[i]; order.erase(order.begin() + i); order.insert(order.begin() + j, x); }
		}
		new_ = at;
		end = lay(order, new_, from);
		if (new_ == at) continue;
		double most = now - heat * pow(.002, double(k) / tries) * log(part() + 1e-300);
		if (max(double(end), goal) + high(new_) > most) { order = was; alone = apart; continue; }
		Worth w = worth(new_);
		double c = cost(new_, end, w);
		if (c <= most) { now = c; at = new_; } else { order = was; alone = apart; }
		if (!w.late && !w.clash && w.loads <= MOST && w.extra <= spare && c < least) { least = c; best = new_; of = w; top = end; }
	}
	if (best.empty()) return 0;
	printf("%d %d %lld", top + of.extra, of.loads, of.again);
	for (int a : best) printf(" %d", a);
	puts("");
}
