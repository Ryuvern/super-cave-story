; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 326
; NAME turning_human
; BANK 3
; Itoh (looking left) and Sue (right) in the laboratory of the ending (type 326, room 89): in the machine (1), it turns them back into humans (10, 15),
; they drop out of it (20), put the head back and sneeze (30; the word is type 327), and are Mimigas again (41). The original's 0x468230. e_timer = steps
; in this state.
; Pictures: 0, 1 (blinking) a Mimiga, 2 and 3 in turns while it works, 4 a human, 6 the head back, 7 the sneeze. State 0 is a new one, 40 and 41 a Mimiga
; again.
.include "shared_people.inc"
TURNING_WAITS	= TIME(80)
TURNING_FLICKERS = TIME(50)
TURNING_STAYS	= TIME(40)
TURNING_LONGER	= TIME(20)		; Sue
TURNING_FALLS	= TIME(50)
TURNING_FALL	= ACCEL($40)
TURNING_FASTEST	= SPEED($5FF)

	ROUTINE turning_human
	lda e_state
	cmp #20
	jeq @falls
	jcs @sneezes
	dec a
	jmi @first
	jne @works
; State 1: before the machine starts it blinks once
@waits:	unless_tick @end
	lda e_timer
	inc a
	sta e_timer
	cmp #TURNING_WAITS + 1
	bpl @starts
	ldx e_dir
	dex				; DIR_LEFT
	beq @blinks
	sec				; Sue blinks 20 steps after Itoh
	sbc #20
@blinks:
	cmp #TIME(30)
	beq @shut
	cmp #TIME(40)
	bne @end
	lda #0
	bra @eyes
@shut:	lda #1
@eyes:	sta e_frame
	PICTURE_CHANGED
@end:	NEXT_OBJECT
@starts:
	lda #10
	sta e_state
	stz e_timer
	NEXT_OBJECT

; State 20: it falls for 50 steps; then the word of the sneeze is made (327)
@falls:	unless_tick @drops
	lda e_timer
	inc a
	sta e_timer
	cmp #TURNING_FALLS + 1
	jpl @lands
@drops:	FALL_AND_HOLD TURNING_FALL, TURNING_FASTEST
	NEXT_OBJECT
@lands:	FALLS_NO_MORE
	lda e_yspeed			; its last step down, by hand: the word is made above the place where it is behind it
	clc
	adc #TURNING_FALL
	cmp #TURNING_FASTEST + 1
	bmi :+
	lda #TURNING_FASTEST
:	sta e_yspeed
	MOVE_BY_A e_y
	HOLD 0
	lda #30
	sta e_state
	stz e_timer
	lda #6
	sta e_frame
	PICTURE_CHANGED
	NEW_BESIDE 0, -POS($1000)
	NEW_PLAIN
	lda e_dir
	cmp #DIR_LEFT
	bne @above_it
	lda new_y			; Itoh is taller
	sec
	sbc #POS($1000)
	sta new_y
	bcs @above_it
	dec new_y + 2
@above_it:
	THIS_HANDLE
	stx new_parent
	MAKE TYPE_AHCHOO
	NEXT_OBJECT

; States 10 and 15: it flickers for 50 steps, then it is a human, and stays so
@works:	unless_tick @end_2
	lda e_timer
	inc a
	sta e_timer
	ldx e_state
	cpx #15
	beq @human
	cpx #10
	bne @end_2
	cmp #TURNING_FLICKERS + 1
	bpl @is_human
	cmp #0
	bpl :+				; a script begins this once with Sue's count below 0
	eor #$FFFF
	inc a
:	and #2
	lsr a
	eor #3				; 2 when the bit is set, else 3
	sta e_frame
	PICTURE_CHANGED
@end_2:	NEXT_OBJECT
@is_human:
	lda #15
	sta e_state
	lda #4
	sta e_frame
	PICTURE_CHANGED
	stz e_timer
	lda e_dir
	cmp #DIR_LEFT
	beq @end_2
	lda #.loword(-TURNING_LONGER)
	sta e_timer
	NEXT_OBJECT
@human:	cmp #TURNING_STAYS + 1
	bmi @end_2
	stz e_timer
	lda #20
	sta e_state
	NEXT_OBJECT

; States from 21 on: 30 the head back, then the sneeze; 40 and 41 a Mimiga again, who blinks once
@sneezes:
	cmp #40
	beq @again
	unless_tick @end_3
	lda e_timer
	inc a
	bmi @end_3			; after 10 minutes it counts no further: it blinks once, as the original with its 32 bits
	sta e_timer
	cmp #TIME(30)
	beq @next
	cmp #TIME(40)
	bne @end_3
	lda e_state
	cmp #30
	beq @healthy
	stz e_frame			; 41: its eyes are open again
	PICTURE_CHANGED
@end_3:	NEXT_OBJECT
@healthy:
	lda #40
	sta e_state
	NEXT_OBJECT
@next:	lda e_state			; 30: it sneezes, 41: it blinks
	cmp #30
	beq @sneeze_pic
	lda #1
	bra @its_face
@sneeze_pic:
	lda #7
@its_face:
	sta e_frame
	PICTURE_CHANGED
	NEXT_OBJECT
@again:	inc e_state
	stz e_frame
	PICTURE_CHANGED
	lda #TIME(1)
	sta e_timer
	NEXT_OBJECT

; State 0: 16 pixels further right, 8 higher
@first:	inc e_state
	stz e_frame
	PICTURE_CHANGED
	lda e_x
	clc
	adc #POS($2000)
	sta e_x
	bcc :+
	inc e_x + 2
:	lda e_y
	sec
	sbc #POS($1000)
	sta e_y
	bcs :+
	dec e_y + 2
:	jmp @waits
