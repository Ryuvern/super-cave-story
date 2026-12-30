// Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
//
// play: lets a list of register writes go to the emulated sound chip and writes down what comes out. chip.py builds and calls it.
//
//	play <memory> <log> <sound> <seconds>
//
// memory   the 64 KB of the sound memory
// log      the writes in the order of their times: {u32 cycle, u8 register, u8 value, u16 0}
// sound    is written: i16 left, right for every sample
//
// All times are cycles of the sound processor: 1,024,000 per second, 32 per sample. The processor itself stands still.

#include <algorithm>
#include <array>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <memory>
#include <vector>

struct Write { uint32_t cycle; uint8_t address, value; uint16_t none; };

static bool running = false;
static std::vector<int16_t> out;

// Called by the line that chip.py adds to the emulator
static void sampleMade(int16_t left, int16_t right) {
	if(running) { out.push_back(left); out.push_back(right); }
}

#define private public
#include "shvc-sound-emu.cpp"
#undef private

int main(int argc, char** argv) {
	if(argc != 5) { fprintf(stderr, "usage: play <memory> <log> <sound> <seconds>\n"); return 2; }
	std::vector<uint8_t> memory(0x10000);
	FILE* in = fopen(argv[1], "rb");
	const size_t size = in ? fread(memory.data(), 1, memory.size(), in) : 0;
	if(in) fclose(in);
	if(size != memory.size()) { fprintf(stderr, "play: %s is not 64 KB of memory\n", argv[1]); return 1; }

	std::array<uint8_t, 64> noBootRom{};
	auto emulator = std::make_unique<shvc_sound_emu::ShvcSoundEmu>(noBootRom);
	auto& dsp = emulator->smp.dsp;
	emulator->reset({0, 0, 0, 0, 0x02, 0xef, 0, 0});
	memcpy(emulator->apuram_mut().data(), memory.data(), memory.size());
	dsp.write(0x6c, 0xe0);
	dsp.timing.clock = 2;
	dsp.clock.sample = 1;
	running = true;

	uint32_t now = 0;
	const uint32_t end = uint32_t(atof(argv[4]) * 1024000);
	const auto until = [&](uint32_t cycle) { for(; now < std::min(cycle, end); now++) dsp.smpStepped(2); };
	in = fopen(argv[2], "rb");
	if(!in) { fprintf(stderr, "play: cannot read %s\n", argv[2]); return 1; }
	for(Write w; fread(&w, sizeof w, 1, in) == 1;) {
		until(w.cycle);
		if(now >= end) break;
		dsp.write(w.address, w.value);
	}
	fclose(in);
	until(end);

	FILE* f = fopen(argv[3], "wb");
	if(!f || fwrite(out.data(), 2, out.size(), f) != out.size()) { fprintf(stderr, "play: cannot write %s\n", argv[3]); return 1; }
	fclose(f);
}
