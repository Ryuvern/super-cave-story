; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 276
; NAME red_demon
; BANK 1
; BETWEEN x=demon_rest_x y=demon_rest_y
; The red demon (type 276), in the Last Cave (Hidden, room 67): it stands until it is hit or a script wakes it (0 to 2), throws three
; shots (277, states 10 and 11), jumps at Quote (20) and throws three more in the air (21), lands with a quake (22), and begins again. Beaten it falls
; (50) and turns to stone (51); a script says so. The original's 0x45CEA0. e_timer = steps in this state.
; Pictures: 0, 1 asleep, 2 crouching, 3 and 4 it throws, 5 and 6 the same in the air, 7 falling, 8 stone. demon_slopes: for FALL_NOTED.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_igor.inc"
.include "shared_between.inc"
.include "shared_gaudi.inc"
.include "shared_moves.inc"
OWN_FIELDS
OWN "demon_slopes", 2
OWN "demon_rest_x", 2
OWN "demon_rest_y", 2
SLIDES_1_LOSES	= 32767			; half of it (the factor has a sign)
SLIDES_1_ROUNDS	= 2

; new_x, new_y = where: a shot at Quote, and it shows `picture`. When there is no place for the shot, only the sound. Changes A, X, Y, new_*, o_1, t_*, w_1
.macro DEMON_THROWS picture
	PICTURE picture
	NEW_PLAIN
	jsr angle_to_player
	sta o_1
	MAKE TYPE_DEMON_SHOT
	bcs :+
	lda #SPEED($800)
	sta w_1
	lda o_1
	jsr object_throw
:	SOUND SOUND_ENERGY_SHOT
.endmacro

	ROUTINE red_demon
	FLIES_BEGINS e_demon_rest_x, e_demon_rest_y
	lda e_state
	cmp #11
	jeq @throws
	jcs @later
	cmp #2
	beq @sleeps
	jcs @wakes
	dec a
	beq @begins
	lda e_y				; 0
	sec
	sbc #POS($1000)
	sta e_y
	bcs :+
	dec e_y + 2
:	PUT_Y
@begins:
	lda #2
	sta e_state
	stz e_xspeed
	PICTURE 0
@sleeps:
	PICTURES 20, 0, 1
@looks:	lda e_shaking
	beq @stands
	lda #10
	sta e_state
@stands:				; it does not move across. It always looks at Quote
	FACE_QUOTE DIR_LEFT
@falls:	FALL_NOTED POS($20), POS($5FF), e_demon_slopes, @finish

; State 10: it is awake and can be hit. State 11: three throws; then it crouches (20)
@wakes:	inc e_state
	stz e_timer
	PICTURE 3
	BITS_ON BIT_SHOOTABLE
@throws:
	inc e_timer
	lda e_timer
	cmp #TIME(30)
	jcc @stands
	beq @shot
	cmp #TIME(34)
	beq @closes
	cmp #TIME(40)
	beq @shot
	cmp #TIME(44)
	beq @closes
	cmp #TIME(50)
	beq @shot
	cmp #TIME(54)
	beq @closes
	cmp #TIME(60) + 1
	jcc @stands
	lda #20
	sta e_state
	stz e_timer
	PICTURE 2
	bra @stands_1
@closes:
	PICTURE 3
@stands_1:
	jmp @stands
@shot:	NEW_HERE
	DEMON_THROWS 4
	jmp @stands

; A = e_state, more than 11: 20 crouches, 21 flies, 22 has landed, 50 and 51 is beaten
@later:	cmp #21
	jeq @flies
	jcc @crouches
	cmp #50
	jcs @beaten
	SLIDES SLIDES_1_LOSES, SLIDES_1_ROUNDS	; 22: landed
	inc e_timer
	lda e_timer
	cmp #TIME(22) + 1
	bcc @moves
	lda #10
	sta e_state
@moves:	MOVE_X
	jmp @stands

@waits:	jmp @stands
; State 20: it crouches, then it jumps, to Quote's side
@crouches:
	inc e_timer
	lda e_timer
	cmp #TIME(20) + 1
	bcc @waits
	inc e_state
	stz e_timer
	PICTURE 5
	lda #.loword(-POS($5FF))
	sta e_yspeed
	lda e_x				; to his side
	cmp p_x
	lda e_x + 2
	sbc p_x + 2
	bmi :+
	lda #.loword(-POS($100))
	bra @leap_goes
:	lda #POS($100)
@leap_goes:
	sta e_xspeed
	WALK_BEGINS
	NOTE_DOWN e_demon_slopes
	bra @moves

; State 21: three shots at Quote, from above its middle, at three times; behind them its picture of falling
@flies:
	inc e_timer
	lda e_timer
	cmp #TIME(30)
	bcc @lands_1
	beq @throws_down
	cmp #TIME(34)
	beq @closed
	cmp #TIME(40)
	beq @throws_down
	cmp #TIME(44)
	beq @closed
	cmp #TIME(50)
	beq @throws_down
	cmp #TIME(53) + 1
	bcc @lands
	lda #7
	cmp e_frame
	beq @lands
	bra @shows
@lands_1:
	bra @lands
@closed:
	lda #5
@shows:	sta e_frame
	PICTURE_CHANGED
	bra @lands
@throws_down:
	NEW_BESIDE 0, -POS($1400)
	DEMON_THROWS 6
; On the floor: the room shakes, and it slides on (22)
@lands:	bit e_touch
	jpl @moves			; TOUCH_FLOOR
	inc e_state
	stz e_timer
	PICTURE 2
	QUAKE TIME(10)
	SOUND SOUND_QUAKE
	jmp @moves

; State 51: it slides to a stop, as stone
@beaten:
	beq @drops
	SLIDES SLIDES_7_LOSES_50, SLIDES_7_ROUNDS_50
	lda #8
	cmp e_frame
	beq @lies
	sta e_frame
	PICTURE_CHANGED
@lies:	MOVE_X
	jmp @falls
; State 50: it hurts nobody any more, and falls. On the floor: a quake, experience of 19 and eight clouds
@drops:	BITS_OFF BIT_SHOOTABLE
	stz e_damage
	bit e_touch
	bpl @lies			; TOUCH_FLOOR
	inc e_state
	PICTURE 2
	QUAKE TIME(10)
	SOUND SOUND_BIG_CRASH
	NEW_HERE
	lda #19
	jsr exp_drop
	NEW_HERE
	lda #16
	ldx #8
	CALL_NEAR smoke_right
	jmp @lies
@finish:	FLIES_ENDS e_demon_rest_x, e_demon_rest_y
