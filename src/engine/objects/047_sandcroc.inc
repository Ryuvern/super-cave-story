; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 47
; NAME sandcroc
; BANK 2
; Crocodile of the sand (type 47), in the Sand Zone and in its Deserted House: it follows him under the sand, unseen, and bites when he stands above it.
; The original's 0x42F3F0.
; States: 0 new, 1 follows, 2 comes up and bites, 3 stays until it is hit, 4 sinks, 5 waits for 100 steps, and then all begins anew.
; e_ymark = its height in the sand, e_timer = steps of the state.
CROC_FOLLOWS	= SPEED($400)
CROC_PASSES	= POS($400)		; to the right it never gets past him
CROC_BITES_X	= POS($1000)
CROC_BITES_Y	= POS($1000)
CROC_SINKS	= SPEED($200)
CROC_OPENS	= TIME(3)
CROC_DOWN	= TIME(32)
CROC_WAITS	= TIME(100)
CROC_HURTS	= 10
CROC_LEANS	= 32			; frames
CROC_LEANING	= STEPS <> 50		; not in the comparison build: its x between routine and walls stays the original's

; Most of the time it stands at a wall between him and it. Pushing into that in each step takes the walls 460 cycles, and the wall puts it back to
; the same place: so it leans there, and only pushes again after CROC_LEANS frames, should the wall be gone. Above 0: at its right, below: at its left
OWN_FIELDS
OWN "croc_leans", 2

	ROUTINE sandcroc
	lda e_state
	dec a
	beq @follows
	jmp @other
@follows:
	lda p_x + 1
	sec
	sbc e_x + 1
	bmi @on_left
	cmp #CROC_BITES_X / 256 + 1
	bcc @near
@right:
	.if CROC_LEANING
	lda e_croc_leans
	bmi @right_free
	bne @leans_right
	lda e_touch
	lsr a				; TOUCH_RIGHT
	bcs @wall_right
	.endif
@goes_right:
	lda e_x
	clc
	adc #CROC_FOLLOWS
	sta e_x
	bcc @on
	inc e_x + 2
@on:	NEXT_OBJECT
@on_left:
	cmp #.loword(-(CROC_BITES_X / 256 + 1))
	bcs @near
@left:
	.if CROC_LEANING
	lda e_croc_leans
	bmi @leans_left
	bne @left_free
	bit e_touch			; TOUCH_LEFT
	bvs @wall_left
	.endif
@goes_left:
	lda e_x
	sec
	sbc #CROC_FOLLOWS
	sta e_x
	bcs @on
	dec e_x + 2
	NEXT_OBJECT

	.if CROC_LEANING
@leans_right:
	dec a
	sta e_croc_leans
	NEXT_OBJECT
@leans_left:
	inc a
	sta e_croc_leans
	NEXT_OBJECT
@wall_right:
	lda #CROC_LEANS
	sta e_croc_leans
	NEXT_OBJECT
@wall_left:
	lda #.loword(-CROC_LEANS)
	sta e_croc_leans
	NEXT_OBJECT
@right_free:
	stz e_croc_leans
	bra @goes_right
@left_free:
	stz e_croc_leans
	bra @goes_left
	.endif

@near:	lda p_x				; so near that 16 bits hold the way to him
	sec
	sbc e_x
	sta o_1
	clc
	adc #CROC_BITES_X - 1
	cmp #2 * CROC_BITES_X - 1
	bcs @moves
	lda p_y
	sec
	sbc e_y
	tax
	lda p_y + 2
	sbc e_y + 2
	bne @moves
	dex
	cpx #CROC_BITES_Y - 1
	bcs @moves
	inc e_state			; he stands above it
	stz e_timer
	SOUND SOUND_JAWS
@moves:	lda o_1				; it still moves in this step
	bmi @he_is_to_left
	cmp #CROC_PASSES
	bcc @stays_there
	jmp @right
@he_is_to_left:
	jmp @left
@stays_there:
	NEXT_OBJECT

; A = e_state - 1
@other:	bpl :+
	jmp @first
:	dec a
	bne @open
	unless_tick @end		; it comes up: four pictures
	lda e_animtimer
	inc a
	cmp #CROC_OPENS + 1
	bcc @same
	stz e_animtimer
	inc e_frame
	PICTURE_CHANGED
	lda e_frame
	dec a
	beq @seen
	cmp #3 - 1
	bcc @end
	beq @hurts
	lda #BIT_SHOOTABLE
	tsb e_bits
	inc e_state
	stz e_timer
	NEXT_OBJECT
@hurts:	lda #CROC_HURTS
	sta e_damage
	NEXT_OBJECT
@seen:	SHOW
	NEXT_OBJECT
@same:	sta e_animtimer
@end:	NEXT_OBJECT

@open:	dec a
	bne @closed
	lda #BIT_SOFT
	tsb e_bits
	stz e_damage
	lda e_shaking
	beq @end
	inc e_state			; it was hit
	stz e_timer
	HOLD HOLD_DOWN
	NEXT_OBJECT

; 4: it sinks through the floor for 32 steps
@closed:
	dec a
	bne @waits
	lda e_timer			; it sinks through the floor
	bne :+
	BITS_ON BIT_NO_WALLS
:	lda e_y
	clc
	adc #CROC_SINKS
	sta e_y
	bcc :+
	inc e_y + 2
:	unless_tick @end
	lda e_timer
	inc a
	sta e_timer
	cmp #CROC_DOWN
	bne @end
	lda #BIT_SOFT | BIT_SHOOTABLE
	trb e_bits
	inc e_state
	stz e_timer
	HOLD 0
	NEXT_OBJECT

@waits:	dec a
	bne @still
	lda e_timer
	cmp #CROC_WAITS
	bcs @again
	unless_tick @still
	inc e_timer
@still:	NEXT_OBJECT
; Back up into the sand where it began
@again:	lda e_ymark
	sta e_y
	lda e_ymark + 2
	sta e_y + 2
	stz e_state
	stz e_frame
	PICTURE_CHANGED
	HIDE				; the picture 0 is empty
	NEXT_OBJECT

; New, or once more: nobody sees it, and nothing hits it
@first:	inc e_state
	stz e_timer
	stz e_frame
	PICTURE_CHANGED
	lda e_y
	sta e_ymark
	lda e_y + 2
	sta e_ymark + 2
	BITS_OFF BIT_SHOOTABLE | BIT_STOPS_SHOTS | BIT_SOFT | BIT_NO_WALLS
	stz e_croc_leans
	HIDE
	jmp @follows
