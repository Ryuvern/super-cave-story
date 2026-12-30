; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; BOSS 6 sisters top 5 segment ENGINE look body
; The Sisters (Egg Corridor?): the original's routine 0x47D170 with those of their heads (0x47DF10) and bodies (0x47DAA0).
; Parts: 0 the middle of their orbit with the life of both, without a picture; 3 and 5 the bodies, opposite each other on an ellipse around it; 2 and 4
; their heads, whose hits take the life of part 0. A head can be hit only while its mouth is open.
; States of part 0: 0 begins, 10 waits for its script, 20 the orbit shrinks to 112 pixels, 100 they turn one way, 110 the other, 400 they stand (less than
; 300 of life), 401 they turn and spit without a pause, 1000 beaten: smoke, 1010 they turn into each other, 1020 gone. The scripts set 20 and 1000.
; Heads: 1 wait, 200 the mouth is shut, 210 opens, 220 spits, 300 hurt, 400 opens, 401 spits, 1000 beaten. Bodies: 10 stand, 100 fly, 1001 beaten.
;
; What it keeps beside the original's fields: e_xmark, e_ymark of a body = where it wants to be (count1, count2).
; e_count3 of part 0 = the angle of the orbit: 0 to 1023 at 50 steps, as the original's. At 60 steps 65536 are once around, and the sine is taken between
; the numbers of its table: so the mark moves by the same way in every frame, not by nothing in every sixth.
; At 60 steps they turn and fly in every frame; everything else counts on the clock of 50.
;
; The rule for all routines here: a state's routine of part 0 is jumped to and ends in `flies`, where the heads have their step and the bodies go after
; their marks; those in which the Sisters fly turn the orbit first. At the beginning it ends in `standing`, and when they are gone it only returns.
; D = PARTS and DB = 0, only `head` and what it calls run with D = one head. A, X, Y, w_*, new_* are nobody's between them.
.include "shared_words.inc"
; Their pictures (looks.txt): LOOK_SISTERS_HEAD + 0 shut, 1, 2 open, 3 hurt; LOOK_SISTERS_BODY + 0 to 2

.segment "ENGINE"

OWN_VARS
BOSS_VAR "sisters_i", 2

SISTERS_X	= POS($14000)
SISTERS_Y	= POS($10000)
SISTERS_LIFE	= 500
SISTERS_ANGRY	= 300			; with less than this they do not pause any more
SISTERS_WIDE	= 180			; the orbit in pixels, half of it
SISTERS_HIGH	= 61
SISTERS_NEAR	= 112
SISTERS_SHOT	= SPEED($200)
MOUTH_SHUT	= POS($2000)		; how far the head can be hit to its front
MOUTH_OPEN	= POS($1000)
SISTERS_CLOUDS	= 40

; The original's quarter of an angle n times in one of its steps. At 60 steps 53, 106 and 213, and 2 more in
; every sixth frame: 320, 638 and 1280 in six frames for the original's 320, 640 and 1280 in five steps
.if STEPS = 50
	.define TURN(n) (n)
.else
	.define TURN(n) (((n) * 64 * 5 - 2) / 6)
.endif

; The head's picture (D = the part)
.macro HEAD_IS frame
	lda #frame
	sta e_frame
	lda #LOOK_SISTERS_HEAD + frame
	sta e_look
.endmacro

; The radius (in e_count1 or e_count2) * the sine of the angle A. At 50 steps the angle is one of the original's 256, and w_1, w_2 = that as a place; at 60
; it is one of 65536, and A = that in half pixels.
; Changes A, X, Y
.macro ORBIT radius
	.if STEPS = 50
	and #$00FF
	asl a
	tax
	lda f:sine,x
	sta FACTOR_1
	lda radius
	sta FACTOR_2
	nop
	nop
	lda PRODUCT
	sta w_1
	lda PRODUCT + 2
	sta w_2
	.else
	jsr sine_between		; * 32
	sta FACTOR_1
	lda radius
	asl a				; * 8: together 256
	asl a
	asl a
	sta FACTOR_2
	nop
	lda PRODUCT + 2
	.endif
.endmacro
; Where a body wants to be = the middle with that added or taken off
.macro MARK_IS there, field, middle, before, with
	lda middle
	before
	with w_1
	sta a:there + field
	lda middle + 2
	with w_2
	sta a:there + field + 2
.endmacro
.if STEPS <> 50
; A body comes nearer to where it wants to be = the middle with that added or taken off, in half pixels: 1 - (7/8) ^ (5/6) of the way. FACTOR_1 = that part.
; The middle of the orbit never moves, so it is a number here. Its mark is kept nowhere: nobody else asks for it
.macro FLIES there, axis, middle, before, with, off
	.local @back, @there
	lda #(middle) / 256
	before
	with off
	sec
	sbc a:there + axis + 1
	sta FACTOR_2
	bmi @back
	lda PRODUCT + 1			; / 256
	clc
	adc a:there + axis
	sta a:there + axis
	bcc @there
	inc a:there + axis + 2
	bra @there
@back:	lda PRODUCT + 1
	clc
	adc a:there + axis
	sta a:there + axis
	bcs @there
	dec a:there + axis + 2
@there:
.endmacro
.endif
; The body in D comes nearer to its mark by an eighth of the way (PULL_FACTOR PULL_8TH before it)
.macro FLY
	PULL_NEARER e_x, e_xmark, 3
	PULL_NEARER e_y, e_ymark, 3
.endmacro
; A body looks to the left when it is to the right of `across`, a place. Changes A
.macro LOOKS_AT there, across
	lda across
	cmp a:there + r_x
	lda across + 2
	sbc a:there + r_x + 2
	asl a				; the sign
	lda #0
	rol a				; DIR_LEFT = 1, DIR_RIGHT = 0
	sta a:there + r_dir
.endmacro
.assert DIR_LEFT = 1 .and DIR_RIGHT = 0, error, "LOOKS_AT"
; A body flaps: three pictures of three steps. Changes A
.macro STEPS_ON there
	.local @on, @done
	lda a:there + r_animtimer
	inc a
	cmp #TIME(3)
	bcs @on
	sta a:there + r_animtimer
	bra @done
@on:	stz a:there + r_animtimer
	lda a:there + r_frame
	inc a
	cmp #3
	bcc :+
	lda #0
:	sta a:there + r_frame
	clc
	adc #LOOK_SISTERS_BODY
	sta a:there + r_look
@done:
.endmacro
; The head in D on its body: 4 pixels before its middle, 8 above it, and it looks to the same side. Changes A
.macro SITS_ON body
	.local @right, @both
	lda a:body + r_dir
	sta e_dir
	beq @right
	lda a:body + r_x
	sec
	sbc #POS($800)
	sta e_x
	lda a:body + r_x + 2
	sbc #0
	bra @both
@right:	lda a:body + r_x
	clc
	adc #POS($800)
	sta e_x
	lda a:body + r_x + 2
	adc #0
@both:	sta e_x + 2
	lda a:body + r_y
	sec
	sbc #POS($1000)
	sta e_y
	lda a:body + r_y + 2
	sbc #0
	sta e_y + 2
.endmacro

BOSS 6, sisters
	lda e_state
	ldx e_count4			; so long they turn with full speed
	cmp #100
	beq turns
	cmp #110
	beq turns_back
	ldx #500
	cmp #401
	beq turns
	jmp others

; ---- 100 and 401: the angle grows, by 1, 2, 4, 2, 1. X = the count at which it slows down
turns:	stx w_1
	.if STEPS <> 50
	lda step50
	bne @counts
	inc e_count3			; 2 more in the sixth frame (TURN)
	inc e_count3
	bra @counted
@counts:	.endif
	inc e_timer
@counted:	lda e_timer
	cmp #TIME(120)
	bcc @begins
	sbc w_1
	bcs @slows
	lda #TURN(4)
@turn:	clc
	adc e_count3
	.if STEPS = 50
	cmp #1024
	bcc :+
	sbc #1024
:	.endif
	sta e_count3
	jmp flies
@begins:
	cmp #TIME(100)
	bcs @two
@one:	lda #TURN(1)
	bra @turn
@slows:	cmp #TIME(40)
	bcc @two
	cmp #TIME(60)
	bcc @one
	stz e_timer			; it stops
	lda e_state
	cmp #401
	beq calm
	lda #110
	sta e_state
	jsr how_long
	jmp flies
@two:	lda #TURN(2)
	clc
	bra @turn

; ---- 110: back, by 1, 2, 4, 2, 1. After it they turn the first way again, or, with less than SISTERS_ANGRY of life, begin 400
turns_back:
	.if STEPS <> 50
	lda step50
	bne @counts
	dec e_count3
	dec e_count3
	bra @counted
@counts:	.endif
	inc e_timer
@counted:	lda e_timer
	cmp #TIME(60)
	bcc @begins
	sbc e_count4
	bcs @slows
	ldy #TURN(4)
@turn:	sty w_1
	lda e_count3
	sec
	sbc w_1
	.if STEPS = 50
	beq @around
	bpl @there
@around:	clc
	adc #1024
@there:	.endif
	sta e_count3
	jmp flies
@begins:
	cmp #TIME(20)
	bcs @two
@one:	ldy #TURN(1)
	bra @turn
@slows:	cmp #TIME(40)
	bcc @two
	cmp #TIME(60)
	bcc @one
	stz e_timer
	lda e_hp
	cmp #SISTERS_ANGRY
	bmi angry
	lda #100
	sta e_state
	jsr how_long
	jmp flies
@two:	ldy #TURN(2)
	bra @turn
; The count at which they slow down again on their next way: e_count4 = 400 to 700, by chance. Changes A, X, Y
how_long:
	ldx #400
	ldy #700
	jsr random_between
	sta e_count4
	rts
; The next state of all: 400, they stand and spit without a pause, or 100 again
angry:	lda #400
	sta e_state
	bra both_heads
calm:	lda #100
	sta e_state
; Both heads get this state, too, and then the frame goes on. A = the state
both_heads:
	sta a:PART2 + r_state
	sta a:PART4 + r_state
	jmp flies

; ---- The heads, each at the place where its body was before this step; then the bodies
flies:	pea PART2
	pld
	jsr head
	SITS_ON PART3
	pea PART4
	pld
	jsr head
	SITS_ON PART5
	pea PARTS
	pld
	lda a:PART3 + r_state
	cmp #100
	bcs flying
	jmp standing
flying:
; Their marks, on both sides of the middle
	lda e_count3
	.if STEPS = 50
	lsr a
	lsr a
	pha
	clc
	adc #64
	ORBIT e_count1
	MARK_IS PART3, r_xmark, e_x, clc, adc
	lda 1,s
	ORBIT e_count2
	MARK_IS PART3, r_ymark, e_y, clc, adc
	lda 1,s
	clc
	adc #64 + 128
	ORBIT e_count1
	MARK_IS PART5, r_xmark, e_x, clc, adc
	pla
	clc
	adc #128
	ORBIT e_count2
	MARK_IS PART5, r_ymark, e_y, clc, adc
	PULL_FACTOR PULL_8TH
	pea PART3
	pld
	FLY
	pea PART5
	pld
	FLY
	pea PARTS
	pld
	.else
	ORBIT e_count2
	sta w_2
	lda e_count3
	clc
	adc #$4000
	ORBIT e_count1
	sta w_1
	lda #PULL_8TH
	sta FACTOR_1			; the multiplier keeps this one
	FLIES PART3, r_x, SISTERS_X, clc, adc, w_1
	FLIES PART5, r_x, SISTERS_X, sec, sbc, w_1
	FLIES PART3, r_y, SISTERS_Y, clc, adc, w_2
	FLIES PART5, r_y, SISTERS_Y, sec, sbc, w_2
	.endif
	lda a:PART3 + r_state
	cmp #1000
	bcs beaten_bodies
standing:
	unless_tick stood		; which way they look and their pictures: on the clock of 50
	LOOKS_AT PART3, p_x
	LOOKS_AT PART5, p_x
animates:
	STEPS_ON PART3
	STEPS_ON PART5
stood:	rts
beaten_bodies:
	cmp #1000
	bne :+
	lda #1001
	sta a:PART3 + r_state
	sta a:PART5 + r_state
	lda #BIT_SHOOTABLE
	trb a:PART3 + r_bits
	trb a:PART5 + r_bits
:	unless_tick stood
	LOOKS_AT PART3, e_x
	LOOKS_AT PART5, e_x
	jmp animates

.if STEPS <> 50
; A = 32 * the sine (of 512) of the 16-bit angle A, between two numbers of the table. 60 cycles. Changes X, Y
sine_between:
	tay
	xba
	and #$00FF
	asl a
	tax
	lda f:sine,x
	sta w_1
	inx
	inx
	cpx #512
	bcc :+
	ldx #0
:	lda f:sine,x
	sec
	sbc w_1
	sta FACTOR_1			; the next one less this one: 13 at the most
	tya
	lsr a
	lsr a
	lsr a
	and #31
	sta FACTOR_2
	lda w_1
	asl a
	asl a
	asl a
	asl a
	asl a
	clc
	adc PRODUCT
	rts
.endif

; ---- head: one step of a head. In: D = its part. Keeps D. Changes A, X, Y, w_1, new_*. All it does counts on the clock of 50.
; 201 is the wait with the mouth shut (e_count3), 210 it opens, 220 it spits, 401 it stays open and spits
head:	unless_tick @done
	lda e_state
	cmp #201
	beq @waits
	cmp #210
	beq @opens
	IS_STATE 220, @spits
	IS_STATE 401, @spits_on
	jmp others_of_head
@waits:	lda e_count3
	beq :+
	dec e_count3
@done:	rts
:	lda #210
	sta e_state
	stz e_timer
	stz e_count4
	rts

; It opens in 6 steps and stays open until 150 have gone. Once it has shaken from hits for 11 steps, it is hurt (300)
@opens:	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(7)
	bcs :+
	jsr mouth
	bra @hurts
:	cmp #TIME(151)
	bcc @hurts
	lda #220
	sta e_state
	stz e_timer
@hurts:	lda e_shaking
	beq @done
	lda e_count4			; so many steps it has shaken since it opened
	inc a
	sta e_count4
	cmp #TIME(11)
	bcc @done
	lda #300
	sta e_state
	stz e_timer
	HEAD_IS 3
	lda #MOUTH_SHUT
	sta e_hit_front
	lda #SOUND_ENEMY_HURT
	jsr sound_new
	NEW_AT_BODY 0
	phd
	D_ZERO
	lda #20
	ldx #4
	jsr smoke_right
	pld
	rts

@spits:	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(51)
	bcs @enough
	and #7
	cmp #1
	beq spit
@waits_on:
	rts
@enough:
	lda #200			; 51 is no count for a shot
	sta e_state
	rts
@spits_on:
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(7)
	bcs :+
	jmp mouth
:	and #31
	cmp #1
	bne @waits_on

; It spits (202) towards him, up to 6 of 256 parts of a turn beside. D = the head. Changes A, X, Y, w_1, new_*
spit:	NEW_AT_BODY 0
	jsr angle_to_player		; from its middle
	pha
	ldx #.loword(-6)
	ldy #6
	jsr random_between
	clc
	adc 1,s
	and #$00FF
	sta 1,s
	ldx #SISTERS_SHOT
	stx w_1
	jsr sine_times
	sta new_yspeed
	pla
	jsr cosine_times
	sta new_xspeed
	lda e_dir
	beq @right
	lda new_x
	sec
	sbc #POS($1000)
	sta new_x
	bcs @out
	dec new_x + 2
	bra @out
@right:	lda new_x
	clc
	adc #POS($1000)
	sta new_x
	bcc @out
	inc new_x + 2
@out:	stz new_parent
	lda #DIR_LEFT
	sta new_dir
	lda #TYPE_DRAGON_SHOT
	BOSS_MAKES
	lda #SOUND_SNAKE
	jmp sound_new

; The mouth opens in two pictures. D = the head, A = the count, below TIME(7). From the second one on it can be hit. Changes A
mouth:	cmp #TIME(3)
	beq @half
	cmp #TIME(6)
	bne @done
	HEAD_IS 2
	lda #MOUTH_OPEN
	sta e_hit_front
	lda #BIT_SHOOTABLE
	tsb e_bits
	stz e_count4
@done:	rts
@half:	HEAD_IS 1
	rts

; The states of a head that last a step (100, 200, 400), 300, in which it is hurt, and 1000. D = the head, A = its state
others_of_head:
	cmp #300
	beq @hurt
	cmp #400
	beq head_opens_all
	cmp #1000
	beq head_beaten
	cmp #100
	beq @shuts
	cmp #200
	bne head_done
@shuts:	lda #201
	sta e_state
	jsr shut
	ldx #100
	ldy #200
	jsr random_between
	dec a				; this step counts too
	sta e_count3
	rts
@hurt:	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(101)
	bcc head_done
	lda #200
	sta e_state
head_done:
	rts
; 400: shut for a step, then it opens and stays open until both heads get their next state (401)
head_opens_all:
	inc e_state
	lda #1				; this step is the first
	sta e_timer
; The mouth is shut and cannot be hit. D = the head. Changes A
shut:	HEAD_IS 0
	lda #MOUTH_SHUT
	sta e_hit_front
	lda #BIT_SHOOTABLE
	trb e_bits
	rts
head_beaten:
	lda #BIT_SHOOTABLE
	trb e_bits
	HEAD_IS 3
	rts

; ---- All other states of part 0. A = its state
others:	cmp #10
	beq @flies
	IS_STATE 20, @shrinks
	IS_STATE 400, @stands
	IS_STATE 1001, @smokes
	IS_STATE 1010, @joins
	IS_STATE 1020, gone
	IS_STATE 1000, @beaten
	IS_STATE 0, first
@flies:	jmp flies
@shrinks:
	unless_tick @flies
	lda e_count1
	dec a
	sta e_count1
	cmp #SISTERS_NEAR + 1
	bpl @flies
	stz e_timer
	lda #100
	sta e_state
	sta a:PART3 + r_state
	sta a:PART5 + r_state
	jmp both_heads
@stands:
	unless_tick @flies
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(101)
	bcc @flies
	stz e_timer
	inc e_state			; 401
	bra @flies
@beaten:
	inc e_state
	stz e_timer
	lda #1000
	sta a:PART2 + r_state
	sta a:PART3 + r_state
	sta a:PART4 + r_state
	sta a:PART5 + r_state
	NEW_AT_BODY 0
	D_ZERO
	lda #128
	ldx #SISTERS_CLOUDS
	jsr smoke_right
	D_PARTS
@smokes:
	unless_tick @smoked
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(101)
	bcc :+
	lda #1010
	sta e_state
:	ldy #70
	lda #128
	jsr boss_place_near
	CLOUD
@smoked:
	jmp flies
@joins:	lda e_count3
	clc
	adc #TURN(4)
	.if STEPS = 50
	cmp #1024
	bcc :+
	sbc #1024
:	.endif
	sta e_count3
	unless_tick @on
	lda e_count1
	cmp #9
	bcc :+
	dec e_count1
:	lda e_count2
	beq :+
	dec e_count2
:	bne @on
	stz e_timer
	lda #1020
	sta e_state
	BOSS_STAR
	lda #SOUND_EXPLOSION
	jsr sound_new
@on:	jmp flies

; 1020: the star covers them, and all of it goes
gone:	unless_tick @on
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(51)
	bcc @on
	BOSS_GONE
	lda #TYPE_SPIKES		; the spikes of the room go with them
	jsl obj_delete_type
	stz e_state
	stz e_type
	stz a:PART2 + r_type
	stz a:PART3 + r_type
	stz a:PART4 + r_type
	stz a:PART5 + r_type
	rts
@on:	jmp flies

; ---- 0: they come, and wait. Their first turn is the longest: it slows down at the count 700 to 1200
first:	BEGIN_FIELDS begins, begins_end
	ldx #700
	ldy #1200
	jsr random_between
	sta e_count4
	jmp standing

.macro BEGINS_HEAD there
	BEGINS there, r_type, PART_OF_0
	BEGINS there, r_state, 1
	BEGINS there, r_bits, BIT_STOPS_SHOTS | BIT_NO_WALLS
	BEGINS there, r_damage, 10
	BEGINS there, r_look, LOOK_SISTERS_HEAD
	BEGINS_AT there, -POS($800), -POS($1000)	; its body is nowhere yet: it follows in the next step, as in the original
	BEGINS_BOX there, POS($1800), POS($1800), POS($1400), POS($1400)
	BEGINS_VIEW there, 20, 20, 16, 16
.endmacro
.macro BEGINS_BODY there, turned, right
	BEGINS there, r_type, PART_ALIVE
	BEGINS there, r_state, 10
	BEGINS there, r_bits, BIT_NO_WALLS
	BEGINS there, r_damage, 10
	BEGINS there, r_count3, turned
	BEGINS there, r_look, LOOK_SISTERS_BODY
	BEGINS_AT there, SISTERS_X + right, SISTERS_Y
	BEGINS_BOX there, POS($1800), POS($1800), POS($400), POS($2000)
	BEGINS_VIEW there, 20, 20, 20, 20
.endmacro
begins:	BEGINS PART0, r_state, 10
	BEGINS PART0, r_bits, BIT_NO_WALLS | BIT_KILL_EVENT
	BEGINS PART0, r_hp, SISTERS_LIFE
	BEGINS PART0, r_size, 3
	BEGINS PART0, r_event, 1000
	BEGINS PART0, r_sounds, SOUND_GROWL
	BEGINS PART0, r_count1, SISTERS_WIDE
	BEGINS PART0, r_count2, SISTERS_HIGH
	BEGINS_AT PART0, SISTERS_X, SISTERS_Y
	BEGINS_BOX PART0, POS($1000), POS($1000), POS($1000), POS($1000)
	BEGINS_VIEW PART0, 8, 128, 8, 8
	BEGINS_HEAD PART2
	BEGINS_HEAD PART4
	BEGINS_BODY PART3, 0, SISTERS_WIDE * 511	; the table's largest sine
	BEGINS_BODY PART5, 128, -SISTERS_WIDE * 511
begins_end:
