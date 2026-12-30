; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 274
; NAME droll
; BANK 4
; BETWEEN x=droll_rest_x y=droll_rest_y
; Droll (type 274), a tall one of the Plantation (room 56): it stands and looks at Quote. When it is hit it leaps, away from its place and back in turn,
; throws a shot (273) from the top of its leap and comes down. The original's 0x45C750.
; States: 0 its first step, 1 it begins to stand, 2 it stands and breathes, 10 and 11 it crouches before the leap, 12 it leaps, 13 it crouches behind it.
; e_xmark = its place, from its first step on. e_timer2 = it has thrown in this leap. e_timer = steps of its crouch before (11) and behind (13).
; e_animtimer = steps with this picture of its breath. Pictures: 0 and 1 breath, 2 crouches, then DROLL_IN_LEAP, DROLL_WITH_ARM, DROLL_IN_FALL.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_people.inc"
.include "shared_between.inc"
OWN_FIELDS
OWN "droll_rest_x", 2
OWN "droll_rest_y", 2
DROLL_FALL	= POS($55)
DROLL_FASTEST	= POS($5FF)
DROLL_LEAPS	= POS($600)
DROLL_ACROSS	= POS($200)
DROLL_BREATHES	= TIME(40)
DROLL_CROUCHES	= TIME(10)
DROLL_DROPS	= POS($200)		; faster than this it shows the picture of its fall
DROLL_THROWS	= SPEED($800)		; its shot is one of the engine's own way
DROLL_HAND	= POS($1400)		; so far above its middle
DROLL_IN_LEAP	= 6			; pictures
DROLL_WITH_ARM	= 7
DROLL_IN_FALL	= 3

; Two rare ways of state 2, before the routine, so that its short branches reach them: the other picture of its breath, and it is hit
droll_picture:
	stz e_animtimer
	lda e_frame
	eor #1
	sta e_frame
	PICTURE_CHANGED
	jmp droll_breathes
droll_hit:
	lda #10
	sta e_state
	jmp droll_stands

	ROUTINE droll
	FLIES_BEGINS e_droll_rest_x, e_droll_rest_y
	lda e_state
	cmp #2
	beq droll_looks
	jmp droll_others
; State 2, most of the time
droll_looks:
	FACE_PLAYER
	lda e_animtimer
	cmp #DROLL_BREATHES
	bcc :+
	jmp droll_picture
:	inc e_animtimer
droll_breathes:
	lda e_shaking
	beq droll_stands
	jmp droll_hit
; The end of nearly every state: it falls, or stands on its floor
droll_stands:
	FALL_AND_HOLD DROLL_FALL, DROLL_FASTEST
	jmp droll_finish

; Once in a leap, when it begins to fall: a shot at Quote, from above its middle
droll_throws:
	inc e_timer2
	lda #DROLL_WITH_ARM
	sta e_frame
	PICTURE_CHANGED
	NEW_BESIDE 0, -DROLL_HAND
	NEW_PLAIN
	MAKE TYPE_DROLL_SHOT
	bcs @full
	phx
	lda #DROLL_THROWS
	sta w_1
	jsr angle_to_player
	plx
	jsr object_throw
@full:	SOUND SOUND_ENERGY_SHOT
	bra droll_lands
; State 12: in the air. It throws at the top, and shows its fall when it is fast
droll_leaps:
	lda e_yspeed
	dec a
	bmi droll_lands			; it rises
	ldx e_timer2
	beq droll_throws
	cmp #DROLL_DROPS
	bcc droll_lands
	lda e_frame
	cmp #DROLL_IN_FALL
	beq droll_lands
	lda #DROLL_IN_FALL
	sta e_frame
	PICTURE_CHANGED
; It goes on across, or it is on the floor: the crouch behind the leap
droll_lands:
	bit e_touch
	bmi @floor
	MOVE_X
	jmp droll_stands
@floor:	lda #13
	sta e_state
	stz e_timer
	lda #2
	sta e_frame
	PICTURE_CHANGED
	stz e_xspeed
	HOLD 0
	jmp droll_stands

; A = e_state, any but 2
droll_others:
	cmp #12
	beq droll_leaps
	cmp #11
	beq @crouches
	cmp #13
	beq @rises
	cmp #10
	beq @begins
	dec a
	beq @first
	inc a
	bne @stands
	lda e_y				; its first step: eight pixels up, for its picture is as tall
	sec
	sbc #POS($1000)
	sta e_y
	PUT_Y
	bcs :+
	dec e_y + 2
:	lda e_x
	sta e_xmark
	lda e_x + 2
	sta e_xmark + 2
@first:	stz e_xspeed
	lda #2
	sta e_state
	stz e_frame
	PICTURE_CHANGED
	jmp droll_looks

; State 13: when it has crouched long enough it stands up again
@rises:
	inc e_timer
	lda e_timer
	cmp #DROLL_CROUCHES + 1
	bcc @stands
	lda #1
	sta e_state
@stands:
	jmp droll_stands

; State 10 and 11: it crouches, and leaps with the 11th step
@begins:
	inc e_state
	lda #2
	sta e_frame
	PICTURE_CHANGED
	stz e_timer
@crouches:
	inc e_timer
	lda e_timer
	cmp #DROLL_CROUCHES + 1
	bcc @stands
	inc e_state
	lda #DROLL_IN_LEAP
	sta e_frame
	PICTURE_CHANGED
	lda #.loword(-DROLL_LEAPS)
	sta e_yspeed
	stz e_timer2
	HOLD HOLD_ACROSS | HOLD_DOWN
	lda e_x				; towards its place, and away from it when it stands there
	cmp e_xmark
	lda e_x + 2
	sbc e_xmark + 2
	bmi @right
	lda #.loword(-DROLL_ACROSS)
	bra :+
@right:	lda #DROLL_ACROSS
:	sta e_xspeed
	MOVE_X
	jmp droll_stands
droll_finish:	FLIES_ENDS e_droll_rest_x, e_droll_rest_y
