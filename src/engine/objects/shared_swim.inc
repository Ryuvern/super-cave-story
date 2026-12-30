; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; MOVE_BY_SIGN: x or y (pos) moves by the speed in A, and N is its sign already, as behind the sbc or adc that made it: MOVE_BY_A less its cmp, 18
; cycles. Used by what swims in the Ironhead's stream (197 335).
.if .not .definedmacro(MOVE_BY_SIGN)
.macro MOVE_BY_SIGN pos
	.local @back, @done
	bmi @back
	clc
	adc pos
	sta pos
	bcc @done
	inc pos + 2
	bra @done
@back:	clc
	adc pos
	sta pos
	bcs @done
	dec pos + 2
@done:
.endmacro
.endif
