; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Words of the flyers that are pulled towards a place and are not pulled just at it: the bats 26, 31 and 242 and the red bute with a bow 350.
.if .not .definedmacro(HOVER)

; HOVER: one direction of it: the speed grows by `pull` towards the place `goal` (4 bytes), up to `most`, and pos (e_x or e_y) moves by it. Just at
; the place the speed stays. The limit is asked for only on the side that the pull goes to: the speed must not come in beyond it, or it says so with
; a word in `over`: 5 cycles more, for one that falls when it begins. 47 to 59 cycles. Changes A
.macro HOVER pos, speed, goal, pull, most, over
	.local @same, @stays, @back, @on, @below, @store_on, @store, @done
	lda pos + 1			; the second bytes decide, except within half a pixel
	cmp goal + 1
	beq @same
	bmi @on
@back:	lda speed
	sec
	sbc #pull
	bmi @below
	.ifnblank over
	cmp #(most) + 1
	bcc :+
	lda #most
:
	.endif
	sta speed
	clc
	adc pos
	sta pos
	bcc @done
	inc pos + 2
	bra @done
@same:	sep #$20
	.a8
	lda pos
	cmp goal
	rep #$20
	.a16
	beq @stays
	bcs @back
@on:	lda speed
	clc
	adc #pull
	bmi @store
	cmp #(most) + 1
	bcc @store_on
	lda #most
	clc
@store_on:
	sta speed
	adc pos
	sta pos
	bcc @done
	inc pos + 2
	bra @done
@stays:	lda speed
	bmi @store
	clc
	bra @store_on
@below:
	cmp #.loword(-(most))
	bcs @store
	lda #.loword(-(most))
@store:	sta speed
	clc
	adc pos
	sta pos
	bcs @done
	dec pos + 2
@done:
.endmacro
.endif
