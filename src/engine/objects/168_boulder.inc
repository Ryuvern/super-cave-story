; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 168
; NAME boulder
; BANK 2
; Boulder (type 168) that shuts the way in the Boulder Chamber of the Labyrinth; there are two of them. Scripts let it shake (state 10) and throw it
; (20). The original's 0x448A10.
; States: 0 and 1 lies, 10 begins to shake, 11 shakes, 20 is thrown, 21 flies until it comes to the floor. e_timer = steps of the shaking, e_xmark =
; where it lies then.
BOULDER_THROWN	= LAUNCH_400_10
BOULDER_PULL	= ACCEL($10)
BOULDER_SPEED	= SPEED($100)
BOULDER_ROUND	= 30000			; steps: 10 minutes. A multiple of 6

	ROUTINE boulder
	lda e_state
	cmp #10
	bcs @busy
	lsr a
	bne @end			; 0 or 1
	bcs @end
	inc e_state
@end:	NEXT_OBJECT
@busy:	beq @shakes
	cmp #20
	beq @thrown
	cmp #21
	beq @flies
	bcs @end
@count:	unless_tick @end		; three steps to the right, three back
	lda e_timer
	inc a
	cmp #BOULDER_ROUND		; a script may leave it like this: a whole number of turns, before `divide` has no more room
	bmi :+
	lda #0
:	sta e_timer
	ldx #3
	jsr divide
	lsr a
	lda e_xmark
	ldx e_xmark + 2
	bcc @there
	adc #POS(PIXEL) - 1		; the carry is set
	bcc @there
	inx
@there:	sta e_x
	stx e_x + 2
	NEXT_OBJECT
@shakes:
	inc e_state
	stz e_timer
	lda e_x
	sta e_xmark
	lda e_x + 2
	sta e_xmark + 2
	bra @count
@thrown:
	inc e_state
	stz e_timer
	lda #.loword(-BOULDER_THROWN)
	sta e_yspeed
	lda #BOULDER_SPEED
	sta e_xspeed
	HOLD HOLD_ACROSS | HOLD_DOWN
	SOUND SOUND_POP
@flies:	lda e_yspeed
	clc
	adc #BOULDER_PULL
	sta e_yspeed
	MOVE_BY_A e_y
	MOVE_X
	lda e_timer			; in its first step it still lies on the floor
	bne :+
	inc e_timer
	NEXT_OBJECT
:	lda e_touch
	bpl @air			; TOUCH_FLOOR
	stz e_state
	HOLD 0
	SOUND SOUND_EXPLOSION
	QUAKE 40
@air:	NEXT_OBJECT
