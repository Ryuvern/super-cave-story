; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Out of the room, for types that fly away and are gone there (338, 350).
.if .not .definedmacro(IF_OUTSIDE)

; IF_OUTSIDE: goes to `gone` when pos (e_x or e_y) is below 0 or beyond the room's edge (map_right or map_bottom); just at the edge it is still
; inside. A place below 0 is a large number here, so one comparison does for both sides. 13 cycles. Changes A
.macro IF_OUTSIDE pos, edge, gone
	.local @inside
	lda edge
	cmp pos + 1
	bcc gone
	bne @inside
	sep #$20
	.a8
	lda pos
	rep #$20
	.a16
	bne gone
@inside:
.endmacro
.endif
