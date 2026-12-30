; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 9
; NAME balrog_drop_in
; BANK 1
; SPRITES 132 195
; Balrog falls through the ceiling, lands, straightens up and stands (type 9). The original's 0x428260. Scripts make him where he comes to a scene from
; above (Gum Room, Sand Zone, the Power Room and others), and then they make another type of him.
; States: 0 new, 1 falls, 2 bent from the landing, 3 stands. Frames: 3 in the air, 2 bent, 0 standing. e_timer2 = steps that he fell through everything.
; In the Gum Room his pictures are greenish (sprite 195): the room's table of pictures has that one at the place of 132.
.include "shared_far.inc"
DROP_FALL	= ACCEL($20)
DROP_FASTEST	= SPEED($5FF)
DROP_FREE	= TIME(40)
DROP_BENT	= TIME(16)

	ROUTINE balrog_drop_in
	lda e_state
	dec a
	jeq @falls
	dec a
	bne @other
	unless_tick @stands
	lda e_timer			; bent from the landing
	inc a
	sta e_timer
	cmp #DROP_BENT + 1
	bcc @stands
	inc e_state
	stz e_frame
	PICTURE_CHANGED
	stz e_animtimer
@stands:
	lda e_xspeed
	ora e_yspeed
	bne @moves
	NEXT_OBJECT
@moves:	LIMIT e_yspeed, DROP_FASTEST
	MOVE_X
	MOVE_Y
	NEXT_OBJECT

@other:	inc a
	bpl @stands			; 3: he stands
	inc e_state
	lda #3
	sta e_frame
	PICTURE_CHANGED
	HOLD HOLD_DOWN
@falls:	lda e_timer2
	cmp #DROP_FREE
	bcs @walls
	unless_tick @pull
	inc e_timer2			; so long no wall stops him: he comes through the ceiling
	bra @pull
; From now on walls count for him, and he pushes Quote aside (BIT_SOFT). Done once: both bits together say that it is
@walls:	lda e_bits
	and #BIT_NO_WALLS | BIT_SOFT
	cmp #BIT_SOFT
	beq @pull
	BITS_OFF BIT_NO_WALLS
	BITS_ON BIT_SOFT
@pull:	lda e_yspeed
	clc
	adc #DROP_FALL
	cmp #DROP_FASTEST + 1
	bmi :+
	lda #DROP_FASTEST
:	sta e_yspeed
	bit e_touch
	bmi @lands			; TOUCH_FLOOR
@down:	lda e_xspeed
	beq :+
	MOVE_BY_A e_x
:	MOVE_Y
	NEXT_OBJECT

; Smoke, a quake and state 2. In this step he moves on by the speed that he has
@lands:
	NEW_HERE
	lda #12
	tay
	; four clouds, up to 12 pixels from his middle, to each side and up or down
	ldx #4
	jsr smoke_thrown
	lda #2
	sta e_state
	sta e_frame
	PICTURE_CHANGED
	stz e_timer
	HOLD 0
	QUAKE 30
	SOUND SOUND_QUAKE
	jmp @down
