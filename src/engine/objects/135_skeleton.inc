; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 135
; NAME skeleton
; BANK 3
; BETWEEN x=skeleton_rest_x y=skeleton_rest_y
; Skeleton (type 135): it wakes when Quote comes near, jumps at him, away from him when it was just hit, and throws a bone (50) at the top of each
; jump. The original's 0x441EC0. Where: the Sand Zone, two of them.
; States: 0 new, 1 asleep, 10 and 11 about to jump, 20 in the air. e_timer = steps before the jump, e_timer2 = it has thrown in this jump.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_people.inc"		; FALLS_ON
.include "shared_between.inc"
OWN_FIELDS
OWN "skeleton_rest_x", 2
OWN "skeleton_rest_y", 2
SKELETON_FALL	= POS($33)
SKELETON_FASTEST = POS($5FF)
SKELETON_ACROSS	= POS($100)
SKELETON_LOSES	= POS($2C000)			; further away than this it falls asleep
SKELETON_SEES	= POS($28000)
SKELETON_ABOVE	= POS($14000)			; so far above it he may be, and so far below
SKELETON_BELOW	= POS($8000)
SKELETON_WAITS	= TIME(5)
SKELETON_THROWS	= POS($400)		; the bone keeps the original's own steps too
SKELETON_AIMS	= POS($800)			; above his middle
BONE_PLACE	= 384				; the original's: behind everything else that is made during play

; SKELETON_REACHES: -left <= e - p <= right, else to `no`, with the difference of the second bytes in A and its flags: WITHIN_2 with both ends
; Changes: A.
.macro SKELETON_REACHES pos, player, left, right, no
	.local @yes, @below
	bmi @below
	cmp #.loword((right) / 256)
	bcc @yes
	bne no
	sep #$20
	.a8
	lda player
	cmp pos
	rep #$20
	.a16
	bcc no
	bra @yes
@below:	cmp #.loword(-((left) / 256))
	bcc no
	bne @yes
	sep #$20
	.a8
	lda pos
	cmp player
	rep #$20
	.a16
	bcc no
@yes:
.endmacro

; SKELETON_STOPS: no way across any more; in the air it goes on falling
; Changes: A, X.
.macro SKELETON_STOPS
	.local @air, @said
	stz e_xspeed
	bit e_touch
	bpl @air
	HOLD 0
	bra @said
@air:	HOLD HOLD_DOWN
@said:
.endmacro

	ROUTINE skeleton
	FLIES_BEGINS e_skeleton_rest_x, e_skeleton_rest_y
	lda e_x + 1
	sec
	sbc p_x + 1
	sta w_1				; w_1, w_2 = how far it is right of him, below him, from the second byte on
	SKELETON_REACHES e_x, p_x, SKELETON_LOSES, SKELETON_LOSES, @far
	lda e_y + 1
	sec
	sbc p_y + 1
	sta w_2
	SKELETON_REACHES e_y, p_y, SKELETON_BELOW, SKELETON_ABOVE, @far
	jmp @near

@far:	lda e_state			; it sleeps, or falls asleep
	cmp #1
	bne @falls_asleep
@sleeps:
	bit e_touch
	bpl @to_falls
	lda e_frame
	bne @lies_down
@rests:	IF_RESTS @to_falls
	jmp @finish
@falls_asleep:
	lda #1
	sta e_state
	SKELETON_STOPS
	bra @sleeps
@lies_down:
	stz e_frame
	PICTURE_CHANGED
@to_falls:
	jmp @falls

@near:	lda e_state
	cmp #20
	beq @in_air
	jmp @on_floor
@in_air:
	lda e_yspeed
	beq @no_throw
	bmi @no_throw
	lda e_timer2
	bne @no_throw
	jmp @throws
@no_throw:
	bit e_touch
	bmi @lands
@looks:	lda w_1				; it looks at him
	beq @close
	bmi @right
@left:	lda e_dir
	cmp #DIR_LEFT
	beq @to_falls
	lda #DIR_LEFT
@turns:	sta e_dir
	PICTURE_CHANGED
	jmp @falls
@close:	sep #$20
	.a8
	lda p_x
	cmp e_x
	rep #$20
	.a16
	bcc @left
@right:	lda e_dir
	beq @to_falls
	lda #DIR_RIGHT
	bra @turns
@lands:	lda #10
	sta e_state
	stz e_frame
	PICTURE_CHANGED
	bra @looks

@throws:				; at the top of its jump: a bone at his head
	inc e_timer2
	lda w_1
	sta o_2
	NEW_HERE
	NEW_PLAIN
	MAKE TYPE_SKULL_BONE, BONE_PLACE
	bcs @no_bone
	stx o_1
	lda p_x
	sec
	sbc e_x
	sta way_x
	lda p_x + 2
	sbc e_x + 2
	sta way_x + 2
	lda p_y
	sec
	sbc #SKELETON_AIMS
	tax
	lda p_y + 2
	sbc #0
	tay
	txa
	sec
	sbc e_y
	sta way_y
	tya
	sbc e_y + 2
	sta way_y + 2
	jsr angle_of
	ldx #SKELETON_THROWS
	stx w_1
	ldx o_1
	jsr object_throw
@no_bone:
	SOUND SOUND_ENERGY_SHOT
	lda o_2
	sta w_1
	jmp @no_throw

; He is near and it is not in the air. Here A = the state
@on_floor:
	dec a
	beq @asleep
	bmi @wakes_first
	cmp #10 - 1
	beq @stands
	cmp #11 - 1
	bne @to_looks
@waits:
	lda e_timer
	inc a
	sta e_timer
	cmp #SKELETON_WAITS
	bcc @to_looks
	bit e_touch
	bpl @to_looks
	jmp @jumps
@to_looks:
	jmp @looks
@stands:
	inc e_state
	stz e_timer
	lda e_frame
	beq :+
	stz e_frame
	PICTURE_CHANGED
:	SKELETON_STOPS
	bra @waits
@wakes_first:
	inc e_state
	SKELETON_STOPS
@asleep:
	lda w_1				; a little nearer than where it falls asleep
	WITHIN_2 e_x, p_x, SKELETON_SEES, SKELETON_SEES, @still_sleeps
	lda w_2
	WITHIN_2 e_y, p_y, SKELETON_BELOW, SKELETON_ABOVE, @still_sleeps
	lda #10
	sta e_state
	bit e_touch
	bpl :+
	lda e_frame
	beq :+
	stz e_frame
	PICTURE_CHANGED
:	jmp @looks
@still_sleeps:
	jmp @sleeps

; Up by one of three speeds, and across
@jumps:	lda #20
	sta e_state
	lda #1
	sta e_frame
	PICTURE_CHANGED
	stz e_timer2
	ldx #1
	ldy #3
	jsr random_between
	asl a
	tax
	lda f:@speeds - 2,x
	sta e_yspeed
	ldy #SKELETON_ACROSS		; at him, or away from him when it was just hit
	lda w_1
	bmi @he_is_right
	bne @he_is_left
	sep #$20
	.a8
	lda e_x
	cmp p_x
	rep #$20
	.a16
	bcc @he_is_right
@he_is_left:	ldy #.loword(-SKELETON_ACROSS)
@he_is_right:
	tya
	ldx e_shaking
	beq :+
	eor #$FFFF
	inc a
:	clc
	adc e_xspeed
	sta e_xspeed
	HOLD HOLD_ACROSS | HOLD_DOWN
	jmp @looks

@falls:	FALLS_ON SKELETON_FALL, SKELETON_FASTEST, @finish
@speeds:
	.word .loword(-POS($200)), .loword(-POS($400)), .loword(-POS($600))
@finish:	FLIES_ENDS e_skeleton_rest_x, e_skeleton_rest_y
