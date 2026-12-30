; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 219
; NAME bubble_spawner
; BANK 2
; A place where bubbles rise (type 219, nobody sees it; rooms 6 and 31). When it looks to the left it makes a cloud of smoke now and then, else in
; each step a drop (199), up to 160 pixels beside it and up to 128 above or below. The original's 0x451DA0.
.include "shared_draw.inc"

	ROUTINE bubble_spawner
	unless_tick @end
	lda e_dir
	dec a				; DIR_LEFT
	beq @smokes
	NEW_SPREAD new_y, e_y, 128
	NEW_SPREAD new_x, e_x, 160
	stz new_parent
	stz new_dir			; DIR_RIGHT
	stz new_xspeed
	stz new_yspeed
	MAKE TYPE_FAN_DROP
@end:	NEXT_OBJECT

@smokes:
	DRAW_15				; random(0, 40) = 1?
	dec a
	IS_MULTIPLE 41, $9C19, @end_2
	NEW_SPREAD new_x, e_x, 20
	lda e_y
	sta new_y
	lda e_y + 2
	sta new_y + 2
	stz new_parent
	stz new_xspeed
	lda #.loword(-$200)		; the cloud draws a speed of its own instead
	sta new_yspeed
	lda #DIR_LEFT
	sta new_dir
	MAKE TYPE_CLOUD
@end_2:	NEXT_OBJECT
