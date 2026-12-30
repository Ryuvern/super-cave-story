; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; What circles around Ballos: his eyes (342) and his platforms (346). Both keep their place on the circle as an angle of 65,536 for a turn (0 =
; right, $4000 = below), so a turn needs no test, and how far away they are in 1/32 pixel. The numbers of the circle: shared_ballos_circle.inc, one
; table, in the file of the eyes.
; In both files: A and X 16 bits, the multiplier of the SA-1 is theirs from CIRCLE_BEGINS to the last CIRCLE_ADDS.
;
; At 60 steps the angle goes on by 5/6 of the original's step in every frame, and by a little more in the one without a tick, so that six frames are
; exactly five steps.
.if .not .definedmacro(CIRCLE_TURNS)
BALLOS_BEATEN	= 1000		; his states from here on: he is beaten

; CIRCLE_TURNS: an angle goes on by `units` (of 65,536; less than 0 = to the left over the top) in each of the original's steps.
; In:      `angle` = the variable; `units` a number, at 60 steps as CIRCLE_STEP wants it.
; Out:     A = the new angle.
; Changes: A.
; Cost:    at 50 steps 17 cycles; at 60 25 in a frame with a tick and 27 in the one without; counted, for a variable of the record.
.macro CIRCLE_TURNS angle, units
	.if STEPS = 50
	lda angle
	clc
	adc #.loword(units)
	sta angle
	.else
	CIRCLE_STEP units
	adc angle			; the carry is clear
	sta angle
	.endif
.endmacro
; CIRCLE_STEP: how far an angle goes in this frame. At 60 steps five frames of six get the same part of `units` and the one without a tick the rest.
; In:      `units` a multiple of 8, from -1,024 to 1,024, not 0.
; Out:     A = the part; carry clear in every case, so an adc can follow.
; Changes: A.
.macro CIRCLE_STEP units
	.if STEPS = 50
	lda #.loword(units)
	clc
	.else
	.local @tick, @known
	lda step50
	bne @tick
	.if (units) > 0
	lda #(units) * 5 - (units) * 5 / 6 * 5
	clc
	bra @known
@tick:	lda #(units) * 5 / 6
	.else
	lda #.loword(-(-(units) * 5 - -(units) * 5 / 6 * 5))
	clc
	bra @known
@tick:	lda #.loword(-(-(units) * 5 / 6))
	.endif
	clc
@known:
	.endif
.endmacro

; CIRCLE_BEGINS: the two numbers of the circle for the angle in A, times how far away it is.
; In:      A = the angle; `table` = that of shared_ballos_circle.inc, the sine; `far` = how far away, in 1/32 pixel. The cosine is the sine a quarter
;          of a turn further on: 64 entries of the table, 512 at 60 steps.
; Out:     the first product (the way across) is on its way in PRODUCT; Y = the number for the way down, to go into FACTOR_2 afterwards.
; Changes: A, X, Y.
.macro CIRCLE_BEGINS table, far
	.if STEPS = 50
	xba
	and #$00FF
	asl a
	.else
	lsr a				; / 32 * 2
	lsr a
	lsr a
	lsr a
	and #$0FFE
	.endif
	tax
	lda far
	sta FACTOR_1			; the multiplier keeps it for the second one
	.if STEPS = 50
	lda f:table + 2 * 64,x
	.else
	lda f:table + 2 * 512,x
	.endif
	sta FACTOR_2
	lda f:table,x
	tay
.endmacro
; CIRCLE_ADDS: a place on the circle: the product / 256, added to the middle.
; In:      PRODUCT; `low` and `high` = the two words of the middle, as operands of adc (X as they want it).
; Out:     `new_low` = the lower word, A = the upper one, which the caller stores.
; Changes: A, at 50 steps also w_1 and w_2.
.macro CIRCLE_ADDS low, high, new_low
	.local @back, @done, @nothing
	lda PRODUCT + 2
	bmi @back
	lda PRODUCT + 1			; / 256
	clc
	adc low
	sta new_low
	lda high
	adc #0
	bra @done
@back:
	.if STEPS = 50			; the original's division rounds towards 0
	pha
	lda PRODUCT
	clc
	adc #$00FF
	sta w_1
	pla
	adc #0
	sta w_2
	lda w_1 + 1
	clc
	beq @nothing				; nothing is left of it: 0, not -65536
	.else
	lda PRODUCT + 1
	clc
	.endif
	adc low
	sta new_low
	lda high
	adc #$FFFF
	.if STEPS = 50
	bra @done
@nothing: lda low
	sta new_low
	lda high
	.endif
@done:
.endmacro
.endif
