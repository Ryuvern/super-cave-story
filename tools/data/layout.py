# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""Places blocks of data in 64 KB banks, so that no block crosses a bank border."""

BANK_SIZE = 0x10000


class Layout:
	"""Banks from `first_bank` on. The CPU address of a byte is bank:offset, as in $C0-$FF of an SA-1 cartridge."""

	def __init__(self, first_bank):
		self.first_bank = first_bank
		self.banks = []				# bytearrays
		self.closed = 0				# banks below this one take no more blocks
		self.blocks = []			# (name, address, size), for the report
		self.beside = {}			# name: bytes of a table that has a file of its own and no place in the banks

	def place(self, name, data, align=1):
		"""Put `data` in the first open bank with room. Returns its 24-bit address."""
		assert len(data) <= BANK_SIZE, name
		for i in range(self.closed, len(self.banks) + 1):
			if i == len(self.banks):
				self.banks.append(bytearray())
			bank = self.banks[i]
			start = -(-len(bank) // align) * align
			if start + len(data) <= BANK_SIZE:
				bank += bytes(start - len(bank)) + data
				address = (self.first_bank + i) << 16 | start
				self.blocks.append((name, address, len(data)))
				return address

	def new_bank(self):
		"""Leave what is free in the banks so far, so that the next blocks start a bank of their own."""
		self.closed = len(self.banks)

	def patch(self, address, data):
		bank = self.banks[(address >> 16) - self.first_bank]
		offset = address & 0xFFFF
		bank[offset:offset + len(data)] = data


def far(address):
	"""A 24-bit address, low byte first."""
	return address.to_bytes(3, "little")
