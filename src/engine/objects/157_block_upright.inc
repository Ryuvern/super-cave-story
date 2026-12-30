; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 157
; NAME block_upright
; BANK 2
; Moving block of the Labyrinth, up and down (type 157): it runs to the other wall when Quote is above or below it. The original's 0x446CA0.
; Where: Labyrinth W.
.include "shared_moves.inc"
.include "shared_block.inc"
	ROUTINE block_upright
	MOVING_BLOCK e_y, p_y, e_yspeed, new_y, e_x, p_x, new_x, TOUCH_UP, TOUCH_FLOOR, HOLD_DOWN
