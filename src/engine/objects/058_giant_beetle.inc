; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 58
; NAME giant_beetle
; BANK 1
; BETWEEN x=beetle_rest_x y=beetle_rest_y
; The giant beetle of the first Egg Corridor (type 58): it flies in from the side and shoots at Quote, one shot (84) at a time. The original's 0x431C20.
; All that it does is in shared_giant_beetle.inc, which also explains the four numbers.
.include "shared_giant_beetle.inc"
	ROUTINE giant_beetle
	GIANT_BEETLE $100, TYPE_GIANT_BEETLE_SHOT, $400, 8
