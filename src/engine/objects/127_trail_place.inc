; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 127 128 129
; NAME trail_place
; BANK 1
; The trails of the Machine Gun (127, 128), of the Snake and the Fireball (129) are objects in the original: 0x440760, 0x4408B0, 0x440CF0. Here the
; weapons draw them and keep them in records of their own (src/weapons/effects.s, trail_new), so nobody makes these types in the game. The comparison
; build (-DPLACES_STAY=1) makes one beside each trail, that holds the original's place in the list as long:
; e_timer = the steps it has.
	ROUTINE trail_place
	dec e_timer
	beq :+
	NEXT_OBJECT
:	OBJECT_ENDS
