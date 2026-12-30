; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 104
; NAME frog
; BANK 3
; BETWEEN x=frog_rest_x y=frog_rest_y
; Frog (type 104) of Grasstown: shared_frog.inc says what it does. The original's 0x43B7F0. Sound: 30, silent while the player is hidden.
.include "shared_frog.inc"
FROG_JUMP	= POS($5FF)
FROG_ACROSS	= POS($200)
	ROUTINE frog
	FLIES_BEGINS e_frog_rest_x, e_frog_rest_y
	FROG FROG_JUMP, FROG_ACROSS, SOUND_ENEMY_JUMPS, 1
