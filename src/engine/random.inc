; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The original's random generator, for random.s and for the banks of types (bank.s): there these routines stand once more in each bank,
; because the way into the engine's bank and back costs 71 cycles more for each number.
; All of them want DB = 0 and nothing of D: seed, t_1 to t_3 and the arithmetic unit are reached by their full address.
STEP_LOW	= $43FD			; 214013 = 3 * 65536 + $43FD
ADDEND		= 2531011

; next number: seed = seed * 214013 + 2531011; A = bits 16 to 30 of it. 96 cycles. The multiplier takes signed words: for a lower half
; from $8000 on its product misses STEP_LOW in the upper half, which 1 more in the seed's upper half brings back. Changes X, Y, t_1
.macro NEXT_RANDOM
	lda #STEP_LOW
	sta FACTOR_1
	lda seed
	sta FACTOR_2
	asl a				; C = the sign
	sta t_1
	lda seed + 2
	adc #0
	tay
	lda PRODUCT			; ready by now
	ldx PRODUCT + 2
	sty FACTOR_2			; FACTOR_1 stays
	clc
	adc #.loword(ADDEND)
	tay
	txa
	adc #.hiword(ADDEND)
	clc
	adc PRODUCT
	clc
	adc t_1				; 3 * the lower half
	clc
	adc seed
	sta seed + 2
	sty seed
	and #$7FFF
.endmacro

; A = the rest of A / number, C = 0. The arithmetic unit multiplies again afterwards. 37 cycles. Changes X
.macro REST_OF number
	ldx #1
	stx MATH_MODE
	sta FACTOR_1
	lda number
	sta FACTOR_2
	clc				; 5 cycles until the rest is there
	nop
	lda REMAINDER
	stz MATH_MODE
.endmacro

; A = the generator's next 15 bits, for who wants no range. 103 cycles with its rts, 110 with the call. Changes X, Y, t_1.
.macro RANDOM_NEXT
	NEXT_RANDOM
	rts
.endmacro

; A = random(X, Y) of the original, both ends included. Changes X, Y, t_1, t_2, t_3. 165 cycles
.macro RANDOM_BETWEEN
	stx t_2
	tya
	sec
	sbc t_2
	inc a
	sta t_3
	NEXT_RANDOM
	REST_OF t_3
	adc t_2
	rts
.endmacro

; A = random(0, A - 1), A from 1 to 32767. Changes X, Y, t_1, t_3. 144 cycles
.macro RANDOM_BELOW
	sta t_3
	NEXT_RANDOM
	REST_OF t_3
	rts
.endmacro
