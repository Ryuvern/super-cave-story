; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 18
; NAME door
; BANK 0
; Door (type 18): one picture for direction left (the original's 0), another for the rest. In state 1, which only scripts set, it smokes once and is in
; state 0 again. The original's 0x42A360. Quote goes through it by its script; what stands here is only how it looks.
DOOR_CLOUDS	= 4
DOOR_UP		= SPEED($600)
DOOR_ASIDE	= SPEED($155)

	ROUTINE door
	lda e_state
	bne @other
	lda e_dir
	dec a
	beq @left
	lda e_frame
	beq @turns
	NEXT_OBJECT
@left:	lda e_frame
	beq @end
	lda #1				; 1 - 1 = the picture of direction left
@turns:	eor #1
	sta e_frame
	PICTURE_CHANGED
@end:	NEXT_OBJECT

@other:	dec a
	bne @end			; no state of its own
	lda #DOOR_CLOUDS
	sta o_1
	NEW_HERE
	NEW_PLAIN
@cloud:	lda #DOOR_UP + 1
	jsr random_below
	sec
	sbc #DOOR_UP
	sta new_yspeed
	lda #2 * DOOR_ASIDE + 1
	jsr random_below
	sec
	sbc #DOOR_ASIDE
	sta new_xspeed
	MAKE TYPE_CLOUD
	dec o_1
	bne @cloud
	stz e_state
	stz e_frame			; for this step the picture of direction left
	PICTURE_CHANGED
	NEXT_OBJECT
