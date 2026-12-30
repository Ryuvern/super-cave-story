# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Every run of blocks of the songs' recordings stands in the cartridge only once.

A song's own version of a sound often differs from another song's only in its last blocks, or it is a sound that others have too, behind a beginning of its own. A load of such a sound becomes two or three loads, one
behind the other, each from where its bytes stand already: the sound memory gets the same bytes in the same order. A load is only cut where a message would end anyway (MESSAGE), so as many messages are sent as before;
all that a cut costs is the 13 bytes of one more load in the song's record.

	entries = shared(entries, ...)		(rom.py calls it, behind `packed`: only there all songs are together)"""
import bisect, collections, struct

BLOCK, MESSAGE = 9, 189							# bytes of a block of a recording, of a message for the sound memory (src/sound/own/feed.s, MOST)
RUN, WORTH, LOADS = 4, 40, 250						# recordings share a run of at least so many blocks if it saves so many bytes, as long as a song has no more loads than that


def shared(entries, Entry, HEAD, LOAD):
	"""entries: {key: (name, Entry)}; Entry, HEAD, LOAD: see rom.py. Returns the same entries, their recordings cut where that saves something."""
	uses, count = collections.defaultdict(list), {k: e.head[34] for k, (_, e) in entries.items()}
	def loads(e): return {(place - HEAD - 6) // LOAD: (i, skip) for place, i, skip in e.wants if place >= HEAD and (place - HEAD) // LOAD < e.head[34]}
	for key, (_, e) in entries.items():
		for k, (i, skip) in loads(e).items():
			if e.pieces[i][0] == 'sample': uses[e.pieces[i][2]].append((key, skip, struct.unpack_from('<H', e.head, HEAD + LOAD * k + 11)[0]))
	# Every recording as its parts: [(first byte, bytes, where they stand, first byte there)]
	known, parts, width = {}, {}, RUN * BLOCK
	for data in sorted(uses, key=lambda d: (-len(d), d)):
		borders = [b for b in range(0, len(data), BLOCK) if all(not s < b < s + n or (b - s) % MESSAGE == 0 for _, s, n in uses[data])] + [len(data)]
		found, at = [], 0
		while at < len(borders) - 1:
			a, best = borders[at], None
			for whole, there in known.get(data[a:a + width], ()):
				n = BLOCK * next((i for i in range((len(data) - a) // BLOCK) if data[a + BLOCK * i:a + BLOCK * (i + 1)] != whole[there + BLOCK * i:there + BLOCK * (i + 1)]), (len(data) - a) // BLOCK)
				b = borders[bisect.bisect_right(borders, a + n) - 1]
				if b > a and (not best or b > best[0]): best = b, whole, there
			if best:
				b, whole, there = best
				more = collections.Counter(key for key, s, n in uses[data] for c in {a, b} if s < c < s + n)
				if b - a - LOAD * sum(more.values()) >= WORTH and all(count[key] + n <= LOADS for key, n in more.items()):
					for key, n in more.items(): count[key] += n
					found.append((a, b - a, whole, there))
					at = borders.index(b)
					continue
			at += 1
		at, own = 0, []
		for a, n, whole, there in [*found, (len(data), 0, None, 0)]:
			if a > at: own.append((at, a - at, data[at:a], 0))
			at = a + n
		for _, n, new, _ in own:
			for o in range(0, n - width + 1, BLOCK): known.setdefault(new[o:o + width], []).append((new, o))
		parts[data] = sorted([*own, *found])
	out = {}
	for key, (name, e) in entries.items():
		new = Entry()
		new.name, new.wants, new.pieces = e.name, [], []
		def piece(kind, what, data):
			for i, p in enumerate(new.pieces):
				if p[2] == data: return i
			new.pieces.append((kind, what, data))
			return len(new.pieces) - 1
		asked, records, firsts = loads(e), bytearray(), {}
		for k in range(e.head[34]):
			firsts[k] = len(records) // LOAD
			record = e.head[HEAD + LOAD * k:HEAD + LOAD * (k + 1)]
			if k not in asked: records += record; continue
			i, skip = asked[k]
			kind, what, data = e.pieces[i]
			to, size = struct.unpack_from('<2H', record, 9)
			for a, n, whole, there in parts[data] if kind == 'sample' else [(0, len(data), data, 0)]:
				low, high = max(a, skip), min(a + n, skip + size)
				if low >= high: continue
				new.wants.append((HEAD + len(records) + 6, piece(kind, what, whole), there + low - a))
				records += record[:9] + struct.pack('<2H', to + low - skip, high - low)
		firsts[e.head[34]] = len(records) // LOAD
		moved = len(records) - LOAD * e.head[34]
		new.head = bytearray(e.head[:HEAD]) + records + e.head[HEAD + LOAD * e.head[34]:]
		new.head[34:37] = bytes([firsts[e.head[34]], firsts[e.head[35]], firsts[e.head[36]]])
		new.head = bytes(new.head)
		for place, i, skip in e.wants:
			if place < HEAD: new.wants.append((place, piece(*e.pieces[i]), skip))
			elif (place - HEAD) // LOAD >= e.head[34]: new.wants.append((place + moved, piece(*e.pieces[i]), skip))
		new.wants.sort()
		out[key] = name, new
	return out
