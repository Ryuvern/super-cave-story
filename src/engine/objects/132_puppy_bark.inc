; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 132
; NAME puppy_bark
; BANK 3
; Puppy (type 132): it barks at Quote when he is near, only blinks, or barks four times and again as long as a script wants it. The original's
; 0x441440. Where: the Sand Zone, the Deserted House, Jenka's House.
; States: 0 new, 1 stands and barks at him, 2 its eyes are shut; 10 and 11 only stands, 12 its eyes are shut; 100 and 101 barks for the script, 120
; is quiet. e_timer = steps with its eyes shut, e_timer2 = how often it has barked.
; bark_frame = the original's picture: 0 stands, 1 eyes shut, 2 and 3 head low, 4 barks. e_frame = the sprite's picture for it: 0, 2, 3, 3, 5.
.include "shared_people.inc"		; CHANCE, FALLS_ON
OWN_FIELDS
OWN "bark_frame", 2
BARK_FALL	= ACCEL($40)
BARK_FASTEST	= SPEED($5FF)
BARK_SEES_X	= POS($8000)
BARK_SEES_Y	= POS($2000)
BARK_BLINKS	= TIME(8)
BARK_PICTURE	= TIME(4)

; BARK_SHOWS: it shows picture A, not 0, from now on
; Changes: A.
.macro BARK_SHOWS
	sta e_bark_frame
	cmp #3
	beq :+
	inc a
:	sta e_frame
	PICTURE_CHANGED
.endmacro
; BARK_NEXT: the next picture every five steps, with a bark when it is the last one. Beyond it goes to `round` with C = 1. @falls behind all others
; Changes: A, X, Y.
.macro BARK_NEXT round
	lda e_animtimer
	inc a
	cmp #BARK_PICTURE + 1
	bpl :+
	sta e_animtimer
	jmp @falls
:	stz e_animtimer
	lda e_bark_frame
	inc a
	cmp #5
	bcs round
	BARK_SHOWS
	lda e_bark_frame
	cmp #4
	beq :+
	jmp @falls
:	SOUND SOUND_PUPPY
	jmp @falls
.endmacro
; BARK_STANDS: it shows the first picture. Changes nothing else.
.macro BARK_STANDS
	stz e_bark_frame
	stz e_frame
	PICTURE_CHANGED
.endmacro

	ROUTINE puppy_bark
	lda e_x + 1			; w_1 = x from him, from the second byte on
	sec
	sbc p_x + 1
	sta w_1
	lda e_state
	cmp #100
	bcc :+
	jmp @script
:
	tay
	lda w_1				; it looks at him
	beq @close
	bmi @right
@left:	lda e_dir
	cmp #DIR_LEFT
	beq @looks
	lda #DIR_LEFT
@turns:	sta e_dir
	PICTURE_CHANGED
@looks:	dey
	beq @stands
	jmp @others
@close:	sep #$20
	.a8
	lda p_x
	cmp e_x
	rep #$20
	.a16
	bcc @left
@right:	lda e_dir
	beq @looks
	lda #DIR_RIGHT
	bra @turns
@stands:
	unless_tick @no_blink
	CHANCE 120, 10, @to_blink
@no_blink:
	lda w_1
	WITHIN_2 e_x, p_x, BARK_SEES_X, BARK_SEES_X, @far
	WITHIN e_y, p_y, BARK_SEES_Y, @far
	jmp @near
@far:	lda e_bark_frame			; he has gone while it barked
	cmp #4
	beq @head_low
@falls:	IF_RESTS @to_fall
	NEXT_OBJECT
@to_fall:
	jmp @fall
@to_blink:
	jmp @blinks
@head_low:
	lda #2
	BARK_SHOWS
	bra @falls
; Its eyes shut: from state 1 (X = 2) or from 11 (X = 12)
@blinks:
	ldx #2
@shuts:	stx e_state
	stz e_timer
	lda #1
	BARK_SHOWS
	lda e_state
	cmp #2
	bne :+
	jmp @no_blink
:	jmp @falls

; Here Y = the state less 1
@others:
	bmi @first
	dey
	beq @shut			; 2
	tya
	sec
	sbc #11 - 2
	beq @silent
	bcc @silence			; 10
@shut:	unless_tick @falls_2		; 2 and 12: eyes shut
	lda e_timer
	inc a
	sta e_timer
	cmp #BARK_BLINKS + 1
	bcc @falls_2
	dec e_state
	BARK_STANDS
@falls_2:
	jmp @falls
@first:	lda #1
	sta e_state
	stz e_animtimer
	BARK_STANDS
	jmp @stands
@silence:
	lda #11
	sta e_state
	stz e_animtimer
	BARK_STANDS
@silent:
	unless_tick @falls_2
	CHANCE 120, 10, @blinks_too
	jmp @falls
@blinks_too:
	ldx #12
	jmp @shuts

@falls_3:
	jmp @falls
; He is near: head low, and a bark
@near:	unless_tick @falls_3
	BARK_NEXT @again
@again:	lda #2
	BARK_SHOWS
	jmp @falls

; The states from 100 on, with the flags of the comparison with 100
@script:
	beq @begins
	cmp #120
	beq @quiet
	cmp #101
	bne @falls_3
@barks:	unless_tick @falls_4
	BARK_NEXT @again_so
@again_so:
	lda e_timer2			; four times, then it stops for a moment
	cmp #3
	bcs @pause
	inc e_timer2
	jmp @again
@pause:	stz e_timer2
@quiet:	lda e_bark_frame
	beq @falls_4
	BARK_STANDS
	jmp @falls
@falls_4:
	jmp @falls
@begins:
	inc e_state
	stz e_timer2
	jmp @barks
@fall:	FALLS_ON BARK_FALL, BARK_FASTEST
