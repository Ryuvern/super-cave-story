; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Words of the butes that fly (309, and 353 with a sword). They fly by speeds of their own, which no wall stops: at a wall they turn them round.
; Both keep the original's own steps (shared_between.inc): each landing makes them a little faster, and that is the original's, too.
; bute_xspeed, bute_yspeed = their speeds; bute_rest_x, bute_rest_y = what is left of the last step in each direction.
.if .not .definedmacro(BUTE_MORE)
	OWN_FIELDS
	OWN "bute_xspeed", 2
	OWN "bute_yspeed", 2
	OWN "bute_rest_x", 2
	OWN "bute_rest_y", 2
BUTE_PULL	= POS($10)
BUTE_FASTEST	= POS($5FF)
BUTE_WALLS	= TOUCH_FLOOR | TOUCH_LEFT | TOUCH_RIGHT | TOUCH_UP

; BUTE_MORE, BUTE_LESS: a speed is pulled towards more or less, up to the fastest.
; Out:     A = the new speed, not stored. It goes on at `known`, or on the next line when it had to be held at the fastest.
; Changes: A.
.macro BUTE_MORE speed, known
	lda speed
	clc
	adc #BUTE_PULL
	cmp #BUTE_FASTEST + 1
	bmi known
	lda #BUTE_FASTEST
.endmacro
.macro BUTE_LESS speed, known
	lda speed
	sec
	sbc #BUTE_PULL
	cmp #.loword(-BUTE_FASTEST)
	bpl known
	lda #.loword(-BUTE_FASTEST)
.endmacro

; BUTE_TURNS_X, BUTE_TURNS_Y: what the walls that it touches do to a speed, one after the other: between two walls it is turned round twice.
; In:      A = the new speed.
; Out:     A = the speed after the walls.
; Changes: A, X.
.macro BUTE_TURNS_X
	.local @right, @known
	cmp #0
	bpl @right
	bit e_touch			; TOUCH_LEFT
	bvc @known
	eor #$FFFF
	inc a
@right:	tax
	lda e_touch
	lsr a				; TOUCH_RIGHT
	txa
	bcc @known
	eor #$FFFF
	inc a
@known:
.endmacro
.macro BUTE_TURNS_Y
	.local @down, @known
	cmp #0
	bpl @down
	tax
	lda e_touch
	and #TOUCH_UP
	cmp #TOUCH_UP
	txa
	bcc @known
	eor #$FFFF
	inc a
@down:	bit e_touch			; TOUCH_FLOOR
	bpl @known
	eor #$FFFF
	inc a
@known:
.endmacro
.endif
