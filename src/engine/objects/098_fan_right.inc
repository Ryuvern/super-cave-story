; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 98
; NAME fan_right
; BANK 2
; Fan (type 98): it blows Quote to the right. The original's 0x43AF20. Where: Grasstown.
.include "shared_fan.inc"
	ROUTINE fan_right
	FAN DIR_RIGHT, new_y, e_y, new_x, e_x, p_y, p_x, 0, p_xspeed
