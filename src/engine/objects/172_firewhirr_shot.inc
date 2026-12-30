; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 172
; NAME firewhirr_shot
; BANK 3
; Shot of the Firewhirr (type 172, made by 171): it flies straight on until it touches a wall. The original's 0x449C10. e_state = 1: behind its
; first step.
WHIRR_SHOT_FAST	= SPEED($200)
WHIRR_SHOT_PICTURE = TIME(2)

	OWN_FIELDS
	OWN "whirr_shot_slope", 2		; what it flies along, as the drawing knows it: a sloped floor, or a ceiling, which has no word for its slope

	ROUTINE firewhirr_shot
	unless_tick @flies
	lda e_animtimer			; three pictures, two steps each
	inc a
	cmp #WHIRR_SHOT_PICTURE
	bcc @same
	lda e_frame
	inc a
	cmp #3
	bcc :+
	lda #0
:	sta e_frame
	PICTURE_IS_A
	lda #0
@same:	sta e_animtimer
@flies:	lda e_dir
	cmp #DIR_LEFT
	bne @right
	lda e_x				; to the left
	sec
	sbc #WHIRR_SHOT_FAST
	sta e_x
	bcs @moved
	dec e_x + 2
	bra @moved
@right:	lda e_x
	clc
	adc #WHIRR_SHOT_FAST
	sta e_x
	bcc @moved
	inc e_x + 2
@moved:	lda e_touch
	bit #TOUCH_LEFT | TOUCH_RIGHT
	bne @hits
	ldx e_state
	beq @first
	and #TOUCH_SLOPE_L | TOUCH_SLOPE_R | TOUCH_UP
	cmp e_whirr_shot_slope
	bne @slope
	NEXT_OBJECT
@slope:	sta e_whirr_shot_slope		; along a slope it goes up or down without a speed
	tay
	beq @level
	HOLD HOLD_ACROSS | HOLD_DOWN
	NEXT_OBJECT
@level:	HOLD HOLD_ACROSS
	NEXT_OBJECT
@first:	inc e_state
	HOLD HOLD_ACROSS
	NEXT_OBJECT
@hits:	NEW_HERE
	EFFECT EFFECT_STOP
	OBJECT_VANISHES
