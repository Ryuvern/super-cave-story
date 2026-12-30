; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Damage and experience that rise from an object (0x425BF0, 0x426360). 16 places of 16 bytes in the block of the shots, NUMBER_SIZE apart
;
; SA-1, A and X 16 bits, DB = 0. A number is its distance from the first one, in X. A, X and Y are lost.
.include "shot.inc"
.include "effects.inc"
.segment "ENGINE"
nm_value	= WS + 0
nm_owner	= WS + 2
nm_zero		= WS + 4		; how many are still to be looked at; then the glyph of the digit 0

number_known:				; is A the owner of one of the 16?
	.repeat 16, N
	cmp a:NUMBERS_AT + N_OWNER + N * NUMBER_SIZE
	beq @yes			; its sign is still open
	.endrepeat
	jmp number_first
@yes:	jmp number_look
; number_new: A = value, not 0, negative = damage, X = handle. Numbers of the same sign that rise from the same one are added up. An object calls it,
; or object_dies for one that dies in its own step. The window is at the shots afterwards: for an object the gate (GATE_PART, gates.s) puts it back to
; the records of the one that acts, 27 cycles; the weapons and the bosses set theirs again
number_new:
	sta nm_value
	stx nm_owner
	lda #SHOT_BLOCK
	sta BMAP
	lda a:number_count		; only as many places as are in use are looked at, the newest first: mostly none or one
	beq number_first
	sta nm_zero
	cmp #4
	bcc number_look
	lda nm_owner			; more than three: one behind the other, 9 cycles for each of the 16
	jmp number_known
number_look:
	lda a:number_next
@next:	sec
	sbc #NUMBER_SIZE
	and #16 * NUMBER_SIZE - 1
	tax
	lda a:NUMBERS_AT + N_OWNER,x
	beq @free
	cmp nm_owner
	bne @other
	lda a:NUMBERS_AT + N_VALUE,x
	eor nm_value
	bpl number_join
@other:	dec nm_zero
	beq number_first
@free:	txa
	bra @next
number_first:
	; The next place in turn, whoever is there
	lda a:number_next
	tax
	clc
	adc #NUMBER_SIZE
	and #16 * NUMBER_SIZE - 1
	sta a:number_next
	lda a:NUMBERS_AT + N_OWNER,x
	bne :+
	inc a:number_count
:	lda nm_owner
	sta a:NUMBERS_AT + N_OWNER,x
	lda nm_value
	sta a:NUMBERS_AT + N_VALUE,x
	stz a:NUMBERS_AT + N_AGE,x
	stz a:NUMBERS_AT + N_UP,x
	bra digits
number_join:
	lda a:NUMBERS_AT + N_VALUE,x
	clc
	adc nm_value
	sta a:NUMBERS_AT + N_VALUE,x
	lda #32
	sta a:NUMBERS_AT + N_AGE,x
; What its picture needs: the glyphs of the number at X, once for each hit. 65 to 75 cycles for one of one or two digits, which nearly all are; else about 60 for each digit
.macro SHORT_NUMBER sign			; A = the number, below 100
	.local @two
	cmp #10
	bcs @two
	asl a				; the sign, and behind it the digit
	xba
	adc #2 * (sign) | (2 * (sign) + 2) << 8		; carry is clear
	sta a:NUMBERS_AT + N_GLYPHS,x
	lda #2
	sta a:NUMBERS_AT + N_CELLS,x
	rts
@two:	asl a
	tay
	lda a:two_digits,y
	adc #(2 * (sign) + 2) * $0101	; carry is clear
	sta a:NUMBERS_AT + N_GLYPHS + 1,x
	sep #$20
	.a8
	lda #2 * (sign)
	sta a:NUMBERS_AT + N_GLYPHS,x
	rep #$20
	.a16
	lda #3
	sta a:NUMBERS_AT + N_CELLS,x
	rts
.endmacro
; digits: the glyphs and the cells of the number at X by its value: at most 9999 is shown
digits:
	lda a:NUMBERS_AT + N_VALUE,x
	bmi @damage
	cmp #100
	bcs @long
	SHORT_NUMBER GLYPH_PLUS
@damage:
	eor #$FFFF
	inc a
	cmp #100
	bcs @long
	SHORT_NUMBER GLYPH_MINUS
@long:
	ldy #1
	sty MATH_MODE
	ldy #4				; the sign and three digits
	cmp #1000
	bcc @known
	iny
	cmp #10000
	bcc @known
	lda #9999
@known:	sta nm_value
	stx nm_owner
	tya
	sta a:NUMBERS_AT + N_CELLS,x
	clc
	adc nm_owner			; from the last one on
	tax
	ldy nm_owner
	lda a:NUMBERS_AT + N_VALUE,y
	asl a				; C = 1: damage
	lda #2 * GLYPH_PLUS + 2
	bcc :+
	lda #2 * GLYPH_MINUS + 2
:	sta nm_zero			; the glyph of the digit 0
@digit:	lda nm_value
	sta FACTOR_1
	lda #10
	sta FACTOR_2
	lda nm_zero			; it needs 5 cycles
	clc
	adc REMAINDER
	adc REMAINDER
	sep #$20
	.a8
	sta a:NUMBERS_AT + N_GLYPHS - 1,x
	rep #$20
	.a16
	dex
	lda QUOTIENT
	sta nm_value
	bne @digit
	stz MATH_MODE			; the engine multiplies
	lda nm_zero
	dec a
	dec a
	sep #$20
	.a8
	sta a:NUMBERS_AT + N_GLYPHS - 1,x
	rep #$20
	.a16
	rts

; number_behind: X = handle of an object that has shaken (EVENT_SHAKEN), behind the step: the damage of all its hits rises as one number (the original's drawing, 0x46F8F0).
; Not if a shot of this step hit it again: then it goes on adding up. An object that died has shown it already. D = 0
number_behind:
	lda f:RECORDS + r_shaking,x
	bne @not
	lda f:RECORDS + r_bits,x
	bpl @not			; BIT_SHOWS_DAMAGE
	lda f:RECORDS + r_type,x
	bmi @not
	cmp #TYPE_GONE
	beq @not
	lda f:RECORDS + r_damage_shown,x
	beq @not
	tay
	lda #0
	sta f:RECORDS + r_damage_shown,x
	tya
	jmp number_new
@not:	rts

; numbers_step: all of them get a step older: they rise until they are 32 steps old, then they stand, and at 81 they are gone. The window shows SHOT_BLOCK.
; In: A = number_count, not 0
numbers_step:
	sta w_1				; so many to be found
	ldx #15 * NUMBER_SIZE
@one:	lda a:NUMBERS_AT + N_OWNER,x
	beq @next
	lda a:NUMBERS_AT + N_AGE,x
	.if STEPS <> 50
	ldy step50
	beq :+
	.endif
	inc a
	sta a:NUMBERS_AT + N_AGE,x
:	cmp #32
	bcs @high
	lda a:NUMBERS_AT + N_UP,x
	sec
	sbc #V_100
	sta a:NUMBERS_AT + N_UP,x
	bra @done
@high:	cmp #81
	bcc @done
	stz a:NUMBERS_AT + N_OWNER,x
	dec a:number_count
@done:	dec w_1
	beq @out
@next:	txa
	sec
	sbc #NUMBER_SIZE
	tax
	bpl @one
@out:	rts

.segment "NEAR_DATA"
; The two digits of a number below 100, twice each: the tens in the lower byte
two_digits:
	.repeat 100, N
	.byte 2 * (N / 10), 2 * (N .mod 10)
	.endrepeat
