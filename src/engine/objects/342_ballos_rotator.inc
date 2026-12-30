; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 342
; NAME ballos_rotator
; BANK 7
; BETWEEN x=eye_rest_x y=eye_rest_y states=41
; REST off
; SHARED eye_blinks 2
; One of the eight eyes with spikes that circle around Ballos (type 342; the boss's part 0 is its parent, whose state leads it). In his second form he rolls on
; them; one that is hit often enough closes. In his last form every second one opens again, and one that is hit then falls off and bounces through the room.
; States: 0 new, 10 it comes out, 11 back a little, 12 waits, 21 open and 22 closed while he rolls, 23 he goes to the middle, 30 and 31 the last form, 40
; and 41 it bounces, 1001 all burst, one after the other. He says the place on the circle in the direction's low byte and in the upper one who opens again:
; it becomes the direction, left = opens.
; The angle, the way out and what they cost: shared_ballos.inc. The original's 0x46B340. Sounds: 26 a crash, 71 it bursts.
.include "shared_ballos.inc"
.include "shared_long.inc"
.include "shared_between.inc"
OWN_FIELDS
OWN "eye_angle", 2			; 65,536 = a turn. In state 1001 what it waits for, 128 for a step
OWN "eye_far", 2			; 32 = a pixel
OWN "eye_held", 2			; state 12: HOLD is set
OWN "eye_rest_x", 2
OWN "eye_rest_y", 2
EYE_FIRST	= 192 * 8
EYE_FURTHEST	= 320 * 8
EYE_STAYS	= 304 * 8
EYE_NEAREST	= 256 * 8		; the last form
EYE_LIFE	= 1000
EYE_CLOSES	= 900
EYE_JUMPS	= POS($800)		; it bounces by the original's own speeds and is shown between two of its steps (shared_between.inc)
EYE_FALLS	= POS($20)
EYE_FASTEST	= POS($5FF)
EYE_WANDERS	= POS($100)
EYE_SHORT	= POS($1000)		; the dust: so far beside its middle ...
EYE_LONG	= POS($1800)		; ... at the side on which it touches the wall
EYE_TOUCHES	= $0600			; it touches the right wall there, the floor, the left wall and the ceiling each a quarter further
EYE_FRAME	= 215			; the most that it turns in a frame while he rolls

	.if HALF = 0
	.export rotator_circle : far
rotator_circle:
	.include "shared_ballos_circle.inc"
	.else
	.import rotator_circle : far
	.endif

; Its place on the circle around him; A = the angle. Changes A, X, Y
.macro EYE_PLACE
	CIRCLE_BEGINS rotator_circle, e_eye_far
	ldx e_parent
	.if STEPS = 50			; the original's speeds. At 60 nobody asks for them
	lda e_x
	sta o_1
	lda e_y
	sta o_2
	.endif
	CIRCLE_ADDS {f:RECORDS + r_x,x}, {f:RECORDS + r_x + 2,x}, e_x
	sty FACTOR_2
	sta e_x + 2
	CIRCLE_ADDS {f:RECORDS + r_y,x}, {f:RECORDS + r_y + 2,x}, e_y
	sta e_y + 2
	.if STEPS = 50
	lda e_x
	sec
	sbc o_1
	sta e_xspeed
	lda e_y
	sec
	sbc o_2
	sta e_yspeed
	.endif
.endmacro
; It shows this picture: 0 open, 1 blinking, 2 shut. Changes A
.macro EYE_IS picture
	.local @same
	.if picture
	lda e_frame
	cmp #picture
	beq @same
	lda #picture
	sta e_frame
	.else
	lda e_frame
	beq @same
	stz e_frame
	.endif
	PICTURE_CHANGED
@same:
.endmacro

	ROUTINE ballos_rotator
	ldx e_parent			; X = his handle, Y = his state
	lda f:RECORDS + r_state,x
	tay
	lda e_state
	cpy #BALLOS_BEATEN
	bcs @to_beaten
	cmp #31
	beq @last
	cmp #22
	jeq @closed
	cmp #21
	jeq @open
	jmp @other
@to_beaten:
	jmp @beaten

; The last form: the other way round and slower
@last:	lda e_eye_far
	cmp #EYE_NEAREST + 1
	jcs @nearer
@at:	lda e_bits
	bit #BIT_SHOOTABLE
	jeq @stays_shut
	lda e_shaking
	ora e_frame
	jne @blinks_last
	lda e_hp
	cmp #EYE_CLOSES
	jmi @off
@on:	CIRCLE_TURNS e_eye_angle, 128
@circles:
	EYE_PLACE
	NEXT_OBJECT
@stays_shut:
	EYE_IS 2
	lda e_hp
	cmp #EYE_CLOSES
	jpl @on
@off:	lda #40				; the next step lets it go; in this one it still flies as before
	sta e_state
	CIRCLE_TURNS e_eye_angle, 128
	.if STEPS = 50
	MOVE_X
	MOVE_Y
	NEXT_OBJECT
	.else
	jmp @circles
	.endif
@blinks_last:
	jsr @blink
	lda e_hp
	cmp #EYE_CLOSES
	jpl @on
	bra @off
@nearer:
	CIRCLE_STEP -8
	adc e_eye_far
	cmp #EYE_NEAREST
	bcs :+
	lda #EYE_NEAREST
:	sta e_eye_far
	jmp @at

; Rolling: closed, open
@closed:
	EYE_IS 2
	jmp @rolls
@shuts:	lda #22
	sta e_state
	BITS_OFF BIT_SHOOTABLE
	phy
	jsr @burst
	ply
	ldx e_parent
	bra @leads
@blinks:
	jsr @blink
	bra @looked
@open:	lda e_shaking
	ora e_frame
	bne @blinks
@looked:
	lda e_hp
	cmp #EYE_CLOSES
	bmi @shuts
@leads:	lda #TIME(4)			; he goes on rolling until nobody sets this any more
	sta f:RECORDS + r_own_4,x
@rolls:	cpy #401
	beq @middle
	CIRCLE_TURNS e_eye_angle, -256
	lda #EYE_TOUCHES
	sec
	sbc e_eye_angle
	and #$3FFF
	.if STEPS = 50
	beq @touches
	.else
	cmp #EYE_FRAME
	bcc @touches
	.endif
@round:	lda e_eye_angle
	jmp @circles
@middle:
	lda #23
	sta e_state
	CIRCLE_TURNS e_eye_angle, -256
	jmp @circles

; It is at the lowest place of the circle, or a quarter or two further. Dust, when it is there that he touches the wall
@touches:
	.if STEPS <> 50
	cmp #EYE_FRAME - 2
	bcc :+
	lda step50			; that far only in a frame without a tick
	bne @round
:	.endif
	lda e_eye_angle
	sec
	sbc #EYE_TOUCHES - $200
	asl a				; the quarter: 0 right wall, 1 floor, 2 left wall, 3 ceiling
	rol a
	rol a
	and #3
	tay
	lda f:RECORDS + r_dir,x		; right, left, up, down: the ceiling, the floor, the left wall, the right wall
	beq @right
	cmp #3
	bne @wall_known
	lda #0
	bra @wall_known
@right:	lda #3
@wall_known:
	sty o_1
	cmp o_1
	bne @round
	NEW_PLAIN
	lda o_1
	jeq @right_wall
	cmp #2
	jeq @left_wall
	jcs @ceiling
	NEW_BESIDE EYE_SHORT, EYE_LONG
	MAKE TYPE_CLOUD
	NEW_BESIDE -EYE_SHORT, EYE_LONG
@dust:	MAKE TYPE_CLOUD
@crash:	SOUND SOUND_QUAKE
	jmp @round
@left_wall:
	NEW_BESIDE -EYE_LONG, EYE_SHORT
	MAKE TYPE_CLOUD
	NEW_BESIDE -EYE_LONG, -EYE_SHORT
	jmp @dust
@right_wall:
	NEW_BESIDE EYE_LONG, EYE_SHORT
	MAKE TYPE_CLOUD
	NEW_BESIDE EYE_LONG, -EYE_SHORT
	jmp @dust
@ceiling:
	NEW_BESIDE EYE_SHORT, -EYE_LONG
	MAKE TYPE_CLOUD
	NEW_BESIDE -EYE_SHORT, -EYE_LONG
	MAKE TYPE_CLOUD
	NEW_BESIDE -EYE_SHORT, -EYE_LONG
	NEW_PLAIN
	MAKE TYPE_BALLOS_SKULL		; a skull falls
	jmp @crash

; @blink: it shakes: two steps the one picture, two the other. All eyes that shake count one number, as in the original. Keeps X, Y. Changes A
@blink:	lda e_shaking
	beq @calm
	unless_tick @known
	lda eye_blinks
	inc a
	sta eye_blinks
	and #2
	beq @calm
	EYE_IS 1
@known:	rts
@calm:	EYE_IS 0
	rts
; @burst: 32 clouds around it, up to 16 pixels away, and the sound. Changes A, X, Y, t_*, new_*
@burst:	NEW_HERE
	lda #16
	ldx #32
	CALL_NEAR smoke_right
	SOUND SOUND_CRASH
	rts

; A = e_state, any but 21, 22 and 31
@other:	cmp #23
	beq @quick
	cmp #41
	jeq @bounces
	jcs @beaten
	cmp #40
	jeq @falls_off
	cmp #12
	jeq @waits
	cmp #10
	jeq @comes
	jcc @first
	cmp #11
	jeq @back
	cmp #20
	beq @opens
	cmp #30
	beq @form
	NEXT_OBJECT

; State 23: he goes to the middle, and they circle fast
@quick:	EYE_IS 2
	cpy #420
	bne :+
	lda #30
	sta e_state
:	CIRCLE_TURNS e_eye_angle, -512
	jmp @circles
@opens:	inc e_state			; he begins to roll
	lda #BIT_SHOOTABLE
	tsb e_bits
	lda #EYE_LIFE
	sta e_hp
	HOLD HOLD_ACROSS | HOLD_DOWN
	ldx e_parent
	jmp @open
; State 30: the last form begins. Only those that open again can be hit
@form:	inc e_state
	lda #EYE_LIFE
	sta e_hp
	lda #10
	sta e_damage
	lda e_dir
	cmp #DIR_LEFT
	bne :+
	lda #BIT_SHOOTABLE
	tsb e_bits
:	jmp @last

; State 0: its place on the circle and whether it opens again, from the number in its direction
@first:	lda #10
	sta e_state
	lda e_dir			; the original's 0, 1, 2 are 1, 2, 0 here
	cmp #3
	bcs :+
	dec a
	bpl :+
	lda #2
:	pha
	xba
	and #$FF00
	sta e_eye_angle
	pla
	and #$FF00
	beq :+
	lda #DIR_LEFT ^ DIR_RIGHT
:	eor #DIR_LEFT			; left when nothing was there
	sta e_dir
	lda #EYE_FIRST
	sta e_eye_far
	lda #14
	sta e_damage
	inc e_eye_held
	HOLD HOLD_ACROSS | HOLD_DOWN
@comes:	lda e_eye_far
	cmp #EYE_FURTHEST
	bcs @out
	CIRCLE_STEP 64
	adc e_eye_far
	cmp #EYE_FURTHEST
	bcc @goes
	lda #EYE_FURTHEST
@goes:	sta e_eye_far
	lda e_eye_angle
	jmp @circles
@back:	lda e_eye_far
	cmp #EYE_STAYS + 1
	bcc @out
	CIRCLE_STEP -32
	adc e_eye_far
	cmp #EYE_STAYS
	bcs @goes
	lda #EYE_STAYS
	bra @goes
@out:	inc e_state
	lda e_eye_angle
	jmp @circles

; State 12: it stands where it is until he begins to roll
@waits:	cpy #311
	bne :+
	lda #20
	sta e_state
:	lda e_x
	sta o_3
	lda e_y
	sta o_4
	lda e_eye_angle
	EYE_PLACE			; he may still move
	lda e_x
	cmp o_3
	bne @moves
	lda e_y
	cmp o_4
	bne @moves
	lda e_eye_held
	beq @end
	stz e_eye_held
	HOLD 0
@end:	NEXT_OBJECT
@moves:	lda e_eye_held
	bne @end
	inc e_eye_held
	HOLD HOLD_ACROSS | HOLD_DOWN
	NEXT_OBJECT

; It falls off and bounces from wall to wall, from the first floor on away from Quote
@falls_off:
	inc e_state
	stz e_xspeed
	stz e_yspeed
	EYE_IS 2
	lda #5
	sta e_damage
	HOLD HOLD_DOWN			; straight down until it hits something
	BITS_OFF BIT_NO_WALLS | BIT_SHOOTABLE
	jsr @burst
@bounces:
	FLIES_BEGINS e_eye_rest_x, e_eye_rest_y
	bit e_touch
	bvc :+
	lda #EYE_WANDERS
	sta e_xspeed
	HOLD HOLD_ACROSS | HOLD_DOWN
:	lda e_touch
	lsr a
	bcc :+
	lda #.loword(-EYE_WANDERS)
	sta e_xspeed
	HOLD HOLD_ACROSS | HOLD_DOWN
:	bit e_touch
	bpl @flies
	lda e_xspeed
	bne @floor_hit
	RIGHT_OF_PLAYER
	lda #EYE_WANDERS
	bcs @away
	lda #.loword(-EYE_WANDERS)
@away:	sta e_xspeed
	HOLD HOLD_ACROSS | HOLD_DOWN
@floor_hit:
	SOUND SOUND_QUAKE
	lda #.loword(EYE_FALLS - EYE_JUMPS)
	bra @up
@flies:	lda e_yspeed
	clc
	adc #EYE_FALLS
	cmp #EYE_FASTEST + 1
	bmi @up
	lda #EYE_FASTEST
@up:	sta e_yspeed
	MOVE_Y
	MOVE_X
	FLIES_ENDS e_eye_rest_x, e_eye_rest_y, FREE

; He is beaten: it stands still, blinks and bursts when its turn comes
@beaten:
	lda e_state
	cmp #1001
	jeq @counts
	jcs @end
	LAST_PART e_x, e_eye_rest_x
	LAST_PART e_y, e_eye_rest_y
	lda #1001
	sta e_state
	stz e_xspeed
	stz e_yspeed
	stz e_damage
	stz e_exp
	BITS_OFF BIT_NO_WALLS | BIT_SHOOTABLE
	FLIES_NO_MORE
	HOLD 0
	lda e_eye_angle			; a quarter of its place on the circle, in steps
	lsr a
	lsr a
	and #$FF80
	sta e_eye_angle
	EYE_IS 0
@counts:
	lda e_eye_angle
	beq @bursts
	unless_tick @still
	lda e_eye_angle
	sec
	sbc #128
	sta e_eye_angle
	xba
	and #1
	cmp e_frame
	beq @still
	sta e_frame
	PICTURE_CHANGED
@still:	NEXT_OBJECT
@bursts:
	jsr @burst
	OBJECT_VANISHES
