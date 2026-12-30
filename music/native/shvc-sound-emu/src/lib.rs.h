// Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
//
// Stands in for the header that Rust's cxx generates for the emulator, so that it can be built from C++ alone.
#pragma once
#include <cstdint>
namespace shvc_sound_emu {
struct ResetRegisters {
	uint16_t pc;
	uint8_t a, x, y, psw, sp, esa, edl;
};
}
