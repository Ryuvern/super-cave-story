; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; SWING, for types that swing around a place or chase it: the original adds a pull to their speed in each step.
.ifndef SWING_WORDS
SWING_WORDS	= 1

; One direction of a swing: the speed grows by `pull` towards the place `goal` (4 bytes), up to `most`, and pos (e_x or e_y) moves by it. Just at
; the place it is pulled back (to smaller numbers), on when `at_goal` is ON, and not at all when it is NONE. The limit is asked for only on the side
; that the pull goes to: the speed must not come in beyond it. Without `most` for a swing that never gets there.
; Changes: A.
; Cost:    50 to 62 cycles.
.macro SWING pos, speed, goal, pull, most, at_goal
	.local @same, @still, @back, @on, @below, @store_on, @store, @done
	lda pos + 1			; the second bytes decide, except within half a pixel
	cmp goal + 1
	beq @same
	bmi @on
@back:	lda speed
	sec
	sbc #pull
	bmi @below
	sta speed
	clc
	adc pos
	sta pos
	bcc @done
	inc pos + 2
	bra @done
@same:	sep #$20
	.a8
	.ifblank at_goal
	lda pos
	cmp goal
	rep #$20
	.a16
	bcs @back
	.elseif .xmatch(at_goal, NONE)
	lda pos
	cmp goal
	rep #$20
	.a16
	beq @still
	bcs @back
	bra @on
@still:	lda speed
	bmi @store
	clc
	bra @store_on
	.elseif .xmatch(at_goal, ON)
	lda goal
	cmp pos
	rep #$20
	.a16
	bcc @back
	.else
	.error "SWING: at_goal is ON, NONE or nothing"
	.endif
@on:	lda speed
	clc
	adc #pull
	bmi @store
	.ifblank most
	clc
	.else
	cmp #(most) + 1
	bcc @store_on
	lda #most
	clc
	.endif
@store_on:
	sta speed
	adc pos
	sta pos
	bcc @done
	inc pos + 2
	bra @done
@below:
	.ifnblank most
	cmp #.loword(-(most))
	bcs @store
	lda #.loword(-(most))
	.endif
@store:	sta speed
	clc
	adc pos
	sta pos
	bcs @done
	dec pos + 2
@done:
.endmacro
.endif
