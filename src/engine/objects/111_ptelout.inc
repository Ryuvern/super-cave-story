; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 111
; NAME ptelout
; BANK 1
; SPRITES 3 4
; Quote leaves through a teleporter (type 111, made by scripts): he hops onto it and vanishes from below. The original's 0x43CDE0. Sound: 29.
; States: 0 new, 1 waits, 2 hops, 3 stands on the teleporter, 4 vanishes. e_timer = steps in this state, in 4 steps left.
; Coming down his hit box reaches 16 pixels below his middle, not 8: so he lands 8 pixels above the floor, on the teleporter.
.include "shared_far.inc"
.include "shared_moves.inc"
.include "shared_teleport.inc"
OWN_FIELDS
OWN "ptelout_mask", 2			; the Mimiga Mask, as he is shown
OWN "ptelout_long", 2			; 1: his box is the longer one
PTELOUT_FALL	= ACCEL($40)
PTELOUT_HOP	= LAUNCH_2FF_40
PTELOUT_WAITS	= TIME(20)
PTELOUT_STANDS	= TIME(40)
PTELOUT_FADES	= TIME(64)

	ROUTINE ptelout
	QUOTE_WEARS e_ptelout_mask
	lda e_state
	cmp #3
	jeq @stands
	jcs @fades
	dec a
	jne @hops_or_first
	jmp @waits
@first:
	stz e_frame
	PICTURE_CHANGED
	inc e_state
	lda e_y				; the script puts him into the floor
	sec
	sbc #16 * PIXEL
	sta e_y
	bcs @falls
	dec e_y + 2
@falls:	FALL_HOLDS PTELOUT_FALL
	NEXT_OBJECT

@waits:	unless_tick @to_falls
	lda e_timer
	inc a
	sta e_timer
	cmp #PTELOUT_WAITS + 1
	bcc @to_falls
	stz e_timer
	lda #2
	sta e_state
	dec a
	sta e_frame
	PICTURE_CHANGED
	lda #.loword(-PTELOUT_HOP)
	sta e_yspeed
	HOLD_ON HOLD_DOWN
@to_falls:
	jmp @falls

@stands:
	unless_tick @to_falls
	lda e_timer
	inc a
	sta e_timer
	cmp #PTELOUT_STANDS + 1
	bcc @to_falls
	inc e_state
	lda #PTELOUT_FADES
	sta e_timer
	SOUND SOUND_TELEPORT
	jmp @falls

@fades:	cmp #4
	bne @falls_too
	unless_tick @falls_too
	lda e_timer
	dec a
	beq @gone
	sta e_timer
	CUT_IS_A 2
@falls_too:
	jmp @falls
@gone:	OBJECT_ENDS

; States 0 and 2. Coming down he gets the longer box, once
@hops_or_first:
	jmi @first
	lda e_yspeed
	beq @up
	bmi @up
	lda e_ptelout_long
	bne @up
	inc e_ptelout_long
	lda #6
	sta t_1
	sta t_2
	lda #5
	sta t_3
	lda #16
	sta t_4
	THIS_HANDLE
	jsr object_hit_box
@up:	bit e_touch
	bpl @falls_too
	inc e_state
	stz e_timer
	stz e_frame
	PICTURE_CHANGED
	jmp @falls
