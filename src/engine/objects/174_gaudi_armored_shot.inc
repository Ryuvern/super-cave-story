; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 174
; NAME gaudi_armored_shot
; BANK 4
; The shot of the armored gaudi (type 174, made by 173): it flies straight until it hits something, bounces off, falls, and is gone when it touches
; the floor. The original's 0x44A3C0.
; States: 0 flies, 2 falls. It flies in state 0, as in the original. e_timer2 = how often it has met something. Its maker looks left: that is the
; order of the pictures.
.include "shared_far.inc"
.include "shared_moves.inc"
METAL_FALL	= ACCEL($40)
METAL_FASTEST	= SPEED($5FF)
METAL_BOUNCES	= SPEED($200)

	OWN_FIELDS
	OWN "metal_flies", 2		; behind its first step

	ROUTINE gaudi_armored_shot
	lda e_state
	cmp #2
	beq @falls
	lda e_metal_flies
	FAR_BEQ @first
@flies:	MOVE_X				; it has moved before it bounces
	MOVE_Y
@touches:
	lda e_touch
	and #TOUCH_LEFT | TOUCH_RIGHT | TOUCH_UP | TOUCH_FLOOR
	FAR_BNE @bounces
@picture:
	unless_tick @end
	lda e_frame			; three pictures, another in each step, the original's backwards
	dec a
	bpl :+
	lda #2
:	sta e_frame
	PICTURE_IS_A
@end:	NEXT_OBJECT

@falls:	lda e_yspeed
	clc
	adc #METAL_FALL
	sta e_yspeed
	MOVE_BY_A e_y			; the limit counts from the next step on
	MOVE_X
	bit e_touch
	bpl @limit
	lda e_timer2			; the first bounce counts too
	inc a
	sta e_timer2
	cmp #2
	bpl @gone
@limit:	LIMIT e_yspeed, METAL_FASTEST
	jmp @picture
@gone:	NEW_HERE
	EFFECT EFFECT_STOP
	OBJECT_ENDS

@bounces:
	bit #TOUCH_LEFT
	beq :+
	ldx #METAL_BOUNCES
	stx e_xspeed
:	bit #TOUCH_RIGHT
	beq :+
	ldx #.loword(-METAL_BOUNCES)
	stx e_xspeed
:	bit #TOUCH_UP
	beq :+
	ldx #METAL_BOUNCES
	stx e_yspeed
:	cmp #TOUCH_FLOOR
	bcc :+
	ldx #.loword(-LAUNCH_200_40)
	stx e_yspeed
:	lda #2
	sta e_state
	inc e_timer2
	HOLD_BY_SPEED
	HOLD_ON HOLD_DOWN		; it falls from here on, also when it came straight from the side
	SOUND SOUND_SHIELD
	jmp @picture

@first:	inc e_metal_flies
	HOLD_BY_SPEED			; it has its speed for good
	MOVE_X
	MOVE_Y
	LIMIT e_yspeed, METAL_FASTEST
	lda e_dir
	bne :+
	lda #2				; thrown to the right it falls from the next step on
	sta e_state
	HOLD_ON HOLD_DOWN
:	jmp @touches
