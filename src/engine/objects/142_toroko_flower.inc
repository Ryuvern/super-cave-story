; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 142
; NAME toroko_flower
; BANK 4
; Red flower (type 142) that a block of Toroko (141) has become: it falls, waits, then it jumps at him again and again. The original's 0x443EC0.
; States: 10 begins to wait, 11 waits, 12 gets up, 20 in the air, 21 has landed. It begins in state 20 as a block that still falls. e_timer = steps
; in this state, e_animtimer = of its picture when it gets up.
.include "shared_far.inc"
.include "shared_moves.inc"
FLOWER_FALL	= ACCEL($40)
FLOWER_FASTEST	= SPEED($5FF)
FLOWER_JUMPS	= SPEED($200)
FLOWER_TURNS	= SPEED($80)
FLOWER_SPRITE	= 169
	OWN_FIELDS
	OWN "flower_blooms", 2		; it has its own sprite and not that of the block

	ROUTINE toroko_flower
	lda e_state
	cmp #11
	FAR_BNE @others
@waits:	unless_tick @falls
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(30) + 1
	bcc @falls
	lda #12
	sta e_state
	lda #1
	sta e_frame
	PICTURE_CHANGED
	stz e_animtimer
@falls:	FALL_HOLDS FLOWER_FALL, FLOWER_FASTEST
	lda e_xspeed
	beq :+
	MOVE_BY_A e_x
:	NEXT_OBJECT

@others:
	cmp #20
	FAR_BEQ @flies
	cmp #12
	beq @gets_up
	cmp #21
	beq @landed
	cmp #10
	FAR_BNE @falls			; no state of its own
	inc e_state
	stz e_frame
	PICTURE_CHANGED
	stz e_timer
	jmp @waits

@landed:
	UNLESS_TICK_FAR @falls
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(10) + 1
	FAR_BCC @falls
	lda #10
	sta e_state
	stz e_frame
	PICTURE_CHANGED
	jmp @falls

@gets_up:
	UNLESS_TICK_FAR @falls
	lda e_animtimer
	inc a
	cmp #TIME(8) + 1
	bcs :+
	sta e_animtimer
	jmp @falls
:	stz e_animtimer
	inc e_frame
	PICTURE_CHANGED
	lda e_frame
	cmp #3
	FAR_BNE @falls
	lda #20
	sta e_state
	lda #.loword(-LAUNCH_200_40)
	sta e_yspeed
	ldx #.loword(-FLOWER_JUMPS)
	RIGHT_OF_PLAYER
	bcs :+
	ldx #FLOWER_JUMPS
:	stx e_xspeed
	HOLD HOLD_ACROSS | HOLD_DOWN
	jmp @falls

@flies:	lda e_flower_blooms
	beq @blooms
@known:	ldx #3				; it turns over when it comes down
	lda e_yspeed
	cmp #.loword(-FLOWER_TURNS + 1)
	bmi :+
	inx
:	cpx e_frame
	beq :+
	stx e_frame
	PICTURE_CHANGED
:	bit e_touch
	FAR_BPL @falls
	lda #2
	sta e_frame
	PICTURE_CHANGED
	lda #21
	sta e_state
	stz e_timer
	stz e_xspeed
	HOLD 0
	SOUND SOUND_LANDS
	jmp @falls
@blooms:
	inc e_flower_blooms
	SPRITE FLOWER_SPRITE
	lda e_yspeed			; a block can fly upwards faster than a flower
	cmp #.loword(-FLOWER_FASTEST - FLOWER_FALL)
	bpl @known
	lda #.loword(-FLOWER_FASTEST - FLOWER_FALL)
	sta e_yspeed
	bra @known
