# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Puts the statements of a routine into order as text with nested conditions and loops."""

from lift import negate, single


class Region:
	def __init__(self, kind, end):
		self.kind = kind
		self.end = end
		self.last = None	# for a counted loop: the block with 'i += 1', which stands before the test
		self.closing = None	# for a loop: address of the block that jumps back


def ranges(numbers):
	"""[1, 2, 3, 7] -> '1-3, 7'"""
	runs = []
	for value in sorted(set(numbers)):
		if runs and value == runs[-1][1] + 1:
			runs[-1][1] = value
		else:
			runs.append([value, value])
	return ", ".join(str(a) if a == b else "%d-%d" % (a, b) if b > a + 1 else "%d, %d" % (a, b) for a, b in runs)


class Writer:
	"""lines is a list of (depth, address, text); labels that nothing jumps to are left out."""

	def __init__(self, lifted, renderer, state_name=None):
		self.lifted = lifted
		self.renderer = renderer
		self.state_name = state_name
		self.out = []
		self.needed = set()
		self.entries = {}	# address -> [(what is chosen, number)]
		self.defaults = {}
		self.regions = []
		self.skipped = set()
		self.find_loops()
		self.write()

	def find_loops(self):
		"""start of the loop -> (block that jumps back, block that counts or None)."""
		self.loops = {}
		order = self.lifted.order
		self.next = {block.start: order[n + 1].start if n + 1 < len(order) else 0xFFFFFFFF for n, block in enumerate(order)}
		for block in order:
			last = block.statements[-1] if block.statements else None
			if last and last.kind == "goto" and last.goto in self.lifted.blocks and last.goto <= block.start:
				self.loops.setdefault(last.goto, []).append(block)

	def add(self, text, address):
		self.out.append((len(self.regions), address, text))

	def goto(self, address):
		self.needed.add(address)
		return "goto L_%06x" % address

	def loop_end(self):
		for region in reversed(self.regions):
			if region.kind == "loop":
				return region.end
		return None

	def write(self):
		for block in self.lifted.order:
			if block.start in self.skipped:
				continue
			self.close(block)
			self.head(block)
			self.body(block)
		self.close(None)

	def close(self, block):
		start = block.start if block else 0xFFFFFFFF
		while self.regions and self.regions[-1].end <= start:
			region = self.regions.pop()
			limit = self.regions[-1].end if self.regions else 0xFFFFFFFF
			if region.kind == "if" and block and self.out and self.out[-1][2].startswith("goto L_") and len(self.out[-1]) == 3:
				target = int(self.out[-1][2][7:], 16)
				if start < target <= limit and region.end == start and target not in self.entries:
					self.out.pop()
					self.out.append((len(self.regions), start, "} else {"))
					self.regions.append(Region("else", target))
					break
			self.out.append((len(self.regions), None, "}"))

	def head(self, block):
		start = block.start
		if start in self.entries:
			before = self.out[-1][2] if self.out else ""
			falls = not (before.startswith(("goto", "return", "again", "leave")) or before.startswith("choose"))
			for what in dict.fromkeys(what for what, _ in self.entries[start]):
				numbers = ranges([n for w, n in self.entries[start] if w == what])
				label = "%s %s starts here" % (what, numbers) if what == "state" else "case %s = %s" % (what, numbers)
				self.out.append((len(self.regions), start, "--- %s%s ---" % (label, " (also reached from above)" if falls else "")))
		if start in self.defaults:
			self.out.append((len(self.regions), start, "--- every other %s comes here ---" % self.defaults[start]))
		self.out.append((len(self.regions), start, "L_%06x:" % start))
		if start in self.loops and not (self.regions and self.regions[-1].closing == start):
			last = self.loops[start][-1]
			limit = self.regions[-1].end if self.regions else 0xFFFFFFFF
			if self.next[last.start] <= limit:
				self.add("loop {", start)
				region = Region("loop", self.next[last.start])
				region.closing = start
				self.regions.append(region)

	def body(self, block):
		for statement in block.statements:
			if statement.kind == "goto":
				self.jump(block, statement)
			elif statement.kind == "if":
				self.condition(block, statement)
			elif statement.kind == "switch":
				self.switch(statement)
			else:
				self.add(self.renderer.statement(statement), statement.address)

	def jump(self, block, statement):
		target = statement.goto
		if target is None:
			self.add("goto " + "an address from memory", statement.address)
			return
		following = self.lifted.blocks.get(self.next[block.start])
		if following and following.start in self.loops and following.falls and following.falls.start == target and \
				following.before == [self.loops[following.start][-1]]:
			# for (...): jump to the test, 'i += 1' stands between.
			last = self.loops[following.start][-1]
			region = Region("loop", self.next[last.start])
			region.last = following
			region.closing = following.start
			self.add("loop {", statement.address)
			self.regions.append(region)
			self.skipped.add(following.start)
			return
		for region in reversed(self.regions):
			if region.kind != "loop":
				continue
			if target == region.closing:
				if region.last:
					for step in region.last.statements:
						self.add(self.renderer.statement(step), step.address)
				if self.next[block.start] != region.end:
					self.add("again", statement.address)
				return
			if target == region.end:
				self.add("leave the loop", statement.address)
				return
			break
		if target == self.next[block.start]:
			return	# jumps to the next statement
		self.add(self.goto(target), statement.address)

	def condition(self, block, statement):
		target = statement.goto
		limit = self.regions[-1].end if self.regions else 0xFFFFFFFF
		if target == self.loop_end():
			self.add("leave the loop if " + self.plain(statement.value), statement.address)
		elif target > statement.address and target <= limit and target not in self.entries:
			self.add("if %s {" % self.plain(negate(statement.value)), statement.address)
			self.regions.append(Region("if", target))
		else:
			self.add("if %s %s" % (self.plain(statement.value), self.goto(target)), statement.address)

	def plain(self, condition):
		text = self.renderer.sum(condition)
		atom = single(condition)
		if atom and atom[0] == "op" and atom[1] in ("and", "or"):
			text = text[1:-1]
		return text

	def switch(self, statement):
		what = self.renderer.sum(statement.value)
		if what.endswith(".state"):
			what = "state"
		for value, target in statement.cases.items():
			self.entries.setdefault(target, []).append((what, value))
		if statement.default is not None:
			self.defaults[statement.default] = what
		self.add("choose by %s" % self.renderer.sum(statement.value), statement.address)

	def text(self, addresses=True):
		"""The finished lines."""
		lines = []
		for depth, address, text in self.out:
			if text.startswith("L_"):
				if int(text[2:-1], 16) not in self.needed:
					continue
				lines.append(("%06x  " % address if addresses else "") + text)
				continue
			front = ("%06x  " % address if address else " " * 8) if addresses else ""
			lines.append(front + "    " * (depth + 1) + text)
		return lines
