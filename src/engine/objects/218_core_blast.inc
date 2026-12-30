; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 218
; NAME core_blast
; BANK 4
; The big shot of the Core (type 218): it flies straight on through everything, two pictures of three steps, and is gone after 200 steps.
; The original's 0x451CA0. e_timer = steps it has lived.
CORE_BLAST_LIFE	= TIME(200)
CORE_BLAST_WAITS = TIME(2)

	ROUTINE core_blast
	unless_tick @moves
	lda e_timer
	beq @new
@lives:	inc a
	cmp #CORE_BLAST_LIFE + 1
	bcs @old
	sta e_timer
	lda e_animtimer
	inc a
	cmp #CORE_BLAST_WAITS + 1
	bcs @picture
	sta e_animtimer
@moves:	MOVE_X
	MOVE_Y
	NEXT_OBJECT
@old:	jmp @ends
@new:	jmp @first
@picture:
	stz e_animtimer
	lda e_frame
	eor #1
	sta e_frame
	PICTURE_IS_A
	bra @moves

@first:	HOLD_BY_SPEED			; it has its speed for good
	lda e_timer
	jmp @lives
@ends:	OBJECT_ENDS
