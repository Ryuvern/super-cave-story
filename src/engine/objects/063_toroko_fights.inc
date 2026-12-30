; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 63
; NAME toroko_fights
; BANK 1
; BETWEEN x=torof_rest_x y=torof_rest_y
; Toroko attacks Quote in the Shack (type 63): she jumps out, runs to and fro, and falls over when she is hit. The original's 0x4336C0.
; States: 0 new, 1 jumps out, 2 begins to run, 3 runs, 4 falls, 5 lies on the floor. e_timer = steps in this state; it goes on from 3 to 4.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_people.inc"
.include "shared_between.inc"
OWN_FIELDS
OWN "torof_rest_x", 2
OWN "torof_rest_y", 2
OWN "torof_falls", 2			; at 60 steps: not 0 = her first jump has once come down, and walls count from then on
TOROKO_F_FALL	= POS($40)
TOROKO_F_FASTEST = POS($5FF)
TOROKO_F_UP	= POS($400)
TOROKO_F_HOPS	= POS($100)
TOROKO_F_PULL	= POS($40)
TOROKO_F_LIMIT	= POS($400)
TOROKO_F_PACE	= TIME(2)
TOROKO_F_TURNS	= TIME(50)		; she turns in the 51st step, then in every 11th
TOROKO_F_AGAIN	= TIME(40)
TOROKO_F_OPEN	= TIME(35)		; from then on she can be shot

	ROUTINE toroko_fights
	FLIES_BEGINS e_torof_rest_x, e_torof_rest_y
	lda e_state
	cmp #3
	jne @other
; 3: a pull to the side that she looks to; now and then she turns, and her speed with her. After 35 steps a shot can hit her
@runs:
	ANIMATE TOROKO_F_PACE, 0, 3
	lda e_timer
	inc a
	sta e_timer
	cmp #TOROKO_F_TURNS + 1
	bcs @turns
	cmp #TOROKO_F_OPEN + 1
	bcc @pulls
@open:	BITS_ON BIT_SHOOTABLE
@pulls:	lda e_dir
	cmp #DIR_LEFT
	bne @right
	PUSH e_xspeed, -TOROKO_F_PULL, TOROKO_F_LIMIT
	bra @hurt
@turns:	lda #TOROKO_F_AGAIN
	sta e_timer
	lda #0
	sec
	sbc e_xspeed
	sta e_xspeed
	lda e_dir
	cmp #DIR_LEFT
	beq :+
	lda #DIR_LEFT
	bra @side_known
:	lda #DIR_RIGHT
@side_known:
	sta e_dir
	PICTURE_CHANGED
	bra @open
@right:	PUSH e_xspeed, TOROKO_F_PULL, TOROKO_F_LIMIT
@hurt:	lda e_shaking
	beq @falls
	jmp @beaten
@falls:	FALLS_ON TOROKO_F_FALL, TOROKO_F_FASTEST, @finish
; A shot has hit her: up she flies, and nothing hurts her or him any more
@beaten:
	inc e_state
	lda #4
	sta e_frame
	PICTURE_CHANGED
	lda #.loword(-TOROKO_F_UP)
	sta e_yspeed
	HOLD HOLD_ACROSS | HOLD_DOWN
	BITS_OFF BIT_SHOOTABLE
	stz e_damage
	jmp @falls

@other:	cmp #0
	beq @first
	cmp #1
	beq @jumps
	cmp #2
	jeq @begins
	cmp #4
	jeq @tumbles
	cmp #5
	beq @lies
	jmp @limits			; no state of its own
@lies:	SHOWS_PICTURE 5
	lda e_xspeed
	beq @down
	stz e_xspeed
	HOLD 0
@down:	jmp @falls
@first:	inc e_state
	stz e_timer
	stz e_animtimer
	lda #.loword(-TOROKO_F_UP)
	sta e_yspeed
	HOLD HOLD_ACROSS | HOLD_DOWN
@jumps:	lda e_yspeed			; the walls stop her only when she falls
	bmi @flies
	beq @flies
	.if STEPS <> 50
	sta e_torof_falls
	.endif
	lda e_bits
	and #BIT_NO_WALLS
	beq @flies
	BITS_OFF BIT_NO_WALLS
@flies:	AHEAD TOROKO_F_HOPS
	sta e_xspeed
	ANIMATE TOROKO_F_PACE, 0, 3
@lands:	CAME_DOWN @landed
@limits:
	LIMIT e_xspeed, TOROKO_F_LIMIT
	jmp @falls
@landed:
	inc e_state
	bra @limits
@begins:
	inc e_state
	stz e_timer
	stz e_frame
	stz e_animtimer
	PICTURE_CHANGED
	jmp @runs
; 4: up and down again, to the side that she looks to; then she lies there and can be talked to
@tumbles:
	ldx e_xspeed
	AHEAD TOROKO_F_HOPS
	sta e_xspeed
	txa
	bne :+
	HOLD_BY_SPEED			; a script may begin here
:	CAME_DOWN @floor
	jmp @falls
@floor:	inc e_state
	BITS_ON BIT_TALK_EVENT
	jmp @falls
@finish:
	.if STEPS <> 50
	lda e_state			; the first jump: no walls count until she falls
	dec a
	bne @walls
	lda e_torof_falls
	beq @shown
@walls:	.endif
	FLIES_ENDS e_torof_rest_x, e_torof_rest_y, , @shown
