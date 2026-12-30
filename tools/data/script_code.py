# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""The game's script byte code: encoder and decoder.

Two kinds of byte streams:

  Code    One byte per command: opcode * 2, so that it can index a jump table at once. Then the parameters, one or
          two bytes each, low byte first (kinds in tsc.COMMANDS). A jump target is the 16-bit address of the event
          in the script bank.
  Text    What stands between two commands of the code: characters, line ends, <NOD, <CLR and <NUM, up to a 0 byte.
          The code calls it with TXT and the number of the string. Every language has its own set of strings.
"""

import tsc
from tsc import TEXT

TXT = "TXT"				# our command: show a string of the current language
NEWLINE = "NL"				# our command: a line end outside a string
OPCODES = {name: i * 2 for i, name in enumerate(tsc.NAMES + [TXT, NEWLINE])}
OPCODE_NAMES = {v: k for k, v in OPCODES.items()}
KINDS = dict(tsc.COMMANDS, **{TXT: "w", NEWLINE: ""})
TXT_STEP = 3				# the parameter of TXT is the string's number * 3: the offset in the pointer table

TEXT_END, TEXT_CR, TEXT_NOD, TEXT_CLR, TEXT_NUM = range(5)
TEXT_CODES = {"NOD": TEXT_NOD, "CLR": TEXT_CLR, "NUM": TEXT_NUM}

JUMPS = {"EVE": 0, "FLJ": 1, "ITJ": 1, "AMJ": 1, "SKJ": 1, "NCJ": 1, "ECJ": 1, "YNJ": 0, "MPJ": 0}
SHOWS_BOX = {"MSG", "MS2", "MS3"}
HIDES_BOX = {"CLO"}


def cut_dead_code(script):
	"""Drop what follows the first command that always leaves the event. Returns (script, dropped commands)."""
	for i, (name, _) in enumerate(script):
		if name in tsc.TERMINATORS:
			return script[:i + 1], script[i + 1:]
	raise ValueError("event without an end")


def is_line_ends(op):
	return op[0] == TEXT and not op[1].strip(b"\r")


def box_states(pages, head):
	"""For each command, whether the text box can be on the screen when it runs.

	pages: {page: {event: script}}. Every event can be started from outside, with the box off (NXEngine's
	StartScript resets it), or by a jump, which keeps the box. Returns {(page, event): [set of states per command]}.
	"""
	states = {(p, e): [set() for _ in s] for p, events in pages.items() for e, s in events.items()}
	todo = [(p, e, False) for p, e in states]
	while todo:
		page, event, on = todo.pop()
		seen = states[page, event]
		for i, (name, value) in enumerate(pages[page][event]):
			if on in seen[i]:
				break
			seen[i].add(on)
			if name in SHOWS_BOX:
				on = True
			elif name in HIDES_BOX:
				on = False
			elif name in JUMPS:
				target, _ = destination(pages, head, page, value[JUMPS[name]])
				todo.append((*target, on))
	return states


def resolve(pages, head, page, event):
	"""Where a jump goes: the event of the same file, or of Head.tsc, or None when neither has it."""
	if event in pages[page]:
		return page, event
	if event in pages[head]:
		return head, event
	return None


def destination(pages, head, page, event):
	"""Where a jump goes in the original: (page, event), number that is typed first or None.

	It looks for the event from the start of Head.tsc on and stops at the first higher number (0x421AF0). A jump to an event that does not
	exist goes on there, and what follows is text: the digits of that event, then its script. Without a higher number the script ends: event 0
	of Head.tsc does that.
	"""
	found = resolve(pages, head, page, event)
	if found:
		return found, None
	for p in (head, page):
		for number in pages[p]:
			if number > event:
				return (p, number), number
	return (head, 0), None


def simplify(script, states):
	"""Drop line ends that run while no text box is on the screen: they take no time and nobody sees them."""
	out = []
	for op, seen in zip(script, states):
		if is_line_ends(op) and True not in seen:
			continue
		out.append(op)
	return out


def split_text(script):
	"""Replace each run of texts, <NOD, <CLR, <NUM and line ends that holds a text by (TXT, run)."""
	out, i = [], 0
	while i < len(script):
		j = i
		while j < len(script) and (script[j][0] == TEXT or script[j][0] in TEXT_CODES):
			j += 1
		run = script[i:j]
		if any(op[0] == TEXT and not is_line_ends(op) for op in run):
			out.append((TXT, encode_text(run)))
		else:
			for name, value in run:
				out += [(NEWLINE, ())] * len(value) if name == TEXT else [(name, value)]
		if j < len(script):
			out.append(script[j])
		i = j + 1
	return out


def encode_text(run):
	out = bytearray()
	for name, value in run:
		if name == TEXT:
			assert all(c == 13 or 32 <= c < 127 for c in value), value
			out += value.replace(b"\r", bytes([TEXT_CR]))
		else:
			assert name != "NUM" or value == (0,)
			out.append(TEXT_CODES[name])
	return bytes(out + bytes([TEXT_END]))


def decode_text(data):
	"""A string of the text bank as a list of commands and texts."""
	out, text = [], bytearray()
	names = {v: k for k, v in TEXT_CODES.items()}
	assert data[-1] == TEXT_END
	for c in data[:-1]:
		if c in names:
			if text:
				out.append((TEXT, bytes(text)))
				text = bytearray()
			out.append((names[c], (0,) if c == TEXT_NUM else ()))
		else:
			text.append(13 if c == TEXT_CR else c)
	if text:
		out.append((TEXT, bytes(text)))
	return out


def size(op):
	return 1 + sum(1 if k == "b" else 2 for k in KINDS[op[0]])


def encode(op, target, string):
	"""Bytes of one command. `target` maps an event number to an address, `string` a text to its number."""
	name, value = op
	if name == TXT:
		value = (string(value) * TXT_STEP,)
	out = bytearray([OPCODES[name]])
	for kind, v in zip(KINDS[name], value, strict=True):
		if kind == "e":
			v = target(v)
		out += v.to_bytes(1 if kind == "b" else 2, "little")
	return bytes(out)


def decode(bank, address, most=None):
	"""Read commands from `address` up to the first one that always leaves the event, or only so many."""
	out = []
	while len(out) != most:
		name = OPCODE_NAMES[bank[address]]
		address += 1
		value = []
		for kind in KINDS[name]:
			n = 1 if kind == "b" else 2
			value.append(int.from_bytes(bank[address:address + n], "little"))
			address += n
		out.append((name, tuple(value)))
		if name in tsc.TERMINATORS:
			break
	return out
