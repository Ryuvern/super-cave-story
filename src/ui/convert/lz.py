# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""Packs pictures that a screen needs at once: src/ui/unpack.s copies them back.

The packed bytes are a row of commands. n = 1 to 127: n bytes follow as they are. $80 to $BF: n - $80 + 3 bytes that have been made already are copied, from 1 to 256 bytes back (one byte
follows: the way less 1). $C0 to $FF: n - $C0 + 4 bytes, from up to 65,536 bytes back (two bytes: the way less 1). 0 = the end. A copy may reach into what it makes itself."""

NEAR, FAR = (3, 66), (4, 67)


def pack(data):
	data = bytes(data)
	size = len(data)
	found = [[] for _ in data]			# (length, way) of the longest copy near and of the longest one far away
	places = {}
	for i in range(size):
		best = {False: (0, 0), True: (0, 0)}
		for at in reversed(places.get(data[i:i + 3], [])):
			far = i - at > 256
			most = (FAR if far else NEAR)[1]
			n = 3
			while n < most and i + n < size and data[at + n] == data[i + n]:
				n += 1
			if n > best[far][0]:
				best[far] = n, i - at
			if best[False][0] == NEAR[1]:
				break
		found[i] = [(n, way, far) for far, (n, way) in best.items() if n]
		places.setdefault(data[i:i + 3], []).append(i)
	# From the end: the fewest bytes for the rest, when a command begins here
	cost, how = [0] * (size + 1), [None] * size
	for i in range(size - 1, -1, -1):
		cost[i], how[i] = min((1 + n + cost[i + n], ('', n, 0)) for n in range(1, min(127, size - i) + 1))
		for most, way, far in found[i]:
			for n in range((FAR if far else NEAR)[0], most + 1):
				if 2 + far + cost[i + n] <= cost[i]:
					cost[i], how[i] = 2 + far + cost[i + n], ('far' if far else 'near', n, way - 1)
	out, i = bytearray(), 0
	while i < size:
		kind, n, way = how[i]
		out += {'': bytes([n]) + data[i:i + n], 'near': bytes([0x80 + n - 3, way & 255]), 'far': bytes([(0xC0 + n - 4) & 255, way & 255, way >> 8])}[kind]
		i += n
	out.append(0)
	assert unpack(out) == data, 'a packed picture is another one'
	return bytes(out)


def unpack(data):
	out, i, commands = bytearray(), 0, 0
	while data[i]:
		n = data[i]
		if n < 0x80:
			out += data[i + 1:i + 1 + n]
			i += 1 + n
			continue
		far = n >= 0xC0
		way = data[i + 1] + 1 + (data[i + 2] << 8 if far else 0)
		for _ in range(n - 0xC0 + 4 if far else n - 0x80 + 3):
			out.append(out[-way])
		i += 3 if far else 2
	return bytes(out)
