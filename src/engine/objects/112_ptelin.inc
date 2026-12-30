; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 112
; NAME ptelin
; BANK 1
; SPRITES 3 4
; Quote arrives through a teleporter (type 112, made by scripts): he appears from above and drops from it to the floor. The original's 0x43D0A0.
; Sound: 29.
; States: 0 new, 1 appears, 2 waits, 3 drops, 4 stands on the floor. e_timer = steps in this state.
; At first his hit box reaches 16 pixels below his middle (npc.tbl): so he stands 8 pixels above the floor, on the teleporter.
.include "shared_far.inc"
.include "shared_moves.inc"
.include "shared_teleport.inc"
OWN_FIELDS
OWN "ptelin_mask", 2			; the Mimiga Mask, as he is shown
PTELIN_FALL	= ACCEL($40)
PTELIN_COMES	= TIME(64)
PTELIN_WAITS	= TIME(20)

	ROUTINE ptelin
	QUOTE_WEARS e_ptelin_mask
	lda e_state
	dec a
	jne @other
	bra @comes
@to_falls:
	jmp @falls
@comes:	unless_tick @to_falls
	lda e_timer
	inc a
	sta e_timer
	cmp #PTELIN_COMES
	jeq @is_there
	CUT_IS_A 2
@falls:	FALL_HOLDS PTELIN_FALL
	NEXT_OBJECT
@is_there:
	inc e_state
	stz e_timer
	CUT_WHOLE
	jmp @falls

@other:	jmi @first
	dec a
	beq @waits
	dec a
	bne @falls_too			; 4: he stands on the floor
	bit e_touch
	bpl @falls_too
	inc e_state
	stz e_timer
	stz e_frame
	PICTURE_CHANGED
	bra @falls_too
@waits:	unless_tick @falls_too
	lda e_timer
	inc a
	sta e_timer
	cmp #PTELIN_WAITS + 1
	bcc @falls_too
	inc e_state
; He steps down from it: a box that ends at his feet
	lda #1
	sta e_frame
	PICTURE_CHANGED
	lda #6
	sta t_1
	sta t_2
	lda #5
	sta t_3
	lda #8
	sta t_4
	THIS_HANDLE
	jsr object_hit_box
@falls_too:
	jmp @falls

@first:	inc e_state
	stz e_animtimer
	lda e_x
	clc
	adc #16 * PIXEL
	sta e_x
	bcc :+
	inc e_x + 2
:	lda e_y
	clc
	adc #8 * PIXEL
	sta e_y
	bcc :+
	inc e_y + 2
:	HIDE
	SOUND SOUND_TELEPORT
	jmp @comes
