; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 333
; NAME ballos_target
; BANK 7
; Where Ballos the man (340) or the boss Ballos (src/bosses/9_ballos.inc) calls lightning (type 333): a blinking mark at Quote's height for 40 steps; after
; 20 the lightning (146) strikes where the mark was made.
; Looking right it is only a mark. The original's 0x469140. Sound: 103. The eight or ten of a row are there side by side.
; States: 0 new, 1 it blinks. e_timer = its steps, e_xmark, e_ymark = the place where it was made.
.include "shared_long.inc"
TARGET_STRIKES	= TIME(20)
TARGET_ENDS	= TIME(40)

	ROUTINE ballos_target
	lda e_state
	jeq @first
@shows:	unless_tick @end
	lda e_timer
	inc a
	sta e_timer
	cmp #TARGET_STRIKES
	beq @strikes
	cmp #TARGET_ENDS + 1
	bcs @gone
@blinks:
	and #1				; the picture is that of the count's bit 1: it changes with every second step
	bne @end
	lda e_timer
	and #2
	lsr a
	eor #1
	sta e_frame
	PICTURE_IS_A
@end:	NEXT_OBJECT
@gone:	OBJECT_ENDS

; Looking left: the lightning, at the place where it was made
@strikes:
	lda e_dir
	cmp #DIR_LEFT
	bne @known
	NEW_PLAIN
	lda e_xmark
	sta new_x
	lda e_xmark + 2
	sta new_x + 2
	lda e_ymark
	sta new_y
	lda e_ymark + 2
	sta new_y + 2
	MAKE TYPE_LIGHTNING
@known:	lda e_timer
	bra @blinks

; State 0: it keeps its place, and shows itself at Quote's height
@first:	inc e_state
	lda #1
	sta e_frame
	PICTURE_CHANGED
	SOUND SOUND_GUN_CHARGES
	lda e_x
	sta e_xmark
	lda e_x + 2
	sta e_xmark + 2
	lda e_y
	sta e_ymark
	lda e_y + 2
	sta e_ymark + 2
	lda p_y
	sta e_y
	lda p_y + 2
	sta e_y + 2
	jmp @shows
