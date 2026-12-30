; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 292
; NAME quake
; BANK 1
; SPRITES 0
; The room shakes as long as this is in it (type 292): ten steps from each step on, also when a longer quake was asked for. It stands in 18 rooms
; of the island: in the Prefab House (room 79) always, in the others only from story flag 1341 on, which the script of the Black Space sets (room 68).
; That script makes one, too. It has no picture and no states. The original's 0x4618B0.
QUAKE_STEPS	= TIME(10)

	ROUTINE quake
	QUAKE QUAKE_STEPS
	NEXT_OBJECT
