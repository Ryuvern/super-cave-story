; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 336
; NAME ikachan_spawner
; BANK 5
; REST off
; It waits through the Ironhead's fight and then sends the ikachans (335), unless Quote was hurt (type 336, Main Artery, room 31). It has no picture. The
; original's 0x469610.
; States: 0 the fight: a hurt Quote ends it, and later the script asks whether it is still there before it gives the medal; 10 the script says when: one in
; each fourth step. e_timer = steps in state 10.

	ROUTINE ikachan_spawner
	lda e_state
	bne @other
	lda p_invincible
	bne @gone
@end:	NEXT_OBJECT
@gone:	OBJECT_ENDS
@other:	cmp #10
	bne @end
	unless_tick @end
	lda e_timer
	bne :+
	CALL_FAR fmap_in_front		; in the original the ikachans swim behind the rock below, because their places come before the rock's (196)
	lda e_timer
:
	inc a
	sta e_timer
	and #3
	dec a
	bne @end
	lda #14				; in one of 14 rows
	jsr random_below
	.repeat 5			; * 16 pixels, for y from its second byte on
	asl a
	.endrepeat
	stz new_y + 2
	clc
	adc e_y + 1
	sta new_y + 1
	lda e_y
	sep #$20
	.a8
	sta new_y
	rep #$20
	.a16
	lda e_x
	sta new_x
	lda e_x + 2
	sta new_x + 2
	NEW_PLAIN
	MAKE TYPE_IKACHAN, 0		; from place 0 on, as the original
	NEXT_OBJECT
