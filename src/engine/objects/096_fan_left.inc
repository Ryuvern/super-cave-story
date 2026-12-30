; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 96
; NAME fan_left
; BANK 2
; Fan (type 96): it blows Quote to the left. The original's 0x43AAF0. Where: Grasstown.
.include "shared_fan.inc"
	ROUTINE fan_left
	FAN DIR_LEFT, new_y, e_y, new_x, e_x, p_y, p_x, 1, p_xspeed
