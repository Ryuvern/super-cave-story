; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 118
; NAME curly_boss
; BANK 4
; Curly in the fight (type 118): she walks at him, charges her gun and fires eight shots (123); a missile that bursts lets her hide behind her
; shield. The original's 0x43E9B0. Where: her house in the Sand Zone; she stands alone in her room.
; States: 0 new, 1 only talks, 10 begins a round, 11 stands, 13 sets out, 14 walks, 20 charges, 21 fires, 30 hides. e_timer = steps in this state,
; or left of it. Pictures: 8 is the original's 7, 7 its 8: the shield.
.include "shared_far.inc"
.include "shared_moves.inc"
.include "shared_gaudi.inc"
CURLY_FALL	= ACCEL($20)
CURLY_FALLS_MOST	= SPEED($5FF)
CURLY_RUNS	= ACCEL($40)
CURLY_RUNS_MOST	= SPEED($1FF)

; CURLY_LOOKS: she turns to him: to the left only when he is on the left for sure
; Changes: A, X.
.macro CURLY_LOOKS
	ldx #DIR_LEFT
	RIGHT_OF_PLAYER
	bcs :+
	ldx #DIR_RIGHT
:	stx e_dir
	PICTURE_CHANGED
.endmacro

	ROUTINE curly_boss
	lda e_state
	FAR_BEQ @first
	cmp #14
	FAR_BEQ @walks
	cmp #21
	FAR_BEQ @fires
	cmp #20
	FAR_BEQ @charges
	cmp #30
	FAR_BEQ @hides
	cmp #11
	FAR_BEQ @stands
	cmp #13
	FAR_BEQ @sets_out
	cmp #10
	FAR_BEQ @begins
@falls:	FALL_HOLDS CURLY_FALL, CURLY_FALLS_MOST
	lda e_xspeed
	beq :+
	MOVE_BY_A e_x
:	NEXT_OBJECT

@first:	inc e_state			; she only talks, until the script gives her state 10
	stz e_frame
	PICTURE_CHANGED
	stz e_animtimer
	jmp @falls
@begins:
	lda #11
	sta e_state
	jsr @waits
	stz e_frame
	CURLY_LOOKS
	BITS_ON BIT_SHOOTABLE
	BITS_OFF BIT_STOPS_SHOTS
@stands:
	unless_tick @missiles
	lda e_timer
	bne @counts
	lda #13
	sta e_state
	bra @missiles
@counts:
	dec e_timer
@missiles:				; in the states 11 to 21: does one burst?
	lda f:missile_bursting
	FAR_BEQ @falls
	lda #30
	sta e_state
	stz e_timer
	lda #8
	sta e_frame
	PICTURE_CHANGED
	BITS_OFF BIT_SHOOTABLE
	BITS_ON BIT_STOPS_SHOTS
	lda e_xspeed
	FAR_BEQ @falls
	stz e_xspeed
	HOLD_BY_SPEED
	jmp @falls

; @waits: e_timer = random(50, 100) steps. Changes A, X, Y, t_1, t_3
@waits:	lda #100 - 50 + 1		; random(50, 100)
	jsr random_below
	clc
	adc #TIME(50)
	sta e_timer
	rts

@sets_out:
	lda #14
	sta e_state
	lda #3
	sta e_frame
	jsr @waits
	CURLY_LOOKS			; and goes on in this way, wherever he is
	HOLD_ON HOLD_ACROSS
@walks:	lda e_dir
	cmp #DIR_LEFT
	bne @right
	lda e_xspeed
	sec
	sbc #CURLY_RUNS
	cmp #.loword(-CURLY_RUNS_MOST)
	bpl @runs
	lda #.loword(-CURLY_RUNS_MOST)
	bra @runs
@right:	lda e_xspeed
	clc
	adc #CURLY_RUNS
	cmp #CURLY_RUNS_MOST + 1
	bmi @runs
	lda #CURLY_RUNS_MOST
@runs:	sta e_xspeed
	unless_tick @walked
	lda e_animtimer
	inc a
	cmp #TIME(2) + 1
	bcc @same
	lda e_frame
	inc a
	cmp #7
	bcc :+
	lda #3
:	sta e_frame
	PICTURE_CHANGED
	lda #0
@same:	sta e_animtimer
	lda e_timer
	beq @loads
	dec e_timer
@walked:
	jmp @missiles
@loads:	BITS_ON BIT_SHOOTABLE
	lda #20
	sta e_state
	SOUND SOUND_GUN_CHARGES
	jmp @missiles

@charges:				; only now she turns to him
	FACE_PLAYER
	SLIDES SLIDES_8_LOSES, SLIDES_8_ROUNDS
	unless_tick @charged
	lda e_frame
	inc a
	cmp #2
	bcc :+
	lda #0
:	sta e_frame
	PICTURE_CHANGED
	lda e_timer
	inc a
	cmp #TIME(50) + 1
	bcc :+
	lda #21
	sta e_state
	lda #0
:	sta e_timer
@charged:
	jmp @missiles

@fires:	UNLESS_TICK_FAR @missiles		; in every fourth step
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(30) + 1
	bcc :+
	ldx #10
	stx e_state
:	and #TIME(4) - 1
	cmp #1
	FAR_BNE @fired
	stz new_xspeed
	stz new_yspeed
	stz new_parent
	stz e_frame
	PICTURE_CHANGED
; To her side when he is there, else up
	lda e_dir
	cmp #DIR_LEFT
	bne @fires_right
	lda e_x				; is he behind her?
	cmp p_x
	lda e_x + 2
	sbc p_x + 2
	bmi @fires_up
	NEW_BESIDE -$1000, $800
	lda #DIR_LEFT
	sta new_dir
	MAKE TYPE_CURLY_BOSS_SHOT
	inc e_x + 1			; each shot pushes her back, a pixel
	inc e_x + 1
	bra @fired
@fires_right:
	tax
	bne @beside			; (no direction of its own)
	RIGHT_OF_PLAYER
	bcs @fires_up
@beside:
	NEW_BESIDE $1000, $800
	stz new_dir
	MAKE TYPE_CURLY_BOSS_SHOT
	dec e_x + 1
	dec e_x + 1
	bra @fired
@fires_up:
	NEW_BESIDE 0, -$1000
	lda #DIR_UP
	sta new_dir
	MAKE TYPE_CURLY_BOSS_SHOT
	lda #2
	sta e_frame
@fired:	lda e_state
	cmp #10
	FAR_BNE @missiles
	jmp @falls

@hides:	unless_tick @hidden
	lda #8 + 7			; the shield flickers
	sec
	sbc e_frame
	sta e_frame
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(30) + 1
	bcc :+
	lda #10
	sta e_state
	stz e_frame
:	PICTURE_CHANGED
@hidden:
	jmp @falls
