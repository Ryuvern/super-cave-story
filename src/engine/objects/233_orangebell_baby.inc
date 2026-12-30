; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 233
; NAME orangebell_baby
; BANK 4
; BETWEEN x=baby_rest_x y=baby_rest_y
; Orangebell's young (type 233), eight for each of the two in the Plantation: it circles its mother (232) and drops on Quote when he is below it.
; The original's 0x4539B0.
; States: 0 its first step, 1 circles, 3 drops until it meets the floor.
; e_timer2 = steps since its last fall, e_xmark and e_ymark = where its mother is, or was when she went. baby_height = how far above or below her it
; circles, whole pixels.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_between.inc"
OWN_FIELDS
OWN "baby_height", 4
OWN "baby_rest_x", 2
OWN "baby_rest_y", 2
BABY_STARTS	= POS($200)
BABY_FASTEST	= POS($400)
BABY_PULL_ACROSS = POS(8)
BABY_PULL	= POS($20)		; up and down
BABY_FALL	= POS($40)
BABY_FALLS	= POS($5FF)
BABY_RESTS	= TIME(120)
BABY_SEES_X	= POS($1000)
BABY_SEES_DOWN	= POS($16000)
BABY_WAY	= BABY_SEES_X / 256
BABY_HIGHEST	= 32			; pixels
MOTHER_MORE_X	= r_own			; bell_babies_x and bell_babies_y of 232_orangebell.inc
MOTHER_MORE_Y	= r_own_2

; Her place, X = her record. At 60 steps she shows a place between two of her steps, and the original's babies circle around her step's, before a wall pushes her
.macro BABY_MOTHERS mark, place, more
	.local @back, @done
	.if STEPS = 50
	lda f:RECORDS + place,x
	sta mark
	lda f:RECORDS + place + 2,x
	.else
	lda f:RECORDS + more,x
	bmi @back
	clc
	adc f:RECORDS + place,x
	sta mark
	lda f:RECORDS + place + 2,x
	adc #0
	bra @done
@back:	clc
	adc f:RECORDS + place,x
	sta mark
	lda f:RECORDS + place + 2,x
	adc #$FFFF
@done:
	.endif
	sta mark + 2
.endmacro

; Its step in the air, around e_xmark and e_ymark. The limit is asked for only on the side that the pull goes to. to_near: BABY_LOOKS, which comes back to go
.macro BABY_FLIES go, to_near
	.local @look, @tired, @same_x, @left, @right, @x_same, @x_back, @x_on, @y, @same_y, @up, @down, @x_clear, @y_clear, @y_same, @y_back, @y_on, @done, @turns, @near
	ldx e_parent
	lda f:RECORDS + r_type,x
	cmp #TYPE_ORANGEBELL
	bne @look			; she is gone: it stays around the last place where it saw her
	BABY_MOTHERS e_xmark, r_x, MOTHER_MORE_X
	BABY_MOTHERS e_ymark, r_y, MOTHER_MORE_Y
	lda f:RECORDS + r_dir,x
	cmp e_dir
	bne @turns
@look:	lda e_timer2
	cmp #BABY_RESTS
	bcc @tired			; so C = 1
	lda p_x + 1			; is he below, 8 pixels to each side? Here with a little to spare
	sbc e_x + 1
	adc #BABY_WAY
	cmp #2 * BABY_WAY + 2
	bcc @near
go:	lda e_xmark + 1
	cmp e_x + 1
	beq @same_x
	bmi @left
@right:	lda e_xspeed
	clc
	adc #BABY_PULL_ACROSS
	bmi @x_back
	cmp #BABY_FASTEST + 1
	bcc @x_on
	lda #BABY_FASTEST
	clc
@x_on:	sta e_xspeed
	adc e_x
	sta e_x
	bcc @y
	inc e_x + 2
	bra @y
@turns:	sta e_dir
	PICTURE_CHANGED
	bra @look
@tired:
	inc a
	sta e_timer2
	bra go
@near:	jmp to_near
@same_x:
	sep #$20
	.a8
	lda e_xmark
	cmp e_x
	rep #$20
	.a16
	beq @x_same
	bcs @right
@left:	lda e_xspeed
	sec
	sbc #BABY_PULL_ACROSS
	bpl @x_clear
	cmp #.loword(-BABY_FASTEST)
	bcs @x_back
	lda #.loword(-BABY_FASTEST)
@x_back:
	sta e_xspeed
	clc
	adc e_x
	sta e_x
	bcs @y
	dec e_x + 2
	bra @y
@x_same:
	lda e_xspeed
	bmi @x_back
@x_clear:
	clc
	bra @x_on

@y:	lda e_ymark + 1
	clc
	adc e_baby_height + 1
	cmp e_y + 1
	beq @same_y
	bmi @up
@down:	lda e_yspeed
	clc
	adc #BABY_PULL
	bmi @y_back
	cmp #BABY_FASTEST + 1
	bcc @y_on
	lda #BABY_FASTEST
	clc
@y_on:	sta e_yspeed
	adc e_y
	sta e_y
	bcc @done
	inc e_y + 2
	bra @done
@same_y:
	sep #$20
	.a8
	lda e_ymark
	cmp e_y
	rep #$20
	.a16
	beq @y_same
	bcs @down
@up:	lda e_yspeed
	sec
	sbc #BABY_PULL
	bpl @y_clear
	cmp #.loword(-BABY_FASTEST)
	bcs @y_back
	lda #.loword(-BABY_FASTEST)
@y_back:
	sta e_yspeed
	clc
	adc e_y
	sta e_y
	bcs @done
	dec e_y + 2
	bra @done
@y_same:
	lda e_yspeed
	bmi @y_back
@y_clear:
	clc
	bra @y_on
@done:
.endmacro

; Is he below? Exactly
.macro BABY_LOOKS go
	.local @no
	WITHIN e_x, p_x, BABY_SEES_X, @no
	lda e_y + 1
	sec
	sbc p_y + 1
	WITHIN_2 e_y, p_y, BABY_SEES_DOWN, 0, @no
	jmp baby_drops
@no:	jmp go
.endmacro

	ROUTINE orangebell_baby
	FLIES_BEGINS e_baby_rest_x, e_baby_rest_y
	lda e_state
	dec a
	beq baby_flies
	jmp baby_others
baby_flies:
	BABY_FLIES @on, @looks
	lda e_animtimer			; three pictures, two steps each
	bne @picture
	inc a
	sta e_animtimer
	jmp baby_ends
@picture:
	stz e_animtimer
	lda e_frame
	inc a
	cmp #3
	bcc :+
	lda #0
:	sta e_frame
	PICTURE_IS_A
	jmp baby_ends
@looks:	BABY_LOOKS @on
baby_ends:
	BETWEEN_ENDS e_baby_rest_x, e_baby_rest_y
baby_falls:				; the floor counts: tested in the original's step
	FLIES_ENDS e_baby_rest_x, e_baby_rest_y, FREE

baby_others:
	inc a
	bne @drops
	jmp @first
; State 3
@drops:
	lda e_yspeed			; it drops until it meets the floor
	clc
	adc #BABY_FALL
	cmp #BABY_FALLS + 1
	bmi :+
	lda #BABY_FALLS
:	bit e_touch
	bmi @lands
	sta e_yspeed
	MOVE_BY_A e_y
	MOVE_X
	jmp baby_falls
@lands:	stz e_yspeed
	asl e_xspeed
	stz e_timer2
	lda #1
	sta e_state
	BITS_ON BIT_NO_WALLS
	stz e_frame
	PICTURE_CHANGED
	MOVE_X
	lda e_animtimer
	eor #1
	sta e_animtimer
	jmp baby_ends

; State 0
@first:	inc e_state			; two angles: its speed down has nothing to do with the one across
	jsr random_next
	ldx #BABY_STARTS
	stx w_1
	jsr cosine_times
	sta e_xspeed
	jsr random_next
	jsr sine_times
	sta e_yspeed
	lda #BABY_RESTS
	sta e_timer2
	lda #2 * BABY_HIGHEST + 1
	jsr random_below
	sec
	sbc #BABY_HIGHEST
	xba				; * 512: no more than 15 bits and a sign
	and #$FF00
	asl a
	sta e_baby_height
	stz e_baby_height + 2
	asl a				; its sign
	bcc :+
	dec e_baby_height + 2
:	HOLD HOLD_ACROSS | HOLD_DOWN
	jmp baby_flies

; It is above him: it lets go. It is pulled once more, then a quarter of its speed across is left
baby_drops:
	lda e_xmark
	cmp e_x
	bne @beside
	lda e_xmark + 2
	cmp e_x + 2
	beq @quarter
	lda e_xmark
@beside:
	cmp e_x				; C = 0: she is on its left
	lda e_xmark + 2
	sbc e_x + 2
	bmi @left
	lda e_xspeed
	clc
	adc #BABY_PULL_ACROSS
	cmp #BABY_FASTEST + 1
	bmi @speed
	lda #BABY_FASTEST
	bra @speed
@left:	lda e_xspeed
	sec
	sbc #BABY_PULL_ACROSS
	cmp #.loword(-BABY_FASTEST)
	bpl @speed
	lda #.loword(-BABY_FASTEST)
@speed:	sta e_xspeed
@quarter:
	lda e_xspeed
	bpl :+
	clc
	adc #3				; rounded towards 0
:	cmp #$8000
	ror a
	cmp #$8000
	ror a
	sta e_xspeed
	stz e_yspeed
	lda #3
	sta e_state
	sta e_frame
	PICTURE_CHANGED
	BITS_OFF BIT_NO_WALLS
	MOVE_X
	jmp baby_falls
