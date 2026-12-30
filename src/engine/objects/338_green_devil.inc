; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 338
; NAME green_devil
; BANK 7
; SPRITES 468
; Green devil (type 338): it flies across the Seal Chamber of Ballos (room 87), up and down around the height where it was made (by 339), and is gone
; outside. The original's 0x469800. States: 0 new, 1 it flies. e_ymark = that height.
DEVIL_SPEEDS	= ACCEL($20)
DEVIL_FASTEST	= SPEED($400)
DEVIL_PULL	= ACCEL($80)
DEVIL_FLAPS	= TIME(3)

; It swings without a limit: a start of n * $100 with a pull of $80 comes back just to its height after 4 n steps, and so goes on for ever. At 60
; steps each start has its own pull, so that it comes back just as well, as high as the original and after the same time to a frame:
; devil_more is what the pull has more than DEVIL_PULL.
OWN_FIELDS

.include "shared_outside.inc"

; A = its speed, to which DEVIL_PULL was added (DEVIL_MORE) or from which it was taken (DEVIL_LESS): the same with what its own pull has more. N is that of
; the speed then, also at 50 steps, where there is nothing to do
.if STEPS = 50
.macro DEVIL_MORE
.endmacro
.macro DEVIL_LESS
.endmacro
.else
	OWN "devil_more", 2
.macro DEVIL_MORE
	clc
	adc e_devil_more
.endmacro
.macro DEVIL_LESS
	sec
	sbc e_devil_more
.endmacro
.endif

	ROUTINE green_devil
	lda e_state
	cmp #1
	beq @on_38
	jmp @others
@on_38:
@flies:	unless_tick @on			; two pictures, three steps each
	lda e_animtimer
	inc a
	cmp #DEVIL_FLAPS
	bcc @flap_shown
	lda e_frame
	eor #1
	sta e_frame
	PICTURE_CHANGED
	lda #0
@flap_shown:
	sta e_animtimer
@on:	IF_OUTSIDE e_x, map_right, @to_gone
	IF_OUTSIDE e_y, map_bottom, @gone
	lda e_y + 1			; the second bytes decide, except within half a pixel
	cmp e_ymark + 1
	beq @same
	bpl @below
@above:	lda e_yspeed
	clc
	adc #DEVIL_PULL
	DEVIL_MORE
@pulled:
	sta e_yspeed			; the flags are still those of the speed
	bmi @up
	clc
	adc e_y
	sta e_y
	bcc @across
	inc e_y + 2
	bra @across
@up:	clc
	adc e_y
	sta e_y
	bcs @across
	dec e_y + 2
@across:
	lda e_dir
	dec a
	bne @right
	lda e_xspeed
	cmp #.loword(-DEVIL_FASTEST)
	beq @goes_left
	sec
	sbc #DEVIL_SPEEDS
	cmp #.loword(-DEVIL_FASTEST)
	bpl :+
	lda #.loword(-DEVIL_FASTEST)
:	sta e_xspeed
@goes_left:
	clc				; it never moves to the right here
	adc e_x
	sta e_x
	bcs :+
	dec e_x + 2
:	NEXT_OBJECT
@to_others:
	jmp @others
@to_gone:
	jmp @gone
; Within half a pixel of that height: the lowest bytes decide
@same:	sep #$20
	.a8
	lda e_y
	cmp e_ymark
	rep #$20
	.a16
	bcc @above
@below:	lda e_yspeed
	sec
	sbc #DEVIL_PULL
	DEVIL_LESS
	bra @pulled
@gone:	OBJECT_VANISHES
; The same to the right
@right:	lda e_xspeed
	cmp #DEVIL_FASTEST
	beq @goes_right
	clc
	adc #DEVIL_SPEEDS
	cmp #DEVIL_FASTEST + 1
	bmi :+
	lda #DEVIL_FASTEST
:	sta e_xspeed
@goes_right:
	clc				; it never moves to the left here
	adc e_x
	sta e_x
	bcc :+
	inc e_x + 2
:	NEXT_OBJECT

; State 0: its height, and by chance how fast it swings; any other state only moves
@others:
	cmp #0
	bne @stays
	inc e_state
	lda #3
	sta e_damage
	lda e_y
	sta e_ymark
	lda e_y + 2
	sta e_ymark + 2
	BITS_ON BIT_SHOOTABLE
	HOLD HOLD_ACROSS | HOLD_DOWN
	lda #21				; random(-10, 10), the original's draw
	jsr random_below
	.if STEPS = 50
	sec
	sbc #10
	xba				; * $100
	and #$FF00
	.else
	asl a
	tax
	lda f:@pulls,x
	sta e_devil_more
	lda f:@starts,x
	.endif
	sta e_yspeed
	jmp @flies
@stays:	MOVE_X
	MOVE_Y
	NEXT_OBJECT
.if STEPS <> 50
@starts:				; for -10 to 10
	.word .loword(-2160), .loword(-1914), .loword(-1716), .loword(-1513), .loword(-1305), .loword(-1104), .loword(-860), .loword(-645), .loword(-445), .loword(-235)
	.word 0, 205, 410, 658, 855, 1068, 1276, 1479, 1729, 1935, 2136
@pulls:				; and what their pull has more
	.word 1, .loword(-2), .loword(-1), 0, 1, 3, .loword(-3), .loword(-3), 0, 5
	.word 0, .loword(-7), .loword(-7), 5, 1, 0, .loword(-1), .loword(-2), 2, 1, 0
.endif
