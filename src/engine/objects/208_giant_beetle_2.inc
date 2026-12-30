; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 208
; NAME giant_beetle_2
; BANK 1
; BETWEEN x=beetle_rest_x y=beetle_rest_y
; The giant beetle of the ruined Egg Corridor (type 208, room 49): it flies in wider waves than the first one and shoots twice (209). The original's
; 0x44FCB0. What it does is in shared_giant_beetle.inc.
.include "shared_giant_beetle.inc"
	ROUTINE giant_beetle_2
	GIANT_BEETLE $200, TYPE_GIANT_BEETLE_2_SHOT, $600, 16
