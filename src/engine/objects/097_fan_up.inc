; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 97
; NAME fan_up
; BANK 2
; Fan (type 97): it blows Quote upwards. The original's 0x43AD10. Where: Grasstown, the Gum Room, the ruined Egg Corridor, the Final Cave.
.include "shared_fan.inc"
	ROUTINE fan_up
	FAN DIR_UP, new_x, e_x, new_y, e_y, p_x, p_y, 1, p_yspeed
