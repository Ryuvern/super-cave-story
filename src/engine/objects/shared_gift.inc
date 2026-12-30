; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The end of what lies on the floor and may come out of smoke as a gift: Santa's key (14), the chest (15), the save point (16).
.if .not .definedmacro(GIFT_FALLS)
OWN_FIELDS
OWN "gift_held", 2			; 1 = the drawing holds it, because it falls

; GIFT_FALLS: behind IF_RESTS, so only until it lies: it falls, tells the drawing when that begins and when it has landed, and goes on to the next
; object
; Changes: A, X, Y.
.macro GIFT_FALLS gravity, fastest
	.local @stands, @end
	FALL gravity, fastest
	lda e_yspeed
	beq @stands
	lda e_gift_held
	bne @end
	inc e_gift_held
	HOLD HOLD_DOWN
@end:	NEXT_OBJECT
@stands:
	lda e_gift_held
	beq @end
	stz e_gift_held
	HOLD 0
	NEXT_OBJECT
.endmacro
.endif
