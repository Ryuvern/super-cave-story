; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 8
; NAME free_beetle
; BANK 1
; BETWEEN x=beetle_rest_x y=beetle_rest_y
; The beetle of the first Egg Corridor that flies in from the side (type 8). See shared_free_beetle.inc. The original's 0x427F00.
.include "shared_free_beetle.inc"
	ROUTINE free_beetle
	; $100 = the highest speed of its way up and down, the original's number
	FREE_BEETLE $100
