; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 263
; NAME boss_doctor
; BANK 5
; The Doctor, his first form (type 263, room 65). He falls to the floor (state 10), throws a pair of shots from there (20) and teleports (100 to
; 103); behind every fourth pair he hangs in the air instead, trembles and bursts into 16 shots (30 to 32). Scripts let him appear (2) and, beaten,
; fall and tremble (500, 501). e_timer = steps in this state, in 101 and 103 the rows that are cut off; e_timer2 = pairs since the last burst,
; e_xmark, e_ymark = where he teleports to. In each step he says where the crystals (257) circle.
; In the names of this file CROWNLESS_ means him, without his crown.
; e_own_10 = how much of his picture is cut off, for the drawing: $200 + the rows that are missing above and as many below. The original's 0x458DF0.
OWN_FIELDS
OWN "doctor_hp", 2			; when he came down
OWN "doctor_free", 8
OWN "doctor_cut", 2
.include "shared_random_place.inc"
.include "shared_moves.inc"
CUT_BOTH_ENDS	= $0200
CROWNLESS_FALLS	= ACCEL($80)
CROWNLESS_SINKS	= ACCEL($10)		; beaten
CROWNLESS_FASTEST	= SPEED($5FF)
CROWNLESS_FLICKERS	= TIME(50)
CROWNLESS_AIMS	= TIME(50)		; on the floor
CROWNLESS_THROWS	= TIME(80)
CROWNLESS_LOWERS	= TIME(120)
CROWNLESS_MAY_GO	= TIME(130)
CROWNLESS_GOES	= TIME(160)
CROWNLESS_TREMBLES	= TIME(50)
CROWNLESS_WAITS	= TIME(50)		; after the burst
CROWNLESS_AWAY	= TIME(40)
CROWNLESS_CLOSED	= 16			; rows
CROWNLESS_WAY_1	= SPEED(198)		; sines, * $400
CROWNLESS_WAY_2	= SPEED(568)
CROWNLESS_WAY_3	= SPEED(850)
CROWNLESS_WAY_4	= SPEED(1004)

; He shows this picture from now on. Seen or not is asked for elsewhere. Changes A
.macro CROWNLESS_PICTURE number
	lda #number
	sta e_frame
	PICTURE_CHANGED
.endmacro
; He trembles around e_xmark: a pixel to the right in two of four steps (one step more in e_timer). Changes A
.macro CROWNLESS_SHAKES
	.local @middle, @done
	lda e_xmark + 2
	sta e_x + 2
	inc e_timer
	lda e_timer
	and #2
	bne @middle
	lda e_xmark
	clc
	adc #PIXEL
	sta e_x
	bcc @done
	inc e_x + 2
	bra @done
@middle:
	lda e_xmark
	sta e_x
@done:
.endmacro

	ROUTINE boss_doctor
	lda e_state
	cmp #20
	beq @floor
	bcs @high
	cmp #10
	jeq @comes_down
	cmp #2
	jeq @appears
	cmp #0
	jeq @first
	cmp #11
	jcs @place
	jmp @moves
@high:	cmp #102
	jeq @away
	cmp #32
	jeq @waits
	cmp #31
	jeq @trembles
	cmp #101
	jeq @closes
	cmp #103
	jeq @opens
	jmp @rare

; State 20: on the floor
@floor:	UNLESS_TICK_FAR @place		; he stands there
	lda e_timer
	inc a
	sta e_timer
	cmp #CROWNLESS_AIMS
	beq @aims
	bcc @early
	cmp #CROWNLESS_MAY_GO + 1
	bcs @late
	cmp #CROWNLESS_THROWS
	bne :+
	jmp @throws
:	cmp #CROWNLESS_LOWERS
	bne @place
	CROWNLESS_PICTURE 0
	bra @place
@early:	lda e_hp			; hurt by more than 20 he throws at once
	clc
	adc #20
	cmp e_doctor_hp
	bpl @place
	lda #CROWNLESS_AIMS
	sta e_timer
@aims:	CROWNLESS_PICTURE 4
	FACE_PLAYER
	bra @place
@late:	cmp #CROWNLESS_GOES + 1
	bcs @goes
	lda e_hp			; ... by more than 50 he leaves at once
	clc
	adc #50
	cmp e_doctor_hp
	bpl @place
	lda #CROWNLESS_GOES + 1
	sta e_timer
@goes:	CROWNLESS_PICTURE 0
@leaves:
	lda #100
	sta e_state

	; The end of a step: the crystals circle here, most of the time they do so already. The lower words are enough: he goes on from the place that they
	; know (@mark says where he teleports to). Then he falls, when he does
@place:	lda e_y
	cmp crystal_y
	bne @new_y
	lda e_x
	cmp crystal_x
	bne @new_x
@moves:	lda e_yspeed
	bne @falls
	NEXT_OBJECT
@new_y:	sta crystal_y
	lda e_y + 2
	sta crystal_y + 2
	lda e_x
@new_x:	sta crystal_x
	lda e_x + 2
	sta crystal_x + 2
	bra @moves
@falls:	cmp #CROWNLESS_FASTEST + 1
	bmi :+
	lda #CROWNLESS_FASTEST
	sta e_yspeed
:	MOVE_BY_A e_y
	NEXT_OBJECT

; State 32: after the burst
@waits:	UNLESS_TICK_FAR @place
	inc e_timer
	lda e_timer
	cmp #CROWNLESS_WAITS + 1
	jcs @leaves
	jmp @place

; State 2: he appears, now seen, now not
@appears:
	unless_tick @same
	inc e_timer
	lda e_timer
	lsr a
	bcs @same			; it changes with every second count
	lsr a
	bcs @seen
	lda #3
	sta e_frame
	HIDE
	jmp @moves
@seen:	stz e_frame
	PICTURE_CHANGED
	SHOW
@same:	lda e_timer
	cmp #CROWNLESS_FLICKERS + 1
	jcc @moves
	lda #10
	sta e_state
	HOLD HOLD_DOWN
	lda e_y				; nobody has told the crystals yet
	jmp @new_y

; State 102: he is away
@away:	unless_tick @mark		; the crystals fly ahead
	inc e_timer
	lda e_timer
	cmp #CROWNLESS_AWAY + 1
	bcs @there
@mark:	lda e_xmark			; all four words, unasked: the lower ones may be the same 128 pixels away
	sta crystal_x
	lda e_xmark + 2
	sta crystal_x + 2
	lda e_ymark
	sta crystal_y
	lda e_ymark + 2
	sta crystal_y + 2
	jmp @moves
@there:	lda #103
	sta e_state
	lda #CROWNLESS_CLOSED
	sta e_timer
	ora #CUT_BOTH_ENDS
	sta e_doctor_cut
	THIS_HANDLE
	jsr object_cut
	CROWNLESS_PICTURE 2
	stz e_yspeed
	lda e_xmark
	sta e_x
	lda e_xmark + 2
	sta e_x + 2
	lda e_ymark
	sta e_y
	lda e_ymark + 2
	sta e_y + 2
	FACE_PLAYER
	jmp @place

; State 20, at its 80th step: a pair of shots (264) to the side to which he looks
@throws:
	CROWNLESS_PICTURE 5
	SOUND SOUND_POP
	NEW_PLAIN
	lda e_dir
	cmp #DIR_LEFT
	bne @right
	NEW_BESIDE -POS($2000), 0
	MAKE TYPE_DOCTOR_SHOT
	lda #$0400			; the second one begins half a turn away
	bra @second
@right:	stz new_dir			; DIR_RIGHT
	NEW_BESIDE POS($2000), 0
	MAKE TYPE_DOCTOR_SHOT
	lda #$0402
@second:
	sta new_dir
	MAKE TYPE_DOCTOR_SHOT
	jmp @place

; State 10
@comes_down:
	BITS_ON BIT_SHOOTABLE
	lda #3
	sta e_damage
	lda e_yspeed
	clc
	adc #CROWNLESS_FALLS
	sta e_yspeed
	lda e_touch
	bpl @not_down			; TOUCH_FLOOR
	lda #20
	sta e_state
	stz e_timer
	lda e_hp
	sta e_doctor_hp
	CROWNLESS_PICTURE 0
	FACE_PLAYER
	HOLD 0
@not_down:
	jmp @place

; State 31, and at its end the burst: 16 shots (266) all around
@trembles:
	unless_tick @still
	CROWNLESS_SHAKES
	lda e_timer
	cmp #CROWNLESS_TREMBLES + 1
	bcs @bursts
@still:	jmp @place
@bursts:
	lda #32
	sta e_state
	CROWNLESS_PICTURE 7
	SOUND SOUND_LIGHTNING
	NEW_HERE
	NEW_PLAIN
	stz e_timer			; it counts the shots here, and is 0 again behind the last one
@shot:	ldx e_timer
	lda f:@ways + 8,x
	sta new_xspeed
	lda f:@ways,x
	sta new_yspeed
	MAKE TYPE_DOCTOR_BLAST
	lda e_timer
	inc a
	inc a
	and #31
	sta e_timer
	bne @shot
	jmp @place
@ways:					; the sine of 8, 24, 40 ... 248 of 256, * $400, and a quarter more: the cosine is the sine 64 further on
	.word CROWNLESS_WAY_1, CROWNLESS_WAY_2, CROWNLESS_WAY_3, CROWNLESS_WAY_4, CROWNLESS_WAY_4, CROWNLESS_WAY_3, CROWNLESS_WAY_2, CROWNLESS_WAY_1
	.word .loword(-CROWNLESS_WAY_1), .loword(-CROWNLESS_WAY_2), .loword(-CROWNLESS_WAY_3), .loword(-CROWNLESS_WAY_4)
	.word .loword(-CROWNLESS_WAY_4), .loword(-CROWNLESS_WAY_3), .loword(-CROWNLESS_WAY_2), .loword(-CROWNLESS_WAY_1)
	.word CROWNLESS_WAY_1, CROWNLESS_WAY_2, CROWNLESS_WAY_3, CROWNLESS_WAY_4

; State 101
@closes:				; his picture closes, a row at both ends for each count
	unless_tick @shut
	lda e_timer
	inc a
	inc a
	sta e_timer
	cmp #CROWNLESS_CLOSED + 1
	bcs @gone
	pha
	ora #CUT_BOTH_ENDS
	sta e_doctor_cut
	PICTURE_CHANGED
	THIS_HANDLE
	jsr object_cut
	pla
	cmp #CROWNLESS_CLOSED
	bcc @shut
	HIDE
@shut:	jmp @place
@gone:	lda #102
	sta e_state
	stz e_timer
	stz e_doctor_cut
	lda #3
	sta e_frame
	HIDE
	RANDOM_PLACE e_xmark, 5, 35
	RANDOM_PLACE e_ymark, 5, 7
	jmp @mark

; State 103: his picture opens again
@opens:	unless_tick @shut
	lda e_timer
	dec a
	dec a
	sta e_timer
	bmi @open
	beq @open
	ora #CUT_BOTH_ENDS
	sta e_doctor_cut
	PICTURE_CHANGED
	THIS_HANDLE
	jsr object_cut
	lda e_timer
	cmp #CROWNLESS_CLOSED
	bcs :+
	SHOW
:	jmp @place
@open:	stz e_doctor_cut
	PICTURE_CHANGED
	SHOW
	BITS_ON BIT_SHOOTABLE
	lda #3
	sta e_damage
	lda e_timer2
	cmp #3
	bcs @fourth
	inc e_timer2
	lda #10
	sta e_state
	HOLD HOLD_DOWN
	jmp @place
@fourth:
	stz e_timer2
	lda #30
	sta e_state
	jmp @place

; States that last one step, and those after the fight
@rare:	cmp #100
	beq @teleports
	cmp #30
	beq @begins
	cmp #500
	jeq @beaten
	cmp #501
	jeq @beaten_shakes
	jmp @place

; State 30
@begins:
	inc e_state
	stz e_timer
	CROWNLESS_PICTURE 6
	lda e_x
	sta e_xmark
	lda e_x + 2
	sta e_xmark + 2
	BITS_ON BIT_SHOOTABLE
	jmp @trembles

; State 100
@teleports:
	inc e_state
	BITS_OFF BIT_SHOOTABLE
	stz e_damage
	stz e_timer
	SOUND SOUND_TELEPORT
	jmp @closes

; State 501
@beaten_shakes:
	unless_tick @end
	FACE_PLAYER
	lda e_frame
	cmp #8
	beq :+
	CROWNLESS_PICTURE 8
:	CROWNLESS_SHAKES
@end:	jmp @place

; State 500
@beaten:
	BITS_OFF BIT_SHOOTABLE
	lda e_frame
	cmp #6
	beq @sinks
	unless_tick @sinks
	CROWNLESS_PICTURE 6		; he may have been away
	stz e_doctor_cut
	SHOW
@sinks:	lda e_yspeed
	clc
	adc #CROWNLESS_SINKS
	sta e_yspeed
	HOLD_BY_SPEED
	lda e_touch
	bpl @end			; TOUCH_FLOOR
	lda #501
	sta e_state
	stz e_timer
	lda e_x
	sta e_xmark
	lda e_x + 2
	sta e_xmark + 2
	FACE_PLAYER
	HOLD 0
	jmp @place

; State 0
@first:	inc e_state
	lda e_y
	clc
	adc #POS($1000)
	sta e_y
	bcc :+
	inc e_y + 2
:	lda #3
	sta e_frame
	HIDE
	jmp @moves
