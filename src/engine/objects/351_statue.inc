; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 351
; NAME statue
; BANK 7
; SPRITES 451
; One of the four statues in the Statue Chamber (type 351, room 86). The room's script begins it anew and says its picture where others say left or right:
; 0 to 40 are the whole ones, 50 to 80 the broken ones. Another event makes it breakable (state 10): hit for 100 it breaks, and a broken one stands in its
; place.
; The original's 0x46D340. States: 0 new, 1 stands, 10 and 11 can be broken, 20 was broken long ago.
STATUE_BEATEN	= 900			; so much life or less, of 1000
STATUE_BROKEN	= 4			; so many pictures on

	ROUTINE statue
	lda e_state
	dec a
	bne @others
@end:	NEXT_OBJECT
@to_broken:
	jmp @broken
@to_was_broken:
	jmp @was_broken
@others:
	cmp #11 - 1
	beq @whole
	cmp #10 - 1
	beq @begins
	cmp #20 - 1
	beq @to_broken
	inc a
	bne @end
	inc e_state			; its first step
	lda e_x
	clc
	adc #POS($1000)
	sta e_x
	bcc :+
	inc e_x + 2
:	lda e_y
	clc
	adc #POS($1800)
	sta e_y
	bcc :+
	inc e_y + 2
:	lda e_dir
	ldx #10
	jsr divide
	sta e_frame
	lda #DIR_LEFT			; the sprite has one row of pictures
	sta e_dir
	PICTURE_CHANGED
	SHOW
	NEXT_OBJECT

; State 10: its flag says whether it was broken before
@begins:
	lda e_flag
	FLAG_ASK_A
	bcs @to_was_broken
	lda #11
	sta e_state
	BITS_ON BIT_SHOOTABLE
@whole:	lda e_hp
	cmp #STATUE_BEATEN + 1
	bmi :+
	NEXT_OBJECT
:	lda e_x				; the new one's first step brings it back here
	sec
	sbc #POS($1000)
	sta new_x
	lda e_x + 2
	sbc #0
	sta new_x + 2
	lda e_y
	sec
	sbc #POS($1800)
	sta new_y
	lda e_y + 2
	sbc #0
	sta new_y + 2
	stz new_xspeed
	stz new_yspeed
	stz new_parent
	lda e_frame
	clc
	adc #STATUE_BROKEN
	asl a
	sta new_dir
	asl a
	asl a
	adc new_dir			; * 10
	sta new_dir
	MAKE TYPE_STATUE, 0
	bcs :+				; no place for it
	jsr object_hide			; until its first step, which comes only after this one's drawing
:	KILLED
	NEXT_OBJECT

@was_broken:				; long ago: it shows so from the next step on
	lda #20
	sta e_state
	bra @whole
@broken:
	lda e_frame
	clc
	adc #STATUE_BROKEN
	sta e_frame
	PICTURE_CHANGED
	lda #1
	sta e_state
	NEXT_OBJECT
