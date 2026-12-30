; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 139
; NAME doctor
; BANK 1
; The Doctor with the crown (type 139): he laughs, rises and hovers, and comes and goes by teleporting when a script says so. The original's
; 0x442790. Sound: 29. Where: the Sand Zone Storehouse, where Toroko eats the flower, and the Core's room.
; States: 0 new, 1 stands or falls, 10 and 11 laughs, 20 rises, 21 hovers, 30 goes, 31 vanishes, 40 comes, 41 appears. e_timer = rows of his picture
; * 2, e_timer2 = laughs, e_ymark = the height at which he hovers.
.include "shared_people.inc"
.include "shared_teleport.inc"
DOCTOR_FALL	= ACCEL($40)		; without a limit
DOCTOR_LAUGH	= TIME(6)
DOCTOR_LAUGHS	= 8
DOCTOR_RISES	= POS($4000)
DOCTOR_PULL	= SWING_PULL_20_200
DOCTOR_FASTEST	= SWING_LIMIT_20_200
DOCTOR_ROWS	= TIME(64)		; twice the height of his picture

	ROUTINE doctor
	lda e_state
	dec a
	jne @other
@stands:
	bit e_touch
	bpl @in_air
	SHOWS_PICTURE 0
	IF_RESTS @falls
	NEXT_OBJECT
@in_air:
	SHOWS_PICTURE 2
@falls:	FALLS_ON DOCTOR_FALL

; Here A = the state less 1
@other:	jmi @first
	cmp #21 - 1
	beq @hovers
	cmp #31 - 1
	jeq @goes
	cmp #41 - 1
	jeq @comes
	cmp #11 - 1
	jeq @laughs
	cmp #20 - 1
	beq @rises
	cmp #40 - 1
	jeq @arrives
	cmp #30 - 1
	jeq @leaves
	cmp #10 - 1
	bne @moves			; no state of its own
	jmp @begins_to_laugh
@rises:	FALLS_NO_MORE
	inc e_state
	stz e_timer
	SHOWS_PICTURE 2
	lda e_y
	sec
	sbc #DOCTOR_RISES
	sta e_ymark
	lda e_y + 2
	sbc #0
	sta e_ymark + 2
	HOLD HOLD_DOWN
@hovers:
	lda e_y + 1
	cmp e_ymark + 1
	beq @near
	bpl @below
@above:	lda e_yspeed
	clc
	adc #DOCTOR_PULL
	bra @speed
@near:	sep #$20
	.a8
	lda e_y
	cmp e_ymark
	rep #$20
	.a16
	bcc @above
@below:	lda e_yspeed
	sec
	sbc #DOCTOR_PULL
@speed:	sta e_yspeed
	LIMIT e_yspeed, DOCTOR_FASTEST
@moves:	lda e_xspeed
	beq :+
	MOVE_BY_A e_x
:	MOVE_Y
	NEXT_OBJECT

@begins_to_laugh:
	FALLS_NO_MORE
	inc e_state
	lda #1
	sta e_frame
	PICTURE_CHANGED
	stz e_animtimer
	stz e_timer2
@laughs:
	unless_tick @still
	lda e_animtimer
	inc a
	cmp #DOCTOR_LAUGH + 1
	bcc @same
	inc e_frame
	PICTURE_CHANGED
	lda #0
@same:	sta e_animtimer
	lda e_frame
	cmp #2
	bcc @counts
	stz e_frame
	PICTURE_CHANGED
	inc e_timer2
@counts:
	lda e_timer2
	cmp #DOCTOR_LAUGHS + 1
	bcc @still
	stz e_frame
	PICTURE_CHANGED
	lda #1
	sta e_state
@still:	jmp @moves

@leaves:
	FALLS_NO_MORE
	inc e_state
	stz e_xspeed
	stz e_yspeed
	HOLD 0
	lda #DOCTOR_ROWS
	sta e_timer
	SOUND SOUND_TELEPORT
@goes:	SHOWS_PICTURE 0
	unless_tick @still
	lda e_timer
	dec a
	sta e_timer
	beq @gone
	CUT_IS_A 1, still
	jmp @trembles
@gone:	OBJECT_ENDS
@arrives:
	FALLS_NO_MORE
	inc e_state
	stz e_timer
	stz e_xspeed
	stz e_yspeed
	HOLD 0
	HIDE				; nothing of him is seen before the first tick
	SOUND SOUND_TELEPORT
@comes:	SHOWS_PICTURE 2
	unless_tick @to_moves
	lda e_timer
	inc a
	sta e_timer
	cmp #DOCTOR_ROWS
	bcs @is_there
	CUT_IS_A 1, still
@trembles:
	lda e_timer			; two steps here, two a pixel further left
	and #2
	beq @to_moves
	lda #CUT_LEFT
	tsb e_own_10
@to_moves:
	jmp @moves
@is_there:
	lda #20
	sta e_state
	CUT_ENDS
	bra @to_moves

@first:	inc e_state
	stz e_xspeed
	stz e_yspeed
	HOLD 0
	lda e_y
	sec
	sbc #8 * PIXEL
	sta e_y
	bcs :+
	dec e_y + 2
:	jmp @stands
