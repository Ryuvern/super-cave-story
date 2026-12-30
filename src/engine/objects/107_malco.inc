; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 107
; NAME malco
; BANK 7
; Malco (type 107), the robot of the Power Room: he lies in the ground, wakes with beeps, shakes himself free, stands up and nods; at the end he
; bursts or is crushed, as the script says. The original's 0x43BE00. Where: the Power Room; four small ones in a scene of the ending.
; States: 0 new, 1 lies, 10 and 11 beeps, 12 and 13 rests, 14 and 15 shakes, 16 and 17 stands up, 18 and 19 nods, 20 has nodded, 21 is crushed (then
; 22), 100 and 101 the small ones in the ending, 110 bursts. Sounds: 43 beep, 11 joints, 12 out of the ground, 51 crushed.
.include "shared_people.inc"
.include "shared_draw.inc"
.if .not .definedmacro(jeq)
.macpack longbranch
.endif
MALCO_BEEPS	= TIME(100)
MALCO_BLINKS	= TIME(1)
MALCO_RESTS	= TIME(50)
MALCO_SHAKES	= TIME(50)
MALCO_STANDS	= TIME(150)
MALCO_NODS	= TIME(3)
MALCO_NODS_FOR	= TIME(100)
MALCO_WAVES	= TIME(4)
OWN_FIELDS
OWN "malco_picture", 2		; the original's number of the picture: its 6 to 9, in the ending, are 2, 3, 4 and 3 once more

	ROUTINE malco
	lda e_state
	cmp #1
	beq @end			; in most rooms, most of the time
	cmp #22
	beq @end
	bcs @ending
	asl a
	tax
	jmp (.loword(@states),x)
@end:	NEXT_OBJECT
@ending:
	cmp #101
	beq @waves
	cmp #100
	beq @wave_begins
	cmp #110
	bne @end
	NEW_HERE
	ldx #16
	lda #16
	CALL_NEAR smoke_right
	OBJECT_ENDS
@wave_begins:
	inc e_state
	stz e_animtimer
	lda #6
	sta e_malco_picture
	lda #2
	sta e_frame
	PICTURE_CHANGED
@waves:	unless_tick @end
	lda e_animtimer
	inc a
	sta e_animtimer
	cmp #MALCO_WAVES + 1
	bcc @end
	stz e_animtimer
	lda e_malco_picture
	inc a
	cmp #9 + 1
	bcc @small
	lda #6
@small:	sta e_malco_picture
	sec
	sbc #4
	cmp #5
	bne @shows
	lda #3
	bra @shows
@picture:				; A = one of 0 to 5
	sta e_malco_picture
@shows:	sta e_frame
	PICTURE_CHANGED
	NEXT_OBJECT

; The states 0 to 21: 1 to 9 do nothing
@states:
	.word .loword(@first), .loword(@end), .loword(@end), .loword(@end), .loword(@end), .loword(@end), .loword(@end), .loword(@end), .loword(@end), .loword(@end)
	.word .loword(@wakes), .loword(@beeps), .loword(@rest_begins), .loword(@rests), .loword(@shake_begins), .loword(@shakes), .loword(@stands_up), .loword(@stands)
	.word .loword(@nod_begins), .loword(@nods), .loword(@tired), .loword(@crushed)

@first:	inc e_state
	lda e_dir
	bne @end_2
	lda #5				; the room is entered again, and he is crushed
	bra @picture
@wakes:	inc e_state
	stz e_timer
	stz e_animtimer
	lda e_malco_picture		; he may come from 5
	cmp #2
	bcc :+
	stz e_malco_picture
	stz e_frame
	PICTURE_CHANGED
:	NEW_HERE
	lda #4
	jsr @dust
@beeps:	unless_tick @end_2
	lda e_animtimer
	inc a
	sta e_animtimer
	cmp #MALCO_BLINKS + 1
	bcc @beeps_on
	stz e_animtimer
	SOUND SOUND_COMPUTER
	lda e_malco_picture
	inc a
	cmp #2
	bcc :+
	lda #0
:	sta e_malco_picture
	sta e_frame
	PICTURE_CHANGED
@beeps_on:
	ldx #MALCO_BEEPS
@counts:				; In: X = as many steps: then the next state
	inc e_timer
	cpx e_timer
	bcs @end_2
	inc e_state
@end_2:	NEXT_OBJECT
@rest_begins:
	inc e_state
	stz e_timer
	lda #1
	sta e_malco_picture
	sta e_frame
	PICTURE_CHANGED
@rests:	unless_tick @end_2
	ldx #MALCO_RESTS
	bra @counts
@shake_begins:
	inc e_state
	stz e_timer
@shakes:				; two steps a pixel to the left, two to the right, on the clock of 50
	unless_tick @end_2
	lda e_timer
	and #2
	beq @left
	lda e_x
	clc
	adc #PIXEL
	sta e_x
	bcc :+
	inc e_x + 2
:	SOUND SOUND_DOOR
	bra @shaken
@left:	lda e_x
	sec
	sbc #PIXEL
	sta e_x
	bcs @shaken
	dec e_x + 2
@shaken:
	ldx #MALCO_SHAKES
	bra @counts
@stands_up:
	inc e_state
	stz e_timer
	SOUND SOUND_BREAK
	NEW_HERE
	lda #8
	jsr @dust
	lda #2
	sta e_malco_picture
	sta e_frame
	PICTURE_CHANGED
@stands:
	unless_tick @end_3
	ldx #MALCO_STANDS
	jmp	@counts
@end_3:	NEXT_OBJECT
@tired:	SHOWS_PICTURE 4
	sta e_malco_picture
	NEXT_OBJECT
@crushed:
	inc e_state
	SOUND SOUND_ENEMY_HURT
	lda #5
	jmp @picture
@nod_begins:
	inc e_state
	stz e_timer
	stz e_animtimer
	lda #3
	sta e_malco_picture
	sta e_frame
	PICTURE_CHANGED
@nods:	unless_tick @end_3
	lda e_animtimer
	inc a
	sta e_animtimer
	cmp #MALCO_NODS + 1
	bcc @nods_on
	stz e_animtimer
	lda e_malco_picture
	inc a
	cmp #5
	bcc @nodded
	SOUND SOUND_DOOR
	lda #3
@nodded:
	sta e_malco_picture
	sta e_frame
	PICTURE_CHANGED
@nods_on:
	lda e_timer
	inc a
	sta e_timer
	cmp #MALCO_NODS_FOR + 1
	bcc @end_3
	inc e_state
	SOUND SOUND_BREAK
	NEW_HERE
	lda #4
	jsr @dust
	NEXT_OBJECT
; @dust: clouds of dust from his middle.
; In:      A = how many; new_x, new_y = where.
; Changes: A, X, Y, t_*, o_1.
@dust:	sta o_1
	stz new_parent
	lda #DIR_LEFT
	sta new_dir
@cloud:	DUST_SPEEDS
	MAKE TYPE_CLOUD
	dec o_1
	bne @cloud
	rts
