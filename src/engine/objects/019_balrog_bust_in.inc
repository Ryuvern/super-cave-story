; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 19
; NAME balrog_bust_in
; BANK 1
; Balrog breaks in through the door of the Shack (type 19): a small hop, he straightens up and stands, and now and then his eyes are shut. Soon the
; script makes a standing one (12) of him. The original's 0x42A490. Frames: 3 in the air, 2 bent, 0 standing, 4 eyes shut.
; States: 0 new, 1 hops, 2 bent from the landing, 3 stands, 4 has his eyes shut. e_timer = steps in 2 and 4.
.include "shared_chance.inc"
.include "shared_far.inc"
BUST_FALL	= ACCEL($10)
BUST_HOP	= LAUNCH_100_10
BUST_FASTEST	= SPEED($5FF)
BUST_BENT	= TIME(16)
BUST_BLINKS	= TIME(16)
BUST_SINKS	= POS($1400)

	ROUTINE balrog_bust_in
	lda e_state
	cmp #3
	jne @other
	unless_tick @stands
	RANDOM_IS 101, 0, @shuts
@stands:
	lda e_xspeed
	ora e_yspeed
	bne @moves
	NEXT_OBJECT
@shuts:	lda #4
	sta e_state
	sta e_frame
	stz e_timer
	PICTURE_CHANGED
	bra @stands
@moves:	LIMIT e_yspeed, BUST_FASTEST
	lda e_xspeed
	beq :+
	MOVE_BY_A e_x
:	MOVE_Y
	NEXT_OBJECT

; The carry is set for every state above 3; only 4 is one of its own
@other:	jcs @blinks
	dec a
	jmi @first
	jeq @hops
	unless_tick @stands_too
	lda e_timer			; 2: bent from the landing
	inc a
	sta e_timer
	cmp #BUST_BENT + 1
	bcc @stands_too
	inc e_state
	stz e_animtimer
	bra @opens
@blinks:
	cmp #4
	bne @stands_too
	unless_tick @stands_too
	lda e_timer
	inc a
	sta e_timer
	cmp #BUST_BLINKS + 1
	bcc @stands_too
	dec e_state
@opens:	stz e_frame
	PICTURE_CHANGED
@stands_too:
	jmp @stands

; The door breaks: sixteen clouds, two sounds and a quake
@first:	NEW_HERE
	lda #12
	tay
	ldx #16				; clouds, up to 12 pixels to each side and up or down
	jsr smoke_thrown
	lda e_y
	clc
	adc #BUST_SINKS
	sta e_y
	bcc :+
	inc e_y + 2
:	inc e_state
	lda #3
	sta e_frame
	PICTURE_CHANGED
	HOLD HOLD_DOWN
	lda #.loword(-BUST_HOP)
	sta e_yspeed
	SOUND SOUND_BREAK
	QUAKE 30
	SOUND SOUND_QUAKE
; He lands only while he falls: on his way up the floor does not count
@hops:	lda e_yspeed
	clc
	adc #BUST_FALL
	sta e_yspeed
	beq @hop
	bmi @hop
	bit e_touch
	bmi @lands
@hop:	jmp @moves
@lands:
	lda #2
	sta e_state
	sta e_frame
	stz e_timer
	PICTURE_CHANGED
	HOLD 0
	QUAKE 30
	SOUND SOUND_QUAKE
	jmp @moves
