; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 210
; NAME free_beetle_2
; BANK 1
; BETWEEN x=beetle_rest_x y=beetle_rest_y
; The beetle of the ruined Egg Corridor that flies in from the side, in wider waves than the first one (type 210, room 49). The original's 0x450400.
; What it does is in shared_free_beetle.inc.
.include "shared_free_beetle.inc"
	ROUTINE free_beetle_2
	FREE_BEETLE $200
