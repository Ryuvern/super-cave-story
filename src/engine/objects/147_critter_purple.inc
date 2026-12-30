; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 147
; NAME critter_purple
; BANK 1
; BETWEEN x=purple_rest_x y=purple_rest_y
; Critter, purple (type 147), of the Labyrinth: it gets up when it sees the player, jumps straight up when he comes near, hovers for 60 steps and
; shoots at him twice. The original's 0x444930. Where: Labyrinth I, W and M.
; States: 0 new, 1 stands, 2 bends its knees, 3 jumps, 4 hovers, 5 falls. e_timer = steps in this state; it stops at 8 while the critter waits.
; e_ymark = the height where it began to hover. It turns only to somebody it sees.
; Sounds: 30 jump, 109 wings, 39 shot, 23 landing.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_long.inc"
.include "shared_between.inc"
OWN_FIELDS
OWN "purple_rest_x", 2
OWN "purple_rest_y", 2
.include "shared_swing.inc"
.include "shared_moves.inc"
PURPLE_FALL	= POS($20)
PURPLE_FASTEST	= POS($5FF)
PURPLE_LAUNCH	= POS($5FF)
PURPLE_LOOKS	= TIME(8)
PURPLE_SINKS	= POS($600)
PURPLE_SEES_X	= POS($C000)
PURPLE_SEES_UP	= POS($C000)		; he is above it
PURPLE_SEES_DOWN	= POS($4000)		; he is below it
PURPLE_JUMPS_X	= POS($6000)
PURPLE_JUMPS_UP	= POS($C000)
PURPLE_SPREADS	= POS($100)		; it hovers as soon as it falls faster than this: with $101 after its jump, $120 from a ceiling
PURPLE_FLIES	= TIME(60)
PURPLE_SHOOTS	= TIME(6)			; and once more after 30 steps
PURPLE_AGAIN	= TIME(36)
PURPLE_SHOT	= SPEED($600)
PURPLE_SPREAD	= 6			; the angle is off by up to so much
PURPLE_SWINGS	= POS($10)
PURPLE_MOST_Y	= POS($200)

	ROUTINE critter_purple
	FLIES_BEGINS e_purple_rest_x, e_purple_rest_y
	lda e_state
	dec a
	bne @to_other
@waits:	ldx e_timer
	cpx #PURPLE_LOOKS
	bmi @to_early
	WITHIN e_x, p_x, PURPLE_SEES_X, @far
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
	jmp @ends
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
	jmp @ends
@to_falls:
	jmp @falls
@crouches:
	lda #2
	sta e_state
	stz e_timer
	stz e_frame
	PICTURE_CHANGED
	bra @stands

@near:	lda e_y + 1
	sec
	sbc p_y + 1
	WITHIN_2 e_y, p_y, PURPLE_SEES_DOWN, PURPLE_SEES_UP, @far
	FACE_PLAYER			; at attention
	lda e_frame
	dec a
	beq @attends
	lda #1
	sta e_frame
	PICTURE_CHANGED
@attends:
	WITHIN e_x, p_x, PURPLE_JUMPS_X, @alert
	lda e_y + 1
	sec
	sbc p_y + 1
	WITHIN_2 e_y, p_y, PURPLE_SEES_DOWN, PURPLE_JUMPS_UP, @alert
	jmp @crouches
@alert:	lda e_shaking
	jne @crouches
	IF_RESTS @alert_not
	jmp @ends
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
	cmp #PURPLE_LOOKS
	bmi @looks
	jmp @attends
@looks:	IF_RESTS @looks_not
	jmp @ends
@looks_not:
	jmp @falls

; Here A = the state less 1, and one less behind each dec
@other:	cmp #3
	beq @to_flies
	dec a
	beq @bends
	dec a
	jeq @jumps
	jpl @drops
	lda e_y				; its first step: the map holds it 3 pixels too high
	clc
	adc #PURPLE_SINKS
	sta e_y
	PUT_Y
	bcc :+
	inc e_y + 2
:	inc e_state
	jmp @waits
@to_flies:
	jmp @flies
@bends:
	inc e_timer
	lda e_timer
	cmp #PURPLE_LOOKS + 1
	bpl @up
@bent:	IF_RESTS @not_bent
	jmp @ends
@not_bent:
	jmp @falls
@up:	lda #3
	sta e_state
	lda #2
	sta e_frame
	PICTURE_CHANGED
	FACE_PLAYER
	HOLD HOLD_DOWN
	lda #.loword(-PURPLE_LAUNCH)
	sta e_yspeed
	SOUND SOUND_ENEMY_JUMPS
	jmp @falls

@touches:				; it flies and touches something
	bit #TOUCH_LEFT | TOUCH_RIGHT | TOUCH_UP
	bne @hits
	and #TOUCH_FLOOR
	beq @free
	lda e_timer
	cmp #PURPLE_FLIES
	bpl @hits
@bounces:			; the floor throws it up
	lda #.loword(-PURPLE_MOST_Y)
	sta e_yspeed
	bra @free

@hits:
	inc e_timer
:	jmp @tires
@to_shoots:
	jmp @shoots
@sounds:
	lda #SOUND_WINGS
	jsr sound_new
	bra @beats
@flies:	lda e_touch
	bne @touches
@free:
	lda e_timer
	inc a
	sta e_timer
	cmp #PURPLE_FLIES + 1
	jpl @tires
	cmp #PURPLE_SHOOTS
	beq @to_shoots
	cmp #PURPLE_AGAIN
	beq @to_shoots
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
	lda p_x + 1			; it looks at him
	cmp e_x + 1
	beq @same_x
	bmi @left
@right:	lda e_dir
	bne @turns_right
@height:
	SWING e_y, e_yspeed, e_ymark, PURPLE_SWINGS, PURPLE_MOST_Y, ON
	jmp @ends

@turns_right:
	stz e_dir			; DIR_RIGHT
	PICTURE_CHANGED
	bra @height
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
	beq @height
	lda #DIR_LEFT
	sta e_dir
	PICTURE_CHANGED
	bra @height

; A shot (148) at him, a little beside
@shoots:
	NEW_HERE
	NEW_PLAIN
	jsr angle_to_player
	pha
	ldx #.loword(-PURPLE_SPREAD)
	ldy #PURPLE_SPREAD
	jsr random_between
	clc
	adc 1,s
	and #$FF
	sta 1,s
	MAKE TYPE_CRITTER_SHOT
	pla
	bcs :+				; the list is full
	ldy #PURPLE_SHOT
	sty w_1
	jsr object_throw
:	SOUND SOUND_ENERGY_SHOT
	jmp @beats

@tires:	lda #3				; its damage while it falls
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
	jmp @falls

@jumps:	lda e_yspeed			; it flies as soon as it falls fast enough
	jmi @falls
	cmp #PURPLE_SPREADS + 1
	jcc @falls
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
	jmp @height
@drops:	cmp #2				; state 5; no other is its own
	bne @falls
	lda e_touch
	bpl @falls
	lda #2
	sta e_damage
	stz e_xspeed
	stz e_timer
	stz e_frame
	PICTURE_CHANGED
	HOLD 0
	lda #1
	sta e_state
	SOUND SOUND_LANDS
@falls:	FALL_HOLDS PURPLE_FALL, PURPLE_FASTEST
	jmp @ends
@ends:	FLIES_ENDS e_purple_rest_x, e_purple_rest_y
