; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 24
; NAME critter_power
; BANK 1
; BETWEEN x=power_rest_x y=power_rest_y
; The big critter of Grasstown (type 24): it gets up when it sees the player, jumps high, flies after him for 100 steps, and falls on
; him with 12 points of damage; the ground shakes when it lands. The original's 0x42ABD0.
; States: 0 new, 1 on the ground, asleep or watching, 2 it crouches before the jump, 3 it jumps, 4 it flies, 5 it falls on him.
; Sounds: 108 jump, 110 wings, 26 landing. e_timer = steps in this state; it stops at 8 while the critter waits. e_ymark = the height where it
; began to fly. It turns only to somebody it sees.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_long.inc"
.include "shared_between.inc"
OWN_FIELDS
OWN "held_by_wall", 2			; e_own: shared_wall.inc
OWN "power_rest_x", 2
OWN "power_rest_y", 2
.include "shared_swing.inc"
.include "shared_wall.inc"
POWER_FALL	= POS($20)
POWER_FASTEST	= POS($5FF)
POWER_SIDEWAYS	= POS($100)
POWER_LAUNCH	= POS($5FF)
POWER_CHASES	= POS($20)
POWER_LOOKS	= TIME(8)
POWER_SINKS	= POS($600)
POWER_SEES_X	= POS($10000)
POWER_SEES_UP	= POS($10000)		; he is above it
POWER_SEES_DOWN	= POS($6000)		; he is below it
POWER_JUMPS_X	= POS($C000)
POWER_JUMPS_UP	= POS($C000)
POWER_SPREADS	= POS($200)		; it flies as soon as it falls faster than this
POWER_FLIES	= TIME(100)
POWER_SWINGS	= POS($10)
POWER_MOST_X	= POS($200)
POWER_MOST_Y	= POS($200)

	ROUTINE critter_power
	FLIES_BEGINS e_power_rest_x, e_power_rest_y
	lda e_state
	dec a
	bne @to_other
@waits:	ldx e_timer
	cpx #POWER_LOOKS
	bmi @to_early
	WITHIN e_x, p_x, POWER_SEES_X, @far
	jmp @near
@far:	lda e_frame			; most of them, most of the time: he is far away, it stands and rests
	ora e_shaking
	ora e_mode
	ora e_yspeed
	ora e_xspeed
	bne @unseen
	lda e_touch
	bpl @hit
	ldx e_floor
	beq @hit
	jmp @finish
@to_early:
	jmp @early
@to_other:
	jmp @other
@unseen:
	stz e_frame
	PICTURE_CHANGED
@hit:	lda e_shaking
	bne @crouches
@stands:
	IF_RESTS @to_falls
	jmp @finish
@to_falls:
	jmp @falls
@crouches:
	lda #2
	sta e_state
	stz e_timer
	stz e_frame
	PICTURE_CHANGED
	bra @stands

; He is near enough across. If he is not too far above or below, it watches him; nearer still, it jumps
@near:	lda e_y + 1
	sec
	sbc p_y + 1
	WITHIN_2 e_y, p_y, POWER_SEES_DOWN, POWER_SEES_UP, @far
	FACE_PLAYER			; at attention
	lda e_frame
	dec a
	beq @attends
	lda #1
	sta e_frame
	PICTURE_CHANGED
@attends:
	WITHIN e_x, p_x, POWER_JUMPS_X, @alert
	lda e_y + 1
	sec
	sbc p_y + 1
	WITHIN_2 e_y, p_y, POWER_SEES_DOWN, POWER_JUMPS_UP, @alert
	jmp @crouches
@alert:	lda e_shaking
	jne @crouches
	IF_RESTS @alert_not
	jmp @finish
@alert_not:
	jmp @falls

@early:	lda e_frame			; its first look, 8 steps after it began or landed
	beq :+
	stz e_frame
	PICTURE_CHANGED
:	lda e_shaking
	jne @crouches			; its count begins anew anyway
	inc e_timer
	lda e_timer
	cmp #POWER_LOOKS
	bmi @looks
	jmp @attends
@looks:	IF_RESTS @looks_not
	jmp @finish
@looks_not:
	jmp @falls

@other:	cmp #3
	beq @to_flies
	dec a
	beq @bends			; state 2; A = e_state - 2
	dec a
	jeq @jumps			; state 3
	jpl @drops			; 5, and what is no state of its own; else 0
	lda e_y				; its first step: the map holds it 3 pixels too high
	clc
	adc #POWER_SINKS
	sta e_y
	PUT_Y
	bcc @is_sunk
	inc e_y + 2
@is_sunk:
	inc e_state
	jmp @waits
@to_flies:
	jmp @flies
; 2: it crouches for 8 steps, then it jumps towards him
@bends:
	inc e_timer
	lda e_timer
	cmp #POWER_LOOKS + 1
	bpl @up
@bent:	IF_RESTS @not_bent
	jmp @finish
@not_bent:
	jmp @falls
@up:	lda #3
	sta e_state
	lda #2
	sta e_frame
	PICTURE_CHANGED
	FACE_PLAYER
	HOLD HOLD_ACROSS | HOLD_DOWN
	lda #.loword(-POWER_LAUNCH)
	sta e_yspeed
	lda #POWER_SIDEWAYS
	ldx e_dir
	beq :+
	lda #.loword(-POWER_SIDEWAYS)
:	sta e_xspeed
	SOUND SOUND_HEAVY_JUMP
	jmp @falls

; A wall or the ceiling ends its flight at once. The original has counted this step before it asks
@hits:
	inc e_timer
:	jmp @tires
@sounds:
	lda #SOUND_FLYING_BOLT
	jsr sound_new
	bra @beats
; 4: it flies after him, up and down around the height at which it began
@flies:	lda e_touch
	and #TOUCH_LEFT | TOUCH_RIGHT | TOUCH_UP
	bne @hits
	lda e_timer
	inc a
	sta e_timer
	cmp #POWER_FLIES + 1
	jpl @tires
	and #3
	dec a
	beq @sounds
@beats:	lda e_frame			; a new picture each time: 3 to 5
	inc a
	cmp #6
	bcc :+
	lda #3
:	sta e_frame
	PICTURE_IS_A
@swings:
	lda p_x + 1			; towards him, and it looks at him
	cmp e_x + 1
	beq @same_x
	bmi @left
@right:	lda e_dir
	bne @turns_right
@goes_right:
	lda e_xspeed
	clc
	adc #POWER_CHASES
	bmi @back
	cmp #POWER_MOST_X + 1
	bcc @on
	lda #POWER_MOST_X
	clc
@on:	sta e_xspeed
	adc e_x
	sta e_x
	bcc @height
	inc e_x + 2
	bra @height
@turns_right:
	stz e_dir			; DIR_RIGHT
	PICTURE_CHANGED
	bra @goes_right
@turns_left:
	lda #DIR_LEFT
	sta e_dir
	PICTURE_CHANGED
	bra @goes_left
@same_x:
	sep #$20
	.a8
	lda e_x
	cmp p_x
	rep #$20
	.a16
	bcc @right			; just at his place it looks to the left
@left:	lda e_dir
	dec a
	bne @turns_left
@goes_left:
	lda e_xspeed
	sec
	sbc #POWER_CHASES
	bpl @on_left
	cmp #.loword(-POWER_MOST_X)
	bcs @back
	lda #.loword(-POWER_MOST_X)
@back:	sta e_xspeed
	clc
	adc e_x
	sta e_x
	bcs @height
	dec e_x + 2
	bra @height
@on_left:
	clc
	bra @on
@height:
	SWING e_y, e_yspeed, e_ymark, POWER_SWINGS, POWER_MOST_Y, ON
	jmp @finish

; Its flight is over: it folds its wings and falls on him
@tires:	lda #12				; its damage while it falls
	sta e_damage
	lda #5
	sta e_state
	lda #2
	sta e_frame
	PICTURE_CHANGED
	lda e_x				; it looks at him once more; just at his place to the left
	cmp p_x
	lda e_x + 2
	sbc p_x + 2
	asl a
	lda #DIR_LEFT
	bcc :+
	lda #DIR_RIGHT
:	sta e_dir
	lda e_xspeed			; half as fast, rounded towards 0
	bpl @halves_it
	inc a
@halves_it:
	cmp #$8000
	ror a
	sta e_xspeed
	jmp @falls

@stopped:				; a wall or a ledge stops it on its way up or down
	WALL_HOLDS TOUCH_FLOOR
	lda e_touch
	jmi @falls
	bra @drops_on
; 3: up, and down until it falls fast enough to fly
@jumps:	lda e_yspeed			; it flies as soon as it falls fast enough
	bmi @airs
	cmp #POWER_SPREADS + 1
	bcs @spreads
@airs:	lda e_touch
@airs_touch:
	ora e_own
	bne @stopped
@drops_on:				; FALL without its floors
	lda e_yspeed
	clc
	adc #POWER_FALL
	bmi @rises
	cmp #POWER_FASTEST + 1
	bcc :+
	lda #POWER_FASTEST
	clc
:	sta e_yspeed
	adc e_y
	sta e_y
	bcc @across
	inc e_y + 2
	bra @across
@rises:	sta e_yspeed
	clc
	adc e_y
	sta e_y
	bcs @across
	dec e_y + 2
@across:
	MOVE_X
	jmp @finish
; It spreads its wings: here is the height that it flies around
@spreads:
	lda e_y
	sta e_ymark
	lda e_y + 2
	sta e_ymark + 2
	lda #4
	sta e_state
	lda #3
	sta e_frame
	stz e_timer
	PICTURE_CHANGED
	HOLD HOLD_ACROSS | HOLD_DOWN	; a wall or a ledge may have taken it away
	stz e_own
	RIGHT_OF_PLAYER			; it looks at him from the next step on
	bcs :+
	lda p_x				; just at his place: to the left as well
	eor e_x
	bne @sets_out
	lda p_x + 2
	eor e_x + 2
	bne @sets_out
:	PUSH e_xspeed, -POWER_CHASES, POWER_MOST_X
	bra @chases_on
@sets_out:
	PUSH e_xspeed, POWER_CHASES, POWER_MOST_X
@chases_on:
	MOVE_X
	jmp @height
; A = e_state - 3
@drops:	cmp #2				; state 5; no other is its own
	jne @falls
	lda e_touch
	jpl @airs_touch
	lda #2
	sta e_damage
	stz e_xspeed
	stz e_timer
	stz e_frame
	PICTURE_CHANGED
	HOLD 0
	stz e_own
	lda #1
	sta e_state
	QUAKE TIME(30)
	SOUND SOUND_QUAKE
@falls:	FALL_HOLDS POWER_FALL, POWER_FASTEST
	lda e_xspeed
	beq :+
	MOVE_X
:	jmp @finish
@finish:	FLIES_ENDS e_power_rest_x, e_power_rest_y
