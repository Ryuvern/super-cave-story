# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""Cave Story's script files (.tsc): decoding, and parsing the way NXEngine's compiler does it.

The parser is a port of TSC::Decrypt, ReadNumber, ReadText and TSC::Compile (nxengine-evo, src/tsc.cpp, GPLv3),
including their behaviour on the two damaged commands in the game (see `DAMAGED`). as_original then puts right where the
original program reads something else.
"""

import re

# Command name -> kinds of its parameters. The order is NXEngine's order of opcodes.
#	e = event number to jump to		f = story flag		b = fits a byte		w = needs a word
COMMANDS = {
	"AE+": "", "AM+": "bb", "AM-": "b", "AMJ": "be", "ANP": "www", "BOA": "w", "BSL": "w", "CAT": "", "CIL": "",
	"CLO": "", "CLR": "", "CMP": "wbb", "CMU": "b", "CNP": "www", "CPS": "", "CRE": "", "CSS": "", "DNA": "w",
	"DNP": "w", "ECJ": "we", "END": "", "EQ+": "w", "EQ-": "w", "ESC": "", "EVE": "e", "FAC": "b", "FAI": "b",
	"FAO": "b", "FL+": "f", "FL-": "f", "FLA": "", "FLJ": "fe", "FMU": "", "FOB": "bw", "FOM": "w", "FON": "ww",
	"FRE": "", "GIT": "w", "HMC": "", "INI": "", "INP": "www", "IT+": "b", "IT-": "b", "ITJ": "be", "KEY": "",
	"LDP": "", "LI+": "w", "ML+": "b", "MLP": "", "MM0": "", "MNA": "", "MNP": "wwbb", "MOV": "wb", "MP+": "b",
	"MPJ": "e", "MS2": "", "MS3": "", "MSG": "", "MYB": "w", "MYD": "w", "NCJ": "we", "NOD": "", "NUM": "b",
	"PRI": "", "PS+": "bw", "QUA": "w", "RMU": "", "SAT": "", "SIL": "b", "SK+": "f", "SK-": "f", "SKJ": "fe",
	"SLP": "", "SMC": "", "SMP": "wb", "SNP": "wwbb", "SOU": "b", "SPS": "", "SSS": "w", "STC": "", "SVP": "",
	"TAM": "bbb", "TRA": "bwwb", "TUR": "", "UNI": "b", "UNJ": "b", "WAI": "w", "WAS": "", "XX1": "b", "YNJ": "e",
	"ZAM": "", "ACH": "b",
}
NAMES = list(COMMANDS)
TEXT = "text"

# After these commands NXEngine never goes on to the next command of the same event.
TERMINATORS = {"END", "EVE", "TRA", "ESC"}


def decrypt(data):
	"""Decode a .tsc file. The key is the byte in the middle, which itself is not encoded."""
	middle = len(data) // 2
	key = data[middle]
	return bytes(b if i == middle else (b - key) & 0xFF for i, b in enumerate(data))


class _Reader:
	"""Text pointer with NXEngine's ReadNumber, whose digit buffer keeps old contents between calls."""

	def __init__(self, text):
		self.text = text
		self.pos = 0
		self.digits = bytearray(4)

	def next(self):
		if self.pos < len(self.text):
			self.pos += 1
			return self.text[self.pos - 1]
		return 0

	def number(self):
		for i in range(4):
			self.digits[i] = self.next()
			if not 48 <= self.digits[i] <= 57:
				self.pos -= 1
				break
		value = 0
		for d in self.digits:
			if not 48 <= d <= 57:
				break
			value = value * 10 + d - 48
		return value


def compile_nx(text):
	"""Parse a decoded script file into {event number: [(name, params) or (TEXT, bytes)]}, in file order.

	Returns (events, notes). A second event with the same number is ignored, as in NXEngine and the original.
	Text before the first event is ignored. Notes list both, and every command whose parameters are not
	four digits separated by colons.
	"""
	r = _Reader(text)
	events, notes, script = {}, [], None
	while r.pos < len(text):
		start = r.pos
		c = r.next()
		if c == 0x23:						# '#': a new event
			if script is not None:
				script.append(("END", ()))
			script = None
			number = r.number()
			while r.pos < len(text) - 1 and text[r.pos] in (13, 10):
				r.pos += 1
			if number in events:
				notes.append(("duplicate event", number))
			else:
				script = events[number] = []
		elif script is None:
			end = text.find(b"#", start)		# comments, or the rest of a second event with a number that is taken
			r.pos = len(text) if end < 0 else end
			notes.append(("ignored", text[start:r.pos]))
		elif c == 0x3C:						# '<': a command
			name = bytes([r.next(), r.next(), r.next()]).decode("latin1")
			kinds = COMMANDS[name]
			first = r.pos
			params = []
			for i in range(len(kinds)):
				params.append(r.number())
				if i < len(kinds) - 1:
					r.pos += 1
			script.append((name, tuple(params)))
			if text[first:r.pos] != b":".join(b"%04d" % p for p in params):
				notes.append(("damaged command", text[start:start + 24].decode("latin1"), name, tuple(params)))
		else:							# text up to the next '<' or '#'; line feeds are dropped
			end = r.pos - 1
			while end < len(text) and text[end] not in (0x3C, 0x23):
				end += 1
			script.append((TEXT, text[r.pos - 1:end].replace(b"\n", b"")))
			r.pos = end
	if script is not None:
		script.append(("END", ()))
	return events, notes


# Where the original reads a file differently from NXEngine, the original wins. as_original puts right what compile_nx has read:
#	Headings	The original starts an event behind the first line end after its number (0x421990). NXEngine takes a word there
#			("#1010jenka", a note of the author) for text, and passes over empty lines.
#	Damaged commands	The original takes four characters at fixed places as a number, whatever they are:
#			River, event 110	"<FLJ850:0111": flag 8510 instead of 850. There are 8,000 flags. The bit behind them belongs to the
#						colour of the white flash and is 0, so the original never jumps and shows its warning
#						every time. The command ends one character too late, so the line feed behind it is typed
#						as a letter: one turn. A space does the same; no text box is open then.
#			Little, event 500	"<CNP0250:<FAI0000": object type 14395. Nothing in the game starts this event, so it keeps
#						NXEngine's reading.
FLAG_COUNT = 8000
SKIP_FLAG_COUNT = 64
DAMAGED = {("River", 110): ("FLJ", " ")}		# this command and the line end behind it are not there; the original types this instead


# Lines set in the middle by hand, with blanks in front: signs, and two titles. The original's letters stand 5 points apart in such whole lines, ours 6, so with
# the same blanks a line would end too far right. The original says itself which lines these are: there their middle is the middle of the text.
ORIGINAL_STEP, OUR_STEP = 5, 6
TEXT_LEFT = 20				# x of the first letter in ours; the original's, too, when the middle of its screen is laid on ours
MIDDLE = 124, 129			# between these x


def middle(line, step):
	"""x of the middle of a line's words."""
	words = line.strip(b" ")
	return TEXT_LEFT + step * (len(line) - len(line.lstrip(b" ")) + len(words) / 2)


def centred(text):
	"""A text of a script; the lines that the original has in the middle get as many blanks as bring them nearest to the same place with our letters;
	of two as near the one further right, which is nearer to the middle of the screen."""
	def line(one):
		theirs = middle(one, ORIGINAL_STEP)
		if not one.startswith(b"  ") or not one.strip(b" ") or not MIDDLE[0] <= theirs <= MIDDLE[1]:
			return one
		words = one.lstrip(b" ")
		return min((b" " * n + words for n in range(35)), key=lambda new: (abs(middle(new, OUR_STEP) - theirs), -len(new)))
	return b"\r".join(line(one) for one in text.split(b"\r"))


def as_original(name, text, events):
	"""The events of script file `name`, whose decoded text compile_nx has read, as the original reads them. Returns (events, notes)."""
	notes, out = [], {}
	for number, start in event_starts(text).items():
		script = list(events[number])
		word = text[text.rindex(b"#", 0, start) + 5:start].replace(b"\n", b"")
		if word.strip():
			assert script[0][0] == TEXT and script[0][1].startswith(word), (name, number)
			script[0] = TEXT, script[0][1][len(word):]
			notes.append("#%04d: text on the line of the number: %r" % (number, word))
		else:							# compile_nx has passed over empty lines
			script.insert(0, (TEXT, b"\r" * (len(re.match(rb"(\r\n)*", text[start:])[0]) // 2)))
		out[number] = [op for op in script if op != (TEXT, b"")]
	assert out.keys() == events.keys(), name
	for (file, number), (command, letters) in DAMAGED.items():
		if file == name:
			found = [i for i, op in enumerate(out[number]) if op[0] == command]
			assert len(found) == 1 and out[number][found[0] + 1] == (TEXT, b"\r")
			notes.append("#%04d: %s%s: the original reads another flag and never jumps" % (number, command, out[number][found[0]][1]))
			out[number][found[0]:found[0] + 2] = [(TEXT, letters.encode())]
	return out, notes


# Several jars of Jellyfish Juice: an option of ours. The two places where the scripts say that he can only have one ask for the option,
# with numbers of items that the game does not have; src/script/items.s answers them. Without the option each command goes on as it did.
JUICE, JARS_FULL, JARS_MANY = 8, 72, 73		# <ITJ0072: he has a jar and may not take another. <ITJ0073: he has one, and may have several


def several_jars(name, events):
	"""The events of script file `name` with these two places. Out: (events, notes)."""
	if name == "Weed":			# the chest, and the big jelly that leaves it: "has he got one?"
		at = events[202].index(("ITJ", (JUICE, 204)))
		return {**events, 202: events[202][:at] + [("ITJ", (JARS_FULL, 204))] + events[202][at + 1:]}, ["#0202: the chest asks whether he may take another jar"]
	if name == "Chako":			# her words about it: the same, but for the number
		at, old, new = events[300].index(("ITJ", (JUICE, 302))), b"carry one at", b"carry four at"
		assert 304 not in events and sum(value.count(old) for op, value in events[302] if op == TEXT) == 1
		words = [(op, value.replace(old, new) if op == TEXT else value) for op, value in events[302]]
		return {**events, 300: events[300][:at] + [("ITJ", (JARS_MANY, 304))] + events[300][at:], 304: words}, ["#0304: #0302 for somebody who may have four jars"]
	return events, []


def event_starts(text):
	"""Where the original starts to read each event: behind the first line end after "#number" (0x421990). First one wins."""
	starts = {}
	at = text.find(b"#")
	while at >= 0:
		digits = text[at + 1:at + 5]
		if digits.isdigit():
			starts.setdefault(int(digits), text.index(b"\n", at) + 1)
		at = text.find(b"#", at + 1)
	return starts
