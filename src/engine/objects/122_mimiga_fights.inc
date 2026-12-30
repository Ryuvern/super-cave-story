; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 122
; NAME mimiga_fights
; BANK 7
; Mimiga in Curly's house that fights (type 122, made by the script): it runs at Quote and hops, falls when it is hit, and gets up again. The
; original's 0x43F4A0.
; States: 0 to 2 before the fight: new, stands, eyes shut; 10 the fight begins, 11 waits for its run, 13 sets out, 14 runs, 15 hops, 20 is hit and
; falls, 21 lies there. e_timer = steps left of 11, 14 and 21, and in 2 the steps that its eyes are shut.
; It has 1000 life at the start of each round: any other number says that a shot has hit it.
.include "shared_people.inc"
.if .not .definedmacro(jeq)
.macpack longbranch
.endif
FIGHTER_FALL	= ACCEL($20)
FIGHTER_FASTEST	= SPEED($5FF)
FIGHTER_RUNS	= ACCEL($40)
FIGHTER_SPEED	= SPEED($1FF)
FIGHTER_PICTURE	= TIME(2)
FIGHTER_SHUT	= TIME(8)
FIGHTER_LIFE	= 1000
FIGHTER_WAITS	= TIME(50)
FIGHTER_LIES	= TIME(300)
FIGHTER_LIES_MOST = TIME(400)
RUNS_FIRST	= 2			; running shows 2 to 5, and 3 and 5 are picture 0 once more
RUNS_LAST	= 5
OWN_FIELDS
OWN "fighter_picture", 2		; the original's number of the picture

	ROUTINE mimiga_fights
	lda e_state
	cmp #14
	beq @runs
	jmp @other
@far_to:
	jmp @turns
@runs:	unless_tick @pulls
	lda e_animtimer
	inc a
	cmp #FIGHTER_PICTURE + 1
	bcs @far_to
	sta e_animtimer
	lda e_timer
	beq @to_hop
	dec e_timer
@pulls:	lda e_dir
	dec a
	bne @right
	lda e_xspeed
	sec
	sbc #FIGHTER_RUNS
	bpl @fast
	cmp #.loword(-FIGHTER_SPEED)
	bcs @fast
	lda #.loword(-FIGHTER_SPEED)
	bra @fast
@to_hop:
	jmp @hops
@right:	lda e_xspeed
	clc
	adc #FIGHTER_RUNS
	bmi @fast
	cmp #FIGHTER_SPEED + 1
	bcc @fast
	lda #FIGHTER_SPEED
@fast:	sta e_xspeed
@hurt:	lda e_hp			; states 11 to 15
	cmp #FIGHTER_LIFE
	jne	@to_fall
@moves:	FALLS_ON FIGHTER_FALL, FIGHTER_FASTEST
@to_fall:
	jmp @falls

; Not 14: the carry and the zero flag are those of its comparison
@other:	bcs @flies
	cmp #11
	jne @early
@resting:
	lda e_timer			; it waits for its next run
	beq @starts
	unless_tick :+
	dec e_timer
:	jmp @hurt
@starts:
	lda #13
	sta e_state
	jmp @hurt
@flies:	cmp #15
	bne @late
	lda e_touch
	bpl @to_moves_hurt
	BITS_ON BIT_SHOOTABLE		; it has come down
	stz e_xspeed
	stz e_damage
	HOLD 0
	lda #10
	sta e_state
	bra @to_moves
@to_moves_hurt:
	jmp @hurt
@late:	cmp #21
	bne @hit
	lda e_timer			; it lies there
	beq @up
	unless_tick @to_moves
	dec e_timer
@to_moves:
	jmp @moves
@up:	BITS_ON BIT_SHOOTABLE
	lda #FIGHTER_LIFE
	sta e_hp
	jsr @round
	jmp @hurt
@hit:	cmp #20
	bne @to_moves
	lda e_touch			; hit, and falling; until it lands it still hurts
	bpl @to_moves
	stz e_xspeed
	stz e_damage
	HOLD 0
	inc e_state
	ldx #FIGHTER_LIES
	ldy #FIGHTER_LIES_MOST
	jsr random_between
	sta e_timer
; Picture 6 or 7 while it fell: it lies in the same way
	lda e_fighter_picture
	cmp #6
	beq @pose_6
	lda #9
	ldx #8
	bra @pose
@pose_6: lda #8
	ldx #7
@pose:	sta e_fighter_picture
	stx e_frame
	PICTURE_CHANGED
	bra @to_moves

@early:	cmp #10
	bcc @peaceful
	bne @chooses
	stz e_damage
	lda #FIGHTER_LIFE		; before its first round it cannot be shot
	sta e_hp
	jsr @round
	jmp	@resting
; @round: a new one: it stands and waits for up to 50 steps (state 11). Changes A, X, Y, t_1, t_3
@round:
	stz e_fighter_picture
	SHOWS_PICTURE 0
	lda #FIGHTER_WAITS + 1
	jsr random_below
	sta e_timer
	lda #11
	sta e_state
	rts
@chooses:
	cmp #13
	bne @to_moves_2
	inc e_state
	lda #FIGHTER_WAITS + 1
	jsr random_below
	sta e_timer
	FACE_PLAYER
	HOLD HOLD_ACROSS
	jmp @runs
@to_moves_2:
	jmp @moves

@peaceful:				; before the fight it stands and blinks
	dec a
	beq @open
	bmi @first
	dec a
	jne	@to_moves_3
	EYES_OPEN 1, FIGHTER_SHUT, @shut_on
	stz e_fighter_picture
@shut_on:
	jmp @moves
@first:	inc e_state
	stz e_fighter_picture
	stz e_animtimer
	SHOWS_PICTURE 0
@open:	unless_tick @looks
	CHANCE 120, 10, @shuts
	bra @looks
@to_moves_3:
	jmp @moves
@shuts:	EYES_SHUT 2
	lda #1
	sta e_fighter_picture
@looks:	WITHIN e_x, p_x, POS($4000), @to_moves_3
	lda e_y + 1
	sec
	sbc p_y + 1
	WITHIN_2 e_y, p_y, POS($2000), POS($4000), @to_moves_3
	FACE_PLAYER
	jmp @moves

@turns:	stz e_animtimer			; the next picture of its run
	lda e_fighter_picture
	inc a
	cmp #RUNS_LAST + 1
	bcc :+
	lda #RUNS_FIRST
:	sta e_fighter_picture
	asl a
	tax
	lda f:@pictures,x
	sta e_frame
	PICTURE_CHANGED
	lda e_timer
	beq @hops
	dec e_timer
	jmp @pulls
@hops:	BITS_ON BIT_SHOOTABLE
	inc e_state
	lda #RUNS_FIRST
	sta e_fighter_picture
	sta e_frame
	PICTURE_CHANGED
	sta e_damage
	lda #.loword(-LAUNCH_200_20)
	sta e_yspeed
	HOLD HOLD_ACROSS | HOLD_DOWN
	jmp @pulls
@falls:	lda #20				; a shot has hit it
	sta e_state
	lda #.loword(-LAUNCH_200_20)
	sta e_yspeed
	ldx #6
	ldy #7
	jsr random_between
	sta e_fighter_picture
	dec a
	sta e_frame
	PICTURE_CHANGED
	BITS_OFF BIT_SHOOTABLE
	HOLD_BY_SPEED
	jmp @moves
@pictures:
	.word 0, 1, 2, 0, 3, 0, 5, 6, 7, 8
