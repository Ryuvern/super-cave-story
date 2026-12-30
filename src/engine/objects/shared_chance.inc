; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Words for a type that asks the generator in each step whether something begins: "now and then his eyes are shut".
.if .not .definedmacro(RANDOM_IS)
; INVERSE_OF: the inverse of an odd number among the numbers of 16 bits, by doubling the correct bits: 3, then 6, 12, 24
.define INVERSE_6(n)	((n) * (2 - (n) * (n)) & $FFFF)
.define INVERSE_12(n)	(INVERSE_6 {n} * ((2 - (n) * INVERSE_6 {n}) & $FFFF) & $FFFF)
.define INVERSE_OF(n)	(INVERSE_12 {n} * ((2 - (n) * INVERSE_12 {n}) & $FFFF) & $FFFF)

; RANDOM_IS: draws random(0, number - 1) of the original and goes to `yes` when it is `value`, with a short branch; else on here. CHANCE of
; shared_people.inc does the same for a few numbers. A multiplication by the inverse says whether a number is a multiple of `number`, so no division
; is needed.
; In:      number = any odd number below 256, value below it.
; Changes: A, X, Y, t_1.
; Cost:    some 35 cycles less than random_below and a test, counted: the way there and back and the division.
.macro RANDOM_IS number, value, yes
	.assert (number) & 1 .and (number) < 256 .and (value) < (number), error, "RANDOM_IS: an odd number below 256"
	lda #$43FD			; seed = seed * 214013 + 2531011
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
	.if value
	sec
	sbc #value
	.endif
	ldx #INVERSE_OF {number}
	stx FACTOR_1
	sta FACTOR_2
	nop				; 5 cycles until the product is there
	lda #(32767 - (value)) / (number)
	cmp PRODUCT
	bcs yes
.endmacro
.endif
