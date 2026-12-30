; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 99
; NAME fan_down
; BANK 2
; Fan (type 99): it blows Quote downwards. The original's 0x43B140. Where: the Deserted House, only one.
.include "shared_fan.inc"
	ROUTINE fan_down
	FAN DIR_DOWN, new_x, e_x, new_y, e_y, p_x, p_y, 0, p_yspeed
