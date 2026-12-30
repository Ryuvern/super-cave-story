; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 49
; NAME skullhead
; BANK 2
; Skull (type 49), in the Sand Zone: it hops over the ground; or a crow (51) carries it, then it throws bones (50) at him until the crow is gone.
; The original's 0x42F9E0.
; States: 0 new, 1 on the floor, 3 in the air, 10 carried with its mouth shut, 11 carried with it open: it throws two bones.
; e_parent = the crow, or 0. e_timer = steps on the floor, or of state 11; e_timer2 = steps with its mouth shut.
SKULL_FALL	= ACCEL($40)
SKULL_FASTEST	= SPEED($5FF)
SKULL_SIDEWAYS	= SPEED($100)
SKULL_WIDE	= SPEED($200)
SKULL_WAITS	= TIME(3)
SKULL_SILENT	= TIME(50)
SKULL_SEES_X	= POS($10000)
SKULL_SEES_Y	= POS($C000)
SKULL_THROWS	= POS($400)			; the bone keeps the original's own steps, whatever its maker does
SKULL_AIMS	= POS($800)		; at his head
SKULL_HANGS	= POS($2000)		; below the crow
SKULL_SINKS	= SPEED($40)		; carried: the original's falling speed is a distance there, which grows from step to step, so
SKULL_DEEPEST	= POS($5FF)		;	it has the same limit at 50 and at 60 steps

OWN_FIELDS
OWN "skull_dropped", 2			; the crow has lost it: it hops further than others

; It shows picture `number`, 0 (mouth shut) or 1 (open). Changes A
.macro SKULL_PICTURE number
	.local @same
	lda e_frame
	.if number
	cmp #number
	.endif
	beq @same
	.if number
	lda #number
	sta e_frame
	.else
	stz e_frame
	.endif
	PICTURE_CHANGED
@same:
.endmacro

; Y = e_state, for the questions further down
	ROUTINE skullhead
	lda e_state
	tay
	cmp #TYPE_GONE
	bne @not_flying
	lda e_touch
	bne @touches
@flies:	lda e_yspeed			; its mouth is open while it rises
	dec a
	bmi @rises
	ldx e_frame
	bne @shut
@falls:	clc
	adc #SKULL_FALL + 1
	cmp #SKULL_FASTEST + 1
	bcc @speed
	lda #SKULL_FASTEST
@speed:	sta e_yspeed
	clc
	adc e_y
	sta e_y
	bcc @across
	inc e_y + 2
@across:
	MOVE_X
	NEXT_OBJECT
@shut:	stz e_frame
	PICTURE_CHANGED
	bra @falls
@rises:	ldx e_frame
	beq @opens
@slows:	clc
	adc #SKULL_FALL + 1
	sta e_yspeed
	MOVE_BY_A e_y
	bra @across
@opens:	inc e_frame
	PICTURE_CHANGED
	bra @slows

@not_flying:
	bcc @on_floor
	jmp @carried

@touches:				; in the air
	jsr @sides
	bit e_touch
	bpl @flies
	lda #1				; it has landed
	sta e_state
	stz e_timer
	stz e_xspeed
	HOLD 0
	lda e_yspeed
	bpl :+
	HOLD HOLD_DOWN			; on a slope it "lands" while it still rises, and goes on with that
:	SKULL_PICTURE 0
	bra @stands
; Walls turn it round, the right one when it touches both: direction and speed point away from the wall. Without a wall nothing changes. Changes A, X
@sides:	lda e_touch
	lsr a
	bcs @wall_right
	bit e_touch
	bvc @back
	stz e_dir
	lda #SKULL_SIDEWAYS
	sta e_xspeed
	bra @turned
@wall_right:
	lda #DIR_LEFT
	sta e_dir
	lda #.loword(-SKULL_SIDEWAYS)
	sta e_xspeed
@turned:
	PICTURE_CHANGED
	lda e_state			; the crow has the way, and the skull its flags: down, as long as it hovers
	cmp #10
	bcs @back
	HOLD HOLD_ACROSS | HOLD_DOWN
@back:	rts

@on_floor:
	dec a
	beq @waits
	jmp @first
@waits:	lda e_touch
	bit #TOUCH_LEFT | TOUCH_RIGHT
	beq :+
	jsr @sides
:
@counts:
	unless_tick @stands
	lda e_timer
	inc a
	sta e_timer
	cmp #SKULL_WAITS + 1
	bcc @stands
	jmp @hops
@stands:
	FALL SKULL_FALL, SKULL_FASTEST
	lda e_xspeed
	beq :+
	MOVE_X
:	NEXT_OBJECT
; It jumps to the side that it looks to; one that a crow has lost jumps with twice the speed across
@hops:	lda #3
	sta e_state
	HOLD HOLD_ACROSS | HOLD_DOWN
	lda #.loword(-LAUNCH_400_40)
	sta e_yspeed
	lda #SKULL_SIDEWAYS
	ldx e_skull_dropped
	beq :+
	lda #SKULL_WIDE
:	ldx e_dir
	cpx #DIR_LEFT
	bne @jumps_to_right
	eor #$FFFF
	inc a
@jumps_to_right:
	sta e_xspeed
	jmp @stands			; FALL: it leaves its floor

; New: its maker's handle in e_parent says whether a living crow carries it
@first:	HOLD HOLD_DOWN
	jsr @sides
	ldx e_parent
	beq @hops_alone
	lda f:RECORDS + r_type,x
	bmi @hops_alone
	cmp #TYPE_GONE
	bne @its_crow
@hops_alone:
	lda #1
	sta e_state
	jmp @counts
@its_crow:
	lda #10
	sta e_state
	HOLD HOLD_DOWN			; as its crow, though a wall may have turned it round just now
	unless_tick :+
	inc e_timer
:	jmp @hangs

; ---- Carried ----
@carried:
	ldx e_parent
	beq @lost
	lda f:RECORDS + r_type,x
	bmi @lost
	cmp #TYPE_GONE			; dead
	bne @crow_lives
@lost:	jmp @dropped
@crow_lives:
	lda e_touch
	bit #TOUCH_LEFT | TOUCH_RIGHT
	beq :+
	jsr @sides
:	cpy #10
	beq :+
	jmp @throws
:	lda e_timer2
	cmp #SKULL_SILENT
	bcc :+
	jmp @looks
:	unless_tick @beside
	inc e_timer2
@hangs:	unless_tick @beside
	ldx e_parent			; the crow hears that it is still there
	lda f:RECORDS + r_timer2,x
	dec a
	sta f:RECORDS + r_timer2,x
@beside:
	ldx e_parent			; below the crow
	lda f:RECORDS + r_dir,x
	cmp e_dir
	beq :+
	sta e_dir
	PICTURE_CHANGED
:	lda f:RECORDS + r_x,x
	sta e_x
	lda f:RECORDS + r_x + 2,x
	sta e_x + 2
	lda e_yspeed			; the original lets it fall while it is carried, too, and sets its place anew in every step: so this is
	cmp #SKULL_DEEPEST		; how much deeper it hangs, up to 3 pixels after half a second
	beq :+
	clc
	adc #SKULL_SINKS
	cmp #SKULL_DEEPEST + 1
	bmi :+
	lda #SKULL_DEEPEST
:	sta e_yspeed
	clc
	adc #SKULL_HANGS
	clc
	adc f:RECORDS + r_y,x
	sta e_y
	lda f:RECORDS + r_y + 2,x
	adc #0
	sta e_y + 2
	lda e_xspeed
	beq :+
	MOVE_BY_A e_x
:	NEXT_OBJECT

; Quiet for 50 steps: when he is near enough, 128 pixels to each side and 96 up or down, it opens its mouth
@looks:	WITHIN e_x, p_x, SKULL_SEES_X, @hangs_2
	WITHIN e_y, p_y, SKULL_SEES_Y, @hangs_2
	inc e_state
	stz e_timer
	SKULL_PICTURE 1
@hangs_2:
	jmp @hangs

; A bone after 30 steps and after 35, and its mouth shuts behind 50
@throws:
	unless_tick @hangs_2
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(30)
	beq @bone
	cmp #TIME(35)
	beq @bone
	cmp #SKULL_SILENT + 1
	bcc @hangs_2
	stz e_timer2
	lda #10
	sta e_state
	SKULL_PICTURE 0
	jmp @hangs
; A bone at his head
@bone:	lda p_x
	sec
	sbc e_x
	sta way_x
	lda p_x + 2
	sbc e_x + 2
	sta way_x + 2
	lda p_y
	sec
	sbc e_y
	sta way_y
	lda p_y + 2
	sbc e_y + 2
	sta way_y + 2
	lda way_y
	sec
	sbc #SKULL_AIMS
	sta way_y
	bcs :+
	dec way_y + 2
:	jsr angle_of
	pha
	NEW_HERE
	NEW_PLAIN
	MAKE TYPE_SKULL_BONE
	pla
	bcs :+				; no room for a bone
	ldy #SKULL_THROWS
	sty w_1
	jsr object_throw
:	SOUND SOUND_ENERGY_SHOT
	jmp @hangs

@dropped:				; the crow is gone
	lda #3
	sta e_state
	stz e_xspeed
	stz e_yspeed
	lda #1
	sta e_skull_dropped
	HOLD HOLD_DOWN
	lda e_touch
	beq :+
	jmp @touches
:	jmp @flies
