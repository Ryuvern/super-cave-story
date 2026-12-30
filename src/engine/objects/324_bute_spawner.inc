; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 324
; NAME bute_spawner
; BANK 7
; SPRITES 0
; It sends out butes in Sacred Ground B3 (type 324, seven in room 82), and nobody sees it: a script starts it (state 10) and gives it the direction, and it
; makes eight falling butes (323), one each second. The original's 0x467F40. States: 0 waits, 10 begins, 11 works. e_timer = steps since the start.
SPAWNER_EVERY	= TIME(50)
SPAWNER_ENDS	= TIME(351)

	ROUTINE bute_spawner
	lda e_state
	cmp #10
	bcs @works
@none:	NEXT_OBJECT
@works:	beq @first
	cmp #11
	bne @none
@counts:
	unless_tick @none
	lda e_timer
	inc a
	sta e_timer
	cmp #SPAWNER_ENDS + 1
	bcc :+
	stz e_state
:	ldx #SPAWNER_EVERY
	jsr divide
	dey				; the first of 50
	bne @none
	NEW_HERE
	stz new_xspeed
	stz new_yspeed
	stz new_parent
	lda e_dir
	sta new_dir
	MAKE TYPE_BUTE_FALLING
	NEXT_OBJECT
@first:	inc a
	sta e_state
	stz e_timer
	bra @counts
