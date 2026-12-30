; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Saved games: what a file needs that uses save.s. Include platform.inc first. The offsets inside a block come from
; tools/data/savegame.py layout.
.include "save_layout.inc"
.assert SAVE_AREA_SIZE = SAVE_AREA_BYTES, error, "the saved games need another write protection"

SAVE_BANK	= ^SAVE_AREA

; ---- What a block holds: argument of the routines
KIND_SLOT_1	= 0
KIND_SLOT_2	= 1
KIND_SLOT_3	= 2
KIND_SETTINGS	= 3

; ---- save_mended: how a repaired copy of a saved game reads. The numbers are those of the words that tell of it (power_word, src/ui/settings.s)
MENDED_WHOLE	= 2
MENDED_FAILED	= 4
.global save_mended : far, SAVE_PROOF : abs	; SAVE_PROOF: save_state while such a copy waits to be read back

; ---- Variables and routines of save.s
.global save_state, save_good, save_count, save_best, save_result, save_size
.global save_look, save_load, save_start, save_step, save_finish, save_erase	; end in RTS, from bank 0
.global fsave_look, fsave_load, fsave_take, fsave_start, fsave_step, fsave_finish, fsave_erase	; end in RTL, from any bank
