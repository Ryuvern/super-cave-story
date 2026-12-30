; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 359
; NAME drip_spawner
; BANK 2
; A leak in a ceiling (type 359; rooms 12, 13, 15 and 46): now and then a drop of water while Quote is not too far away. The original's 0x46E9E0. It has no
; states.
.include "shared_draw.inc"
DRIP_SEES_X	= POS($28000)
DRIP_SEES_ABOVE	= POS($28000)		; the leak above him
DRIP_SEES_BELOW	= POS($14000)

	ROUTINE drip_spawner
	unless_tick @end
	WITHIN e_x, p_x, DRIP_SEES_X, @end
	lda e_y + 1
	sec
	sbc p_y + 1
	WITHIN_2 e_y, p_y, DRIP_SEES_ABOVE, DRIP_SEES_BELOW, @end
	bra @near
@end:	NEXT_OBJECT
@near:
	DRAW_15				; random(0, 100) = 2?
	dec a
	dec a
	IS_MULTIPLE 101, $B16D, @end
	NEW_SPREAD new_x, e_x, 6
	lda e_y
	sec
	sbc #POS($E00)
	sta new_y
	lda e_y + 2
	sbc #0
	sta new_y + 2
	NEW_PLAIN
	MAKE TYPE_WATER_DROP, 0		; the first free place of all, as in the original
	NEXT_OBJECT
