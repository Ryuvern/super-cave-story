; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 149
; NAME block_across
; BANK 2
; Moving block of the Labyrinth, left and right (type 149): it runs to the other wall when Quote is beside its way. The original's 0x445170.
; Where: Labyrinth I and H.
.include "shared_moves.inc"
.include "shared_block.inc"
	ROUTINE block_across
	MOVING_BLOCK e_x, p_x, e_xspeed, new_x, e_y, p_y, new_y, TOUCH_LEFT, TOUCH_RIGHT, HOLD_ACROSS
