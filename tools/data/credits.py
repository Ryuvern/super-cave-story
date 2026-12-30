# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""Credit.tsc, the list of names at the end of the game. Its commands are single characters (NXEngine, CredReader.cpp)."""

import re

from formats import CREDITS

TOKEN = re.compile(rb"\[([^\]]*)\](\d+)|([-+!jl])(\d+)|f(\d+):(\d+)|(~)|(/)|[\r\n]+")
NAMES = {b"-": "SPACE", b"+": "XOFF", b"!": "MUSIC", b"j": "JUMP", b"l": "LABEL"}


def parse(text):
	"""Decoded file -> list of (command, parameters). Returns (commands, what follows the end)."""
	out, at = [], 0
	while True:
		m = TOKEN.match(text, at)
		assert m, text[at:at + 20]
		at = m.end()
		if m[2]:
			out.append(("TEXT", (int(m[2]), m[1])))
		elif m[3]:
			out.append((NAMES[m[3]], (int(m[4]),)))
		elif m[5]:
			out.append(("FLAGJUMP", (int(m[5]), int(m[6]))))
		elif m[7]:
			out.append(("FADE", ()))
		elif m[8]:
			return out + [("END", ())], text[at:]


def encode(commands, base):
	"""Byte code that starts at the 16-bit address `base`. Labels become addresses."""
	def build(labels):
		out, found = bytearray(), {}
		for name, value in commands:
			if name == "LABEL":
				found[value[0]] = base + len(out)
				continue
			code, kinds = CREDITS[name]
			out.append(code)
			for kind, v in zip(kinds, value, strict=True):
				if kind == "t":
					out += v + b"\0"
				elif kind == "e":
					out += labels.get(v, 0).to_bytes(2, "little")
				else:
					out += v.to_bytes(1 if kind == "b" else 2, "little")
		return bytes(out), found
	return build(build({})[1])[0]


def decode(bank, address):
	"""[(address, command, parameters)] up to the end."""
	names = {code: (name, kinds) for name, (code, kinds) in CREDITS.items()}
	out = []
	while True:
		start = address
		name, kinds = names[bank[address]]
		address += 1
		value = []
		for kind in kinds:
			if kind == "t":
				end = bank.index(0, address)
				value.append(bytes(bank[address:end]))
				address = end + 1
			else:
				n = 1 if kind == "b" else 2
				value.append(int.from_bytes(bank[address:address + n], "little"))
				address += n
		out.append((start, name, tuple(value)))
		if name == "END":
			return out
