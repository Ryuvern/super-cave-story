#!/usr/bin/env python3
# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""What the routines of the original program store, test and call, each as one line of text with its numbers. sound/own/convert/wishes.py looks there for
the sounds that a routine starts and the objects that it makes: collect(Catalog(), entry)."""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import names
from catalog import Catalog
from lift import contains, is_local, negate, single


class Collector:
	"""Goes through the statements of one routine."""

	def __init__(self, catalog, start):
		self.lifted, self.renderer = catalog.lift(start)
		self.lines = []
		self.covered = {base + 4 * n for base, _, rectangles in self.lifted.tables for n in range(4 * len(rectangles))}
		for block in self.lifted.order:
			for statement in block.statements:
				self.collect(statement)

	def collect(self, statement):
		render = self.renderer
		if statement.kind in ("store", "copy") and is_local(statement.target) and statement.target[1] in self.covered:
			return
		for value in (statement.value, statement.target):
			if value:
				self.calls_in(value, statement)
		if statement.kind in ("store", "copy", "result"):
			self.lines.append(render.statement(statement))
		elif statement.kind == "if":
			forward = statement.goto > statement.address
			self.condition(negate(statement.value) if forward else statement.value)
		elif statement.kind == "switch":
			self.lines.append("cases of %s: %s" % (render.sum(statement.value), ", ".join(str(n) for n in sorted(statement.cases))))

	def condition(self, condition):
		atom = single(condition)
		if atom and atom[0] == "op" and atom[1] in ("and", "or"):
			for part in atom[2]:
				self.condition(part)
			return
		self.lines.append("test " + self.renderer.sum(condition))

	def calls_in(self, expression, statement):
		found = []
		def note(atom):
			if atom[0] == "call" and atom[1] not in found:
				found.append(atom[1])
				for argument in self.lifted.calls[atom[1]][1]:
					contains(argument, note)
			return False
		contains(expression, note)
		for number in found:
			target = self.lifted.calls[number][0]
			name = names.ROUTINES.get(target, ("",))[0] if isinstance(target, int) else ""
			text = self.renderer.call(number)
			if name == "random":
				use = self.renderer.statement(statement).replace(text, "random") if statement.kind in ("store", "call") else "test"
				self.lines.append("%s  in  %s" % (text, use))
			elif name not in ("sin", "cos", "angle", "memset"):
				self.lines.append(text)


def collect(catalog, entry):
	"""The lines of all routines of an entry (catalog.py)."""
	return [line for start in entry.routines for line in Collector(catalog, start).lines]
