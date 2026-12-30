; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 26
; NAME bat_circle
; BANK 1
; The bat of Grasstown (type 26) that circles around the place where it began; when the player is below it, it drops down to the floor and
; then rests from that for 120 steps. The original's 0x42B5E0. States: 0 new, 1 it circles, 3 it dives.
; e_xmark, e_ymark = the middle of its circle, e_timer2 = steps until it may dive again. Pictures 2 to 4 are the original's 0 to 2, 5 its 3.
; BETWEEN x=circle_rest_x y=circle_rest_y
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc):
; so a circle that begins small grows as the original's does.
.include "shared_long.inc"
.include "shared_between.inc"
.include "shared_hover.inc"
.include "shared_wall.inc"
OWN_FIELDS
OWN "circle_held", 2		; e_own, for WALL_HOLDS
OWN "circle_rest_x", 2
OWN "circle_rest_y", 2
CIRCLE_FASTEST	= POS($200)
CIRCLE_PULL	= POS($10)
CIRCLE_BEGINS	= POS($200)
CIRCLE_WIDE	= POS($1000)
CIRCLE_RESTS	= TIME(120)
CIRCLE_DIVES_X	= POS($1000)
CIRCLE_DIVES_Y	= POS($C000)
CIRCLE_FALL	= POS($40)
CIRCLE_FALLS	= POS($5FF)
CIRCLE_PICTURE	= TIME(2)
CIRCLE_FIRST	= 2
CIRCLE_LAST	= 4
CIRCLE_DIVING	= 5

; Around its place in both directions
.macro CIRCLES pull
	HOVER e_x, e_xspeed, e_xmark, pull, CIRCLE_FASTEST
	HOVER e_y, e_yspeed, e_ymark, pull, CIRCLE_FASTEST
.endmacro
; A place = pos + A, which has a sign. Changes A
.macro CIRCLE_MARK mark, pos
	.local @back, @done
	cmp #0
	bmi @back
	clc
	adc pos
	sta mark
	lda pos + 2
	adc #0
	bra @done
@back:	clc
	adc pos
	sta mark
	lda pos + 2
	adc #$FFFF
@done:	sta mark + 2
.endmacro

	ROUTINE bat_circle
	FLIES_BEGINS e_circle_rest_x, e_circle_rest_y
	lda e_state
	dec a
	bne @to_other
; 1: it circles, looks at him, and asks whether he is below it, less than 8 pixels to a side
@circles:
	lda e_x + 1			; how far it is to his right, from the second byte on
	sec
	sbc p_x + 1
	bmi @right
	beq @same_x
@left:	ldx e_dir
	dex				; DIR_LEFT
	bne @turns_left
@looks_left:
	cmp #.loword(CIRCLE_DIVES_X / 256)
	bcc @above
	beq @edge_left
@goes_on:
	jmp @tick
@right:	ldx e_dir
	bne @turns_right
@looks_right:
	cmp #.loword(-(CIRCLE_DIVES_X / 256))
	bcc @goes_on
	bne @above
	sep #$20			; just at the distance: the lowest bytes decide
	.a8
	lda p_x
	cmp e_x
	rep #$20
	.a16
	bcs @goes_on
	bra @above
@edge_left:
	sep #$20
	.a8
	lda e_x
	cmp p_x
	rep #$20
	.a16
	bcs @goes_on
@above:	ldx e_timer2			; he is below or above it
	bne @goes_on
	jmp @near
@to_other:
	jmp @other
@turns_left:
	ldx #DIR_LEFT
	stx e_dir
	PICTURE_CHANGED
	bra @looks_left
@turns_right:
	stz e_dir			; DIR_RIGHT
	PICTURE_CHANGED
	bra @looks_right
@same_x:				; the same half pixel
	sep #$20
	.a8
	lda p_x
	cmp e_x
	rep #$20
	.a16
	lda #0
	bcc @left
	dec a
	bra @right

@tick:	CIRCLES CIRCLE_PULL
	lda e_timer2
	beq :+
	dec e_timer2
:	lda e_animtimer			; three pictures, two steps each
	inc a
	cmp #CIRCLE_PICTURE
	bcc @same
	lda e_frame
	inc a
	cmp #CIRCLE_LAST + 1
	bcc :+
	lda #CIRCLE_FIRST
:	sta e_frame
	PICTURE_IS_A
	lda #0
@same:	sta e_animtimer
@end:	BETWEEN_ENDS e_circle_rest_x, e_circle_rest_y
@diving:				; walls and floor count: tested in the original's step
	FLIES_ENDS e_circle_rest_x, e_circle_rest_y, FREE

; He is near enough across, and it may dive again
@near:	lda e_y				; is he below it, by less than 96 pixels?
	cmp p_y
	lda e_y + 2
	sbc p_y + 2
	jpl @goes_on
	lda p_y
	sec
	sbc e_y
	tax
	lda p_y + 2
	sbc e_y + 2
	jne @goes_on
	cpx #CIRCLE_DIVES_Y
	jcs @goes_on
	lda e_x				; it dives: once more a pull across, then half of that speed
	cmp e_xmark
	lda e_x + 2
	sbc e_xmark + 2
	bmi @pulled_on
	bne @pulled_back
	lda e_x
	cmp e_xmark
	beq @pulled
@pulled_back:
	PUSH e_xspeed, -CIRCLE_PULL, CIRCLE_FASTEST
	bra @pulled
@pulled_on:
	PUSH e_xspeed, CIRCLE_PULL, CIRCLE_FASTEST
@pulled:
	lda e_xspeed			; rounded towards 0
	bpl @halves_it
	inc a
@halves_it:
	cmp #$8000
	ror a
	sta e_xspeed
	stz e_yspeed
	lda #3
	sta e_state
	lda #CIRCLE_DIVING
	sta e_frame
	PICTURE_CHANGED
	BITS_OFF BIT_NO_WALLS		; only now walls stop it
	lda e_xspeed
	bne :+
	HOLD HOLD_DOWN			; straight down
:	MOVE_X
	jmp @diving

; A = e_state - 1: 2 is its dive, everything else its first step
@other:	cmp #2
	jne @begins
	lda e_touch			; it dives
	ora e_own
	bne @touches
@dives:	lda e_yspeed
	clc
	adc #CIRCLE_FALL
	cmp #CIRCLE_FALLS + 1
	bcc :+
	lda #CIRCLE_FALLS
	clc
:	sta e_yspeed
	adc e_y
	sta e_y
	bcc :+
	inc e_y + 2
:	MOVE_X
	jmp @diving
; N = the floor: only e_touch has it, e_own holds no more than walls
@touches:
	bmi @lands
	WALL_HOLDS
	bra @dives
; On the floor: the speed across that was halved for the dive comes back, and it circles again, without walls
@lands:	stz e_yspeed
	asl e_xspeed
	lda #CIRCLE_RESTS
	sta e_timer2
	lda #1
	sta e_state
	BITS_ON BIT_NO_WALLS
	stz e_own
	HOLD_ON HOLD_ACROSS		; no wall stops it any more
	lda #CIRCLE_FIRST
	sta e_frame
	PICTURE_CHANGED
	lda e_animtimer
	inc a
	cmp #CIRCLE_PICTURE
	bcc :+
	lda #0
:	sta e_animtimer
@flies:	MOVE_X
	jmp @end

@begins:				; for each way a speed of its own, and the place that fits to it: a quarter of a turn further
	jsr random_next
	and #$FF
	pha
	ldx #CIRCLE_BEGINS
	stx w_1
	jsr cosine_times
	sta e_xspeed
	lda #CIRCLE_WIDE
	sta w_1
	pla
	clc
	adc #$40
	jsr cosine_times
	CIRCLE_MARK e_xmark, e_x
	jsr random_next
	and #$FF
	pha
	ldx #CIRCLE_BEGINS
	stx w_1
	jsr sine_times
	sta e_yspeed
	lda #CIRCLE_WIDE
	sta w_1
	pla
	clc
	adc #$40
	jsr sine_times
	CIRCLE_MARK e_ymark, e_y
	HOLD HOLD_ACROSS | HOLD_DOWN	; it moves all the time
	lda e_frame
	cmp #CIRCLE_FIRST
	bcs :+
	lda #CIRCLE_FIRST
	sta e_frame
	PICTURE_CHANGED
:	stz e_timer2
	lda #1
	sta e_state
	jmp @circles
