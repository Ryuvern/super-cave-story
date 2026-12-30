; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 46
; NAME trigger
; BANK 0
; SPRITES 0
; Trigger (type 46): a box that nobody sees, in many rooms where a scene begins when Quote comes by. It runs along its line to Quote, across
; (direction left) or up and down (every other direction), and starts its script when it touches him.
; The original's 0x42F320. It changes its place by hand; the walls push it out again.
TRIGGER_STEP	= SPEED($5FF)

	ROUTINE trigger
	lda e_bits
	bit #BIT_TOUCH_EVENT
	beq @first
@runs:	lda e_dir
	dec a				; DIR_LEFT
	bne @down
	lda e_x + 1
	cmp p_x + 1
	beq @same_x
	bmi @to_right
@to_left:
	lda e_x
	sec
	sbc #TRIGGER_STEP
	sta e_x
	bcs :+
	dec e_x + 2
:	NEXT_OBJECT
@same_x:				; the same half pixel: the lowest bytes
	lda e_x
	cmp p_x
	bcs @to_left
@to_right:
	lda e_x
	clc
	adc #TRIGGER_STEP
	sta e_x
	bcc :+
	inc e_x + 2
:	NEXT_OBJECT
; Its first step: from now on it can start its script
@first:	ora #BIT_TOUCH_EVENT
	sta e_bits
	bra @runs

@same_y:
	lda e_y
	cmp p_y
	bcs @upwards
	bra @downwards
; The same for its other line, up and down
@down:	lda e_y + 1
	cmp p_y + 1
	beq @same_y
	bmi @downwards
@upwards:
	lda e_y
	sec
	sbc #TRIGGER_STEP
	sta e_y
	bcs :+
	dec e_y + 2
:	NEXT_OBJECT
@downwards:
	lda e_y
	clc
	adc #TRIGGER_STEP
	sta e_y
	bcc :+
	inc e_y + 2
:	NEXT_OBJECT
