; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Words for things that ask the generator in each step (the fans, 219, 359), and for the dust of heavy things that come down or run against a wall
; (107, 109, 114, 149, 157, 184, 190).
.if .not .definedmacro(DRAW_15)

; DRAW_15: A = the generator's next 15 bits, as random_next gives them, in line, so without the cycles of the call.
; Changes: A, X, Y, t_1.
.macro DRAW_15
	lda #$43FD			; seed = seed * 214013 + 2531011, as in random.s
	sta FACTOR_1
	lda seed
	sta FACTOR_2
	asl a
	sta t_1
	lda seed + 2
	adc #0
	tay
	lda PRODUCT
	ldx PRODUCT + 2
	sty FACTOR_2
	clc
	adc #.loword(2531011)
	tay
	txa
	adc #.hiword(2531011)
	clc
	adc PRODUCT
	clc
	adc t_1
	clc
	adc seed
	sta seed + 2
	sty seed
	and #$7FFF
.endmacro

; IF_WITHIN: WITHIN (engine.inc) the other way round: goes to `yes`, a short branch, while |pos - player| < distance, and goes on here otherwise. As
; fast. Changes A.
.macro IF_WITHIN pos, player, distance, yes
	.local @below, @no
	lda pos + 1
	sec
	sbc player + 1
	bmi @below
	cmp #.loword((distance) / 256)
	bcc yes
	bne @no
	sep #$20
	.a8
	lda pos
	cmp player
	rep #$20
	.a16
	bcc yes
	bra @no
@below:	cmp #.loword(-((distance) / 256))
	bcc @no
	bne yes
	sep #$20
	.a8
	lda player
	cmp pos
	rep #$20
	.a16
	bcc yes
@no:
.endmacro

; IS_MULTIPLE: is A a multiple of `number`? If not, on at `no`, with a short branch. The product with the inverse is small only for multiples, so no
; division is needed.
; In:      A = 0 to 32767, as DRAW_15 gives it; it may have been made up to `number` smaller before. `inverse` = 1 / number modulo 65536, which the
;          assembler checks.
; Changes: A.
; Cost:    25 cycles when it is one, counted.
.macro IS_MULTIPLE number, inverse, no
	.assert ((number) * (inverse)) & $FFFF = 1, error, "IS_MULTIPLE: the inverse is wrong"
	sta FACTOR_1
	lda #inverse
	sta FACTOR_2
	nop
	lda #32767 / (number)
	cmp PRODUCT
	bcc no
.endmacro

; NEW_SPREAD: new = pos + random(-most, most) whole pixels; it draws one number. most up to 160.
; Changes: A, X, Y, t_1 to t_3.
.macro NEW_SPREAD new, pos, most
	ldx #.loword(-(most))
	ldy #most
	jsr random_between
	asl a				; half pixels: they begin at the second byte
	tay
	xba
	and #$00FF
	cpy #$8000
	bcc :+
	ora #$FF00
:	tax
	tya
	xba
	and #$FF00
	clc
	adc pos
	sta new
	txa
	adc pos + 2
	sta new + 2
.endmacro

; DUST_SPEEDS: new_yspeed, new_xspeed = the speeds of a cloud of dust: up to $600 upwards, up to $155 to a side. The cloud draws speeds of its own
; in its first step, so nobody sees these; but the original draws them, and the next number of the generator hangs on it.
; Changes: A, X, Y, t_1 to t_3.
.macro DUST_SPEEDS
	ldx #.loword(-$600)
	ldy #0
	jsr random_between
	sta new_yspeed
	ldx #.loword(-$155)
	ldy #$155
	jsr random_between
	sta new_xspeed
.endmacro

; DUST count ... DUST_ENDS: `count` times what stands between the two, which gives new_x, new_y, new_xspeed and new_yspeed; then a cloud (type 4) is
; made. Only once under each global label, for @cloud.
; Changes: A, X, Y, t_*, o_1.
.macro DUST count
	lda #count
	sta o_1
	stz new_parent
	lda #DIR_LEFT
	sta new_dir
@cloud:
.endmacro
.macro DUST_ENDS
	MAKE TYPE_CLOUD
	dec o_1
	bne @cloud
.endmacro
.endif
