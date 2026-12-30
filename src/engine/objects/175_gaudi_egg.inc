; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 175
; NAME gaudi_egg
; BANK 4
; Gaudi egg (type 175): on the floor, or on the ceiling (direction right); it breaks when it is hit. The original's 0x44A610. Where: Labyrinth M.
; States: 0 new, 1 whole, 10 broken.
.include "shared_far.inc"
.include "shared_moves.inc"
EGG_FALL	= ACCEL($20)
EGG_FASTEST	= SPEED($5FF)
EGG_LIFE	= 90			; it begins with 100
EGG_EXP		= 6
	OWN_FIELDS
	OWN "egg_hangs", 2		; it has come to the ceiling, and the drawing knows it

	ROUTINE gaudi_egg
	lda e_state
	FAR_BEQ @first
	cmp #3
	bcs @falls			; broken it stays where it is, harmless
@whole:	lda e_hp
	cmp #EGG_LIFE
	FAR_BMI @breaks
@falls:	lda e_dir
	cmp #DIR_LEFT
	FAR_BNE @rises
	FALL_HOLDS EGG_FALL, EGG_FASTEST
	NEXT_OBJECT
@first:	stz e_frame
	PICTURE_CHANGED
	inc e_state
	jmp @whole
@breaks:
	SOUND SOUND_CRASH
	NEW_HERE
	lda #12
	tax
	CALL_NEAR smoke_right
	lda #EGG_EXP
	CALL_NEAR drop_reward
	lda e_flag
	FLAG_SET_A
	lda e_damage_shown		; the damage rises at once, and once more behind the shaking, as in the original
	beq :+
	pha
	THIS_HANDLE
	pla
	CALL_NEAR number_new
:	lda #10
	sta e_state
	lda #1
	sta e_frame
	PICTURE_CHANGED
	BITS_OFF BIT_SHOOTABLE
	stz e_damage
	jmp @falls

; On the ceiling it falls upwards
@rises:	lda e_yspeed
	bne @moves
	lda e_touch
	and #TOUCH_UP
	beq @begins
	lda e_egg_hangs
	bne @pull
	inc e_egg_hangs
	HOLD 0
	bra @pull
@begins:
	stz e_egg_hangs
	HOLD HOLD_DOWN
@pull:	lda #0
@moves:	sec
	sbc #EGG_FALL
	cmp #.loword(-EGG_FASTEST)
	bpl :+
	lda #.loword(-EGG_FASTEST)
:	sta e_yspeed
	MOVE_BY_A e_y
	NEXT_OBJECT
