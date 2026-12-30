; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; BOSS 7 undead_core top 11 segment ENGINE look body shakes 0
; The Undead Core: the original's routine 0x4753D0 with those of its parts (0x476B90, 0x476790, 0x4769A0, 0x476E50, 0x477230).
; Parts: 0 its life and its place, without a picture; 4 the body on layer 2, with the face; 1 2 the rotators in front, 6 7 those behind; 8 to 11 four
; boxes: 8 to 10 stop shots while it is open, 11 is the face, whose hits take the life of part 0. Parts 3 (the face) and 5 (the right half) never come: the
; picture of part 4 has all three. Of part 3 only r_state and r_timer are kept: the last face has a clock of its own.
; A hit lets both 0 and 11 shake, but nobody asks for the shaking of 11 (the weapons only whether it is 14 or more, and it is 8): the frame counts only
; that of 0. States of part 0: 0 not there, 1 it comes, 10 it waits, 15 it shows its face, 20 it begins to fly; 200 closed for 200 steps and until it
; flies to the right, unless Misery or Sue is beaten (283 and 284 count that in its e_frame: then the 200 steps are enough), 210 open with the skull
; (two pellets in 120 steps), 220 with teeth (two spinners in 40 steps; every third time instead of 210), 230 the last face, below 200 of its life
; (pellets, large shots of the mouth); 500 beaten, 1000 it blows up. The scripts set 1, 15, 20 and 500.
;
; At 60 steps it counts on the clock of 50 and its rotators turn in every frame; it flies with the original's own steps, a pull of 4, and is shown
; between two of them (src/engine/objects/shared_between.inc; udc_rest_x). Parts that hang on it and
; the rotators have their places in half pixels, rounded down as the drawing rounds them.
;
; What it keeps beside the original's fields, to be quick:
;	udc_next	the count of the timer at which something happens next, udc_at its place in the list of counts, udc_lap what to add to that list
;	udc_limit	open: it closes when its life is below this
;	udc_drone	the count (e_count4) at which the next small core (282) comes
;	udc_look, udc_white	what part 4 shows, and LOOK_FLASH while it is white after a hit (1 = to be looked at again)
;	udc_angle, udc_turns	the rotators: 65536 = a rotator's whole way, the others are half of it apart; what is added in each frame
; From state 20 to 499 it keeps its height, UDC_Y. So the y of the parts 4 and 8 to 11 is set once and the rotators' come from a table.
;
; The rule for all routines here: a state's routine of part 0 is jumped to and does one step. In the fight all states go on at `moves` (it flies, its
; parts go with it), before and after it at `hangs`; 0, 10 and 16 only return. D = PARTS, DB = 0, and A, X, Y, new_* are nobody's between them.
; What differs from the original stands here.
.include "shared_words.inc"
.include "../engine/objects/shared_between.inc"

; LOOK_UNDEAD_CORE_ROTATOR (looks.txt): + 0 to 2
.ifndef LOOP_NONE			; src/sound/own/sound.inc
LOOP_NONE	= 0
.endif

.segment "ENGINE_DATA"
.include "circle_7.inc"
.segment "ENGINE"

OWN_VARS
BOSS_VAR "udc_next", 2
BOSS_VAR "udc_at", 2
BOSS_VAR "udc_lap", 2
BOSS_VAR "udc_limit", 2
BOSS_VAR "udc_drone", 2
BOSS_VAR "udc_look", 2
BOSS_VAR "udc_white", 2
BOSS_VAR "udc_angle", 2
BOSS_VAR "udc_turns", 2
BOSS_VAR "udc_does", 2
BOSS_VAR "udc_i", 2
BOSS_VAR "udc_rest_x", 2			; what is left of its last step (src/engine/objects/shared_between.inc)

UDC_X		= POS($4A000)		; where it waits: 592, 120
UDC_Y		= POS($F000)
UDC_LIFE	= 700
UDC_TILES	= 40			; the width of its room, Ring3
UDC_LEFT_END	= POS($18000)		; it turns there
UDC_RIGHT_END	= UDC_TILES * $2000 - POS($8000)
UDC_FASTEST	= POS($80)
UDC_PULL	= POS(4)
UDC_LAST_FACE	= 200			; below that it opens with the last face
UDC_LOSES	= 50			; it closes earlier when it has lost so much since it opened
UDC_LOSES_TEETH	= 150
UDC_NO_LIMIT	= -16384
UDC_CLOSED	= TIME(201)
UDC_LAP		= TIME(600)
UDC_MOUTH_LAP	= TIME(301)
DRONE_X		= UDC_TILES * $2000 + $40
DRONE_LOW	= TIME(150)		; e_count4: a small core in the lower half of the room, and from 0 again
DRONE_HIGH	= TIME(75)
UDC_SINKS_X	= SPEED($40)
UDC_SINKS_Y	= SPEED($80)
.if STEPS = 50
TURNS_1		= 256			; the original's 1, 2 and 4 of 256
TURNS_2		= 512
TURNS_4		= 1024
.else
TURNS_1		= 213
TURNS_2		= 427
TURNS_4		= 853
.endif
UDC_CLOUDS	= 100
; Where the parts hang, from part 0
BODY_X		= -$4800
FACE_Y		= $800
ROTATOR_LIFE	= 1000

; What happens at a count (AT_COUNT)
DOES_CURLY	= $0001			; the original draws a number for Curly here, who is not in this room: only the comparison build does
DOES_UP		= $0002			; a pellet for the ceiling
DOES_DOWN	= $0004			; ... for the floor
DOES_SPIN	= $0008			; two spinners from one of the rotators
DOES_MOVED	= $0010			; it has just opened: the room shakes, smoke, the rotators
DOES_END	= $0020			; it closes
DOES_LAP	= $0040			; the list goes on with its second line
.macro AT_COUNT count, does
	.if STEPS = 50 .or (does) <> DOES_CURLY
	.word TIME(count), does
	.endif
.endmacro
; This state's list of counts begins. Changes A, X
.macro COUNTS_BEGIN list
	ldx #.loword(list - counts)
	stx a:udc_at
	stz a:udc_lap
	lda f:counts,x
	sta a:udc_next
.endmacro

; ---- The rotators. X = 2 * the place on the way of PART1 and PART6; the others are at the half
.macro ANGLE_PLACE
	.if STEPS = 50
	xba
	and #2 * UDC_PLACES - 1 - 1
	.else
	.repeat 6
	lsr a
	.endrepeat
	and #2 * UDC_PLACES - 1 - 1
	.endif
	tax
.endmacro
.if STEPS = 50
.macro ROTATOR_X there, table, behind
	lda e_x
	.if behind
	sec
	sbc f:table,x
	.else
	clc
	adc f:table,x
	.endif
	sta a:there + r_x
	lda e_x + 2
	.if behind
	sbc #0
	.else
	adc #0
	.endif
	sta a:there + r_x + 2
	lda a:there + r_x
	sec
	sbc #$1000
	sta a:there + r_x
	bcs :+
	dec a:there + r_x + 2
:
.endmacro
.macro ROTATOR_Y there, table, high
	lda f:table,x
	sta a:there + r_y
	lda f:high,x
	sta a:there + r_y + 2
.endmacro
.macro ROTATOR_PAIR front, behind
	ROTATOR_X front, udc_across, 0
	ROTATOR_X behind, udc_across_rear, 1
	ROTATOR_Y front, udc_front, udc_front_high
	ROTATOR_Y behind, udc_rear, udc_rear_high
.endmacro
.else
; Y = the middle of the ellipse, in half pixels, carry set. Leaves both so
.macro ROTATOR_PAIR front, behind
	tya
	sbc f:udc_across,x
	sta a:behind + r_x + 1
	tya
	clc
	adc f:udc_across,x
	sta a:front + r_x + 1
	lda f:udc_front,x
	sta a:front + r_y + 1
	lda f:udc_rear,x
	sta a:behind + r_y + 1
.endmacro
.endif
; They go on, and hang on the Core. Changes A, X, Y
.macro ROTATORS
	lda a:udc_angle
	clc
	adc a:udc_turns
	sta a:udc_angle
	ANGLE_PLACE
	.if STEPS <> 50
	lda e_x + 1
	sec
	sbc #$1000 / 256
	tay
	.endif
	ROTATOR_PAIR PART1, PART6
	txa
	eor #UDC_PLACES			; half of the way
	tax
	.if STEPS <> 50
	sec
	.endif
	ROTATOR_PAIR PART2, PART7
.endmacro

BOSS 7, undead_core
	lda e_state
	cmp #201
	beq closed
	cmp #211
	beq opened
	cmp #221
	beq opened
	cmp #231
	beq opened
	jmp others

; ---- 211, 221, 231: open
flickers:				; white in two steps of four while it shakes
	stz a:udc_white
	lda e_shaking
	beq @plain
	lda a:boss_blink
	and #2
	beq @plain
	lda #LOOK_FLASH
	sta a:udc_white
	lda #1
@plain:	sta a:PART4 + r_frame
	lda a:udc_look
	ora a:udc_white
	sta a:PART4 + r_look
	bra ticks
opened:	unless_tick moves
	inc a:boss_blink		; only its low byte counts
	lda e_shaking
	ora a:udc_white
	bne flickers
; The count of the state, and what happens at it; it closes early when its life is below udc_limit
ticks:	lda e_timer
	inc a
	sta e_timer
	cmp a:udc_next
	beq event
lives:	lda e_hp
	cmp a:udc_limit
	bmi shuts

; ---- The small cores that fly through the room
drones:	lda e_count4
	inc a
	sta e_count4
	cmp a:udc_drone
	bne moves
	jsr drone
	bra moves

; It closes with the next step: state 200
shuts:	lda #200
	sta e_state
	bra moves
event:	jsr happens
	lda a:udc_does
	and #DOES_END
	beq lives
	bra shuts

; ---- 201: closed. udc_next is the count 1, then that at which it may open
closed:	unless_tick moves
	lda e_timer
	inc a
	sta e_timer
	cmp a:udc_next
	bne drones
	jmp closed_event

; ---- moves: it flies, left and right between the ends of the room, faster and faster up to UDC_FASTEST
at_end:	bne turns_left			; at the end: is it beyond?
	lda e_x
	and #$00FF
	beq ways
turns_left:
	lda #DIR_LEFT
	sta e_dir
	bra left
turns_right:
	stz e_dir			; DIR_RIGHT
	bra right
moves:	LAST_PART e_x, a:udc_rest_x
	.if STEPS <> 50
	lda step50
	bne :+
	jmp places
:	.endif
	lda e_x + 1
	cmp #UDC_LEFT_END / 256
	bcc turns_right
	cmp #UDC_RIGHT_END / 256
	bcs at_end
ways:	lda e_dir
	beq right
left:	lda e_xspeed
	cmp #.loword(-UDC_FASTEST)
	bne faster_left
far_left:
	clc
	adc e_x
	sta e_x
	bcs placed
	dec e_x + 2
	bra placed
faster_left:
	sec
	sbc #UDC_PULL
	cmp #.loword(-UDC_FASTEST)
	bpl :+
	lda #.loword(-UDC_FASTEST)
:	sta e_xspeed
	tay				; its sign
	bmi far_left
	bra far_right
right:	lda e_xspeed
	cmp #UDC_FASTEST
	bne faster_right
far_right:
	clc
	adc e_x
	sta e_x
	bcc placed
	inc e_x + 2
	bra placed
faster_right:
	clc
	adc #UDC_PULL
	cmp #UDC_FASTEST + 1
	bmi :+
	lda #UDC_FASTEST
:	sta e_xspeed
	tay				; its sign
	bpl far_right
	bra far_left

; ---- The parts. Only their x: they keep their height. The places are multiples of half a pixel away, so the bytes above the lowest one are enough
placed:	BETWEEN_PART			; in a frame that counts
	SHOWN e_x, e_xspeed, a:udc_rest_x
places:
	.if STEPS = 50
	lda e_x
	sta a:PART4 + r_x
	sta a:PART8 + r_x
	sta a:PART9 + r_x
	sta a:PART10 + r_x
	sta a:PART11 + r_x
	.endif
	lda e_x + 1
	sta a:PART8 + r_x + 1
	sec
	sbc #$4800 / 256
	sta a:PART4 + r_x + 1
	adc #($4800 - $3800) / 256 - 1	; the carry is set, and clear from here on
	sta a:PART11 + r_x + 1
	adc #($3800 + $800) / 256
	sta a:PART10 + r_x + 1
	adc #($3800 - $800) / 256
	sta a:PART9 + r_x + 1
	ROTATORS
	lda e_state
	cmp #231
	beq mouth
	rts

; ---- The last face: from 200 on it opens and closes its mouth, and shoots from 250 on. It has begun at 100
mouth:	unless_tick @done
	lda a:PART3 + r_timer
	inc a
	cmp #UDC_MOUTH_LAP
	bcc :+
	lda #0
:	sta a:PART3 + r_timer
	cmp #TIME(200)
	bcs @opens
@done:	rts
@opens:	bne :+
	lda #SOUND_BIG_CHARGE
	jmp sound_new
:	ldx #LOOK_UNDEAD_CORE_MOUTH
	lsr a
	bcc :+
	ldx #LOOK_UNDEAD_CORE_BROKEN
:	stx a:udc_look
	txa
	ora a:udc_white
	sta a:PART4 + r_look
	lda a:PART3 + r_timer
	cmp #TIME(251)
	bcc @done
	and #15
	cmp #7
	beq @shot
	cmp #1
	bne @done
	lda #SOUND_QUAKE
	jmp sound_new
@shot:	jsr at_face
	.if STEPS = 50
	lda new_x			; the original's face is still where it was a step before
	sec
	sbc e_xspeed
	sta new_x
	lda e_xspeed
	bmi @behind
	bcs @from
	dec new_x + 2
	bra @from
@behind: bcc @from
	inc new_x + 2
@from:	.endif
	jsr plain_new
	lda #TYPE_UD_BLAST
	ldy #128
	jsr create_object
	lda #SOUND_LIGHTNING
	jmp sound_new

; ---- What happens at a count of the timer. Out: udc_does = the list's word DOES_*, udc_next = the count of what comes next, but not behind DOES_END.
; Changes A, X, Y, new_*, udc_at, udc_lap, udc_i
happens:
	ldx a:udc_at
	lda f:counts + 2,x
	sta a:udc_does
	bit #DOES_END
	bne @listed
	bit #DOES_LAP
	beq :+
	lda a:udc_lap
	clc
	adc #UDC_LAP
	sta a:udc_lap
	ldx #.loword(counts_last - counts)
:	inx
	inx
	inx
	inx
	stx a:udc_at
	lda f:counts,x
	clc
	adc a:udc_lap
	sta a:udc_next
@listed:
	.if STEPS = 50
	lda a:udc_does
	and #DOES_CURLY
	beq :+
	ldx #80
	ldy #100
	jsr random_between
:	.endif
	lda a:udc_does
	and #DOES_UP | DOES_DOWN
	beq @spin
	jsr pellet
@spin:	lda a:udc_does
	and #DOES_SPIN
	beq @moved
	jsr spinners
@moved:	lda a:udc_does
	and #DOES_MOVED
	beq @done
	jmp moved
@done:	rts

; When things happen while it is open, for each face: a count of e_timer and what comes then
counts:
counts_skull:
	AT_COUNT 1, DOES_CURLY | DOES_UP | DOES_MOVED
	AT_COUNT 61, DOES_DOWN
	AT_COUNT 101, DOES_CURLY
	AT_COUNT 121, DOES_UP
	AT_COUNT 181, DOES_DOWN
	AT_COUNT 201, DOES_CURLY
	AT_COUNT 241, DOES_UP
	AT_COUNT 301, DOES_CURLY
	AT_COUNT 401, DOES_CURLY | DOES_END
counts_teeth:
	AT_COUNT 1, DOES_SPIN | DOES_MOVED
	.repeat 9, N
	AT_COUNT 41 + 40 * N, DOES_SPIN
	.endrepeat
	AT_COUNT 401, DOES_SPIN | DOES_END
counts_last:
	AT_COUNT 1, DOES_CURLY | DOES_UP | DOES_MOVED
	AT_COUNT 61, DOES_DOWN
	AT_COUNT 101, DOES_CURLY
	AT_COUNT 121, DOES_UP
	AT_COUNT 181, DOES_DOWN
	AT_COUNT 201, DOES_CURLY
	AT_COUNT 241, DOES_UP
	AT_COUNT 301, DOES_CURLY | DOES_DOWN
	AT_COUNT 361, DOES_UP
	AT_COUNT 401, DOES_CURLY
	AT_COUNT 421, DOES_DOWN
	AT_COUNT 481, DOES_UP
	AT_COUNT 501, DOES_CURLY
	AT_COUNT 541, DOES_DOWN
	AT_COUNT 601, DOES_CURLY | DOES_UP | DOES_LAP

; What it makes looks left, stands still and has no parent. Changes A, new_dir, the speeds, new_parent
plain_new:
	stz new_xspeed
	stz new_yspeed
	stz new_parent
	lda #DIR_LEFT
	sta new_dir
	rts
; Out: new_x, new_y = the middle of the face. Changes A
at_face:
	NEW_AT_BODY FACE_Y
	lda new_x
	sec
	sbc #-BODY_X
	sta new_x
	bcs :+
	dec new_x + 2
:	rts

; A pellet (288) from the face to the ceiling or to the floor. A = DOES_UP or DOES_DOWN. Changes A, X, Y, new_*
pellet:	lsr a
	pha				; 1, 2
	jsr plain_new
	pla
	inc a				; DIR_UP, DIR_DOWN
	sta new_dir
	.assert DIR_UP = 2 .and DIR_DOWN = 3, error, "pellet counts on these"
	cmp #DIR_UP
	beq @up
	NEW_AT_BODY POS($2000)
	bra :+
@up:	NEW_AT_BODY -POS($2000)
:	lda new_x
	sec
	sbc #POS($4000)
	sta new_x
	bcs :+
	dec new_x + 2
:	lda #TYPE_UD_PELLET
	ldy #32
	jmp create_object

; Two spinners (285) from one of the rotators, with their sound. Changes A, X, Y, new_*
spinners:
	ldx #0
	ldy #3
	jsr random_between
	asl a
	tax
	lda f:rotators,x
	pha
	lda #SOUND_POP
	jsr sound_new
	plx
	lda a:PARTS + r_x,x
	sec
	sbc #POS($2000)
	sta new_x
	lda a:PARTS + r_x + 2,x
	sbc #0
	sta new_x + 2
	lda a:PARTS + r_y,x
	sta new_y
	lda a:PARTS + r_y + 2,x
	sta new_y + 2
; ... at new_x, new_y
spin_pair:
	jsr plain_new
	jsr @one
	lda #$0400			; the second one is half a turn ahead
	sta new_dir
@one:	lda #TYPE_UD_SPINNER
	BOSS_MAKES
	rts
rotators:
	.word PART1 - PARTS, PART2 - PARTS, PART6 - PARTS, PART7 - PARTS

; A small core (282) at the right end of the room, in the upper half and in the lower half by turns. A = e_count4, which has just come to udc_drone.
; Changes A, X, Y, new_*, e_count4, udc_drone
drone:	cmp #DRONE_HIGH
	beq @high
	stz e_count4
	lda #DRONE_HIGH
	sta a:udc_drone
	ldx #.loword(-1)
	ldy #3
	jsr random_between
	clc
	adc #$14000 / $2000
	bra @there
@high:	lda #DRONE_LOW
	sta a:udc_drone
	ldx #.loword(-3)
	ldy #0
	jsr random_between
	clc
	adc #$6000 / $2000
@there:	; A tiles, 0 to 13, down
	xba
	asl a
	asl a
	asl a
	stz new_y + 2
	asl a
	rol new_y + 2
	asl a
	rol new_y + 2
	sta new_y
	lda #.loword(DRONE_X)
	sta new_x
	lda #.hiword(DRONE_X)
	sta new_x + 2
	jsr plain_new
	lda #TYPE_UDMINI_PLATFORM
	ldy #48
	jmp create_object

; It has opened or closed: the room shakes, smoke before the face, and in the states 201, 221 and 231 the rotators fly another way.
; Changes A, X, Y, new_*, udc_i
moved:	lda #20
	BOSS_FAR_A camera_quake
	lda e_state
	cmp #201
	bne :+
	lda #10
	ldx #0
	ldy #TURNS_2
	bra @turn
:	cmp #221
	bne :+
	lda #20
	ldx #1
	ldy #TURNS_2
	bra @turn
:	cmp #231
	bne @smoke
	lda #30
	ldx #0
	ldy #TURNS_4
@turn:	jsr rotators_are
@smoke:	lda #SOUND_QUAKE
	jsr sound_new
	lda #8
	sta a:udc_i
@cloud:	CLOUD_SPEEDS
	ldx #.loword(-32)
	ldy #16
	jsr random_between
	jsr boss_pixels
	clc
	adc a:PART4 + r_x
	sta new_x
	txa
	adc a:PART4 + r_x + 2
	sta new_x + 2
	lda e_y
	sta new_y
	lda e_y + 2
	sta new_y + 2
	CLOUD
	dec a:udc_i
	bne @cloud
	rts
; The rotators: A = their state, X = the picture, Y = what they turn in a frame. Changes A
rotators_are:
	sty a:udc_turns
	sta a:PART1 + r_state
	sta a:PART2 + r_state
	sta a:PART6 + r_state
	sta a:PART7 + r_state
	txa
	sta a:PART1 + r_frame
	sta a:PART2 + r_frame
	sta a:PART6 + r_frame
	sta a:PART7 + r_frame
	clc
	adc #LOOK_UNDEAD_CORE_ROTATOR
	sta a:PART1 + r_look
	sta a:PART2 + r_look
	sta a:PART6 + r_look
	sta a:PART7 + r_look
	rts

; ---- 201 at a count: it has just closed, or it may open: when it flies to the right, when Misery or Sue is beaten, or with little life
closed_event:
	cmp #1
	bne @opens
	lda #UDC_CLOSED
	sta a:udc_next
	jsr moved
	jmp drones
@opens:	lda e_hp
	cmp #UDC_LAST_FACE
	bmi @last
	lda e_dir
	beq @now			; DIR_RIGHT
	lda e_frame
	bne @now			; one of the two is beaten
	inc a:udc_next			; not yet: again in the next step
	jmp drones
@last:	inc e_count3
	lda #230
	bra @sound
@now:	lda e_count3
	inc a
	sta e_count3
	cmp #3
	lda #210
	bcc @sound
	lda #220
@sound:	sta e_state
	lda #SOUND_THRUST
	jsr sound_new
	jmp moves

; ---- All other states. A = its state
others:	LAST_PART e_x, a:udc_rest_x	; if it flew until now
	lda e_state
	IS_STATE 501, sinks
	IS_STATE 1000, blows_up
	IS_STATE 1001, ends
	IS_STATE 200, to_closed
	IS_STATE 210, to_skull
	IS_STATE 220, to_teeth
	IS_STATE 230, to_last
	IS_STATE 500, to_sinks
	IS_STATE 1, comes
	IS_STATE 15, shows
	IS_STATE 20, begins
	rts				; 0, 10, 16: nothing moves

; It comes, closed, with all its parts, and waits
comes:	lda #10
	sta e_state
	BEGIN_FIELDS first, first_end
	lda #DRONE_HIGH
	sta a:udc_drone
	lda #LOOK_UNDEAD_CORE_CLOSED
	sta a:udc_look
	inc a:boss_harmless		; no part of it has damage, is solid or has a script
	jmp hangs
; It shows its face
shows:	inc e_state
	lda #DIR_LEFT
	sta e_dir
	lda #10
	sta a:PART3 + r_state
	stz a:PART4 + r_frame
	lda #LOOK_UNDEAD_CORE_SKULL
	sta a:udc_look
	sta a:PART4 + r_look
	jsr moved
	jmp hangs
; The fight begins: open
begins:	lda #210
	sta e_state
	lda #DIR_LEFT
	sta e_dir
	lda #5
	ldx #0
	ldy #TURNS_1
	jsr rotators_are
	jsr moved
	jmp moves

; 200: closed. The face cannot be shot now, and the boxes 8 to 10 let shots through
to_closed:
	inc e_state
	stz e_timer
	stz a:PART3 + r_state
	jsr shut_look
	lda #BIT_STOPS_SHOTS
	trb a:PART8 + r_bits
	trb a:PART9 + r_bits
	trb a:PART10 + r_bits
	lda #BIT_SHOOTABLE
	trb a:PART11 + r_bits
	lda #1
	sta a:udc_next
	lda #LOOP_NONE
	BOSS_FAR_A fsound_loop
	jmp closed
; Its picture is the closed one. Changes A
shut_look:
	lda #2
	sta a:PART4 + r_frame
	lda #LOOK_UNDEAD_CORE_CLOSED
	sta a:PART4 + r_look
	sta a:udc_look
	stz a:udc_white
	rts

; 210, 220 and 230 (to_last): each sets its limit and its list, and opens
to_skull:
	lda e_hp
	sec
	sbc #UDC_LOSES
	sta a:udc_limit
	COUNTS_BEGIN counts_skull
	lda #10
	ldx #LOOK_UNDEAD_CORE_SKULL
	bra opens
to_teeth:
	stz e_count3
	lda e_hp
	sec
	sbc #UDC_LOSES_TEETH
	cmp #UDC_LAST_FACE
	bpl :+
	lda #UDC_LAST_FACE
:	sta a:udc_limit
	COUNTS_BEGIN counts_teeth
	lda #20
	ldx #LOOK_UNDEAD_CORE_TEETH
; It opens. A = the state of the face (part 3), X = its picture. The boxes stop shots, the face can be shot, and the fight goes on
opens:	sta a:PART3 + r_state
	stx a:udc_look
	inc e_state
	stz e_timer
	lda #1				; flickers shows it
	sta a:udc_white
	lda #BIT_STOPS_SHOTS
	tsb a:PART8 + r_bits
	tsb a:PART9 + r_bits
	tsb a:PART10 + r_bits
	lda #BIT_SHOOTABLE
	tsb a:PART11 + r_bits
	jmp opened
to_last:
	lda #.loword(UDC_NO_LIMIT)
	sta a:udc_limit
	COUNTS_BEGIN counts_last
	lda #SOUND_POP
	jsr sound_new
	jsr at_face			; six spinners: left of the face, above and below it
	lda new_x
	sec
	sbc #POS($2000)
	sta new_x
	bcs :+
	dec new_x + 2
:	jsr spin_pair
	jsr at_face
	lda new_y
	sec
	sbc #POS($2000)
	sta new_y
	bcs :+
	dec new_y + 2
:	jsr spin_pair
	jsr at_face
	lda new_y
	clc
	adc #POS($2000)
	sta new_y
	bcc :+
	inc new_y + 2
:	jsr spin_pair
	lda #TIME(100)
	sta a:PART3 + r_timer
	lda #31
	ldx #LOOK_UNDEAD_CORE_MOUTH
	jmp opens

; ---- 501: beaten, it sinks in smoke
to_sinks:
	inc e_state
	stz e_timer
	stz e_xspeed
	stz e_yspeed
	stz a:PART3 + r_state
	lda #LOOP_NONE
	BOSS_FAR_A fsound_loop
	jsr shut_look
	lda #5
	ldx #0
	ldy #TURNS_1
	jsr rotators_are
	lda #20
	BOSS_FAR_A camera_quake
	.ifdef POOLS
	lda #128
	ldy #64
	ldx #UDC_CLOUDS
	jsr boss_smokes
	.else
	lda #UDC_CLOUDS
	sta a:udc_i
@cloud:	CLOUD_SPEEDS
	lda #128
	ldy #64
	jsr boss_place_near
	jsr plain_new
	lda #TYPE_CLOUD
	ldy #0				; these take the first free places
	jsr create_object
	dec a:udc_i
	bne @cloud
	.endif
	lda #TYPE_UDMINI_PLATFORM
	jsl obj_delete_type
	lda #BIT_STOPS_SHOTS | BIT_SHOOTABLE
	trb a:PART11 + r_bits
	lda #BIT_STOPS_SHOTS
	.repeat 11, N
	trb a:.ident(.sprintf("PART%d", N)) + r_bits
	.endrepeat
sinks:	unless_tick @down
	lda e_timer
	inc a
	sta e_timer
	and #15
	beq @end
	CLOUD_SPEEDS
	lda #64
	ldy #32
	jsr boss_place_near
	CLOUD
@end:	lda e_timer
	cmp #TIME(201)
	bcc @down
	stz e_timer
	lda #1000
	sta e_state
@down:	lda e_x
	clc
	adc #UDC_SINKS_X
	sta e_x
	bcc :+
	inc e_x + 2
:	lda e_y
	clc
	adc #UDC_SINKS_Y
	sta e_y
	bcc hangs
	inc e_y + 2

; ---- The parts at any height, all bits: while it comes and while it sinks
hangs:	HANG_AT PART4, e_x, BODY_X
	HANG_AT PART4, e_y, 0
	HANG_AT PART8, e_x, 0
	HANG_AT PART8, e_y, -$4000
	HANG_AT PART9, e_x, $3800
	HANG_AT PART9, e_y, 0
	HANG_AT PART10, e_x, $800
	HANG_AT PART10, e_y, $4000
	HANG_AT PART11, e_x, -$3800
	HANG_AT PART11, e_y, $800
	lda a:PART1 + r_state
	bne :+
	stz a:udc_turns			; it has not begun to fly
:	ROTATORS
	.repeat 4, N			; the table knows only the height of the fight
	.if N < 2
	ldx #(N + 1) * RECORD_SIZE
	.else
	ldx #(N + 4) * RECORD_SIZE
	.endif
	jsr @lower
	.endrepeat
	rts
; A rotator down by as much as the Core is below UDC_Y. X = its part less PARTS. Changes A, Y
@lower:	lda a:PARTS + r_y,x
	.if STEPS <> 50
	and #$FF00			; its lowest byte is from the frame before
	.endif
	clc
	adc e_y
	tay
	lda a:PARTS + r_y + 2,x
	adc e_y + 2
	pha
	tya
	sec
	sbc #.loword(UDC_Y)
	sta a:PARTS + r_y,x
	pla
	sbc #.hiword(UDC_Y)
	sta a:PARTS + r_y + 2,x
	rts

; ---- 1000: it blows up
blows_up:
	unless_tick hangs_far
	lda #100
	BOSS_FAR_A camera_quake
	lda e_timer
	inc a
	sta e_timer
	and #7
	bne :+
	BOSS_SOUND SOUND_BLAST
:	lda #72
	ldy #64
	jsr boss_place_near
	D_ZERO
	lda #0				; the original's spread of 1 is less than a pixel
	ldx #1
	jsr smoke_right
	D_PARTS
	lda e_timer
	cmp #TIME(101)
	bcc hangs_far
	stz e_timer
	inc e_state
	BOSS_STAR
	BOSS_SOUND SOUND_EXPLOSION
hangs_far:
	jmp hangs
; 1001: the white star covers it; then all of it is gone, with the missiles of the fights before
ends:	unless_tick hangs_far
	lda #40
	BOSS_FAR_A camera_quake
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(51)
	bcc hangs_far
	BOSS_GONE
	.repeat BOSS_PARTS, N
	stz a:.ident(.sprintf("PART%d", N)) + r_type
	.endrepeat
	lda #TYPE_X_MISSILE
	jsl obj_delete_type
	lda #TYPE_MISERY_MISSILE
	jsl obj_delete_type
	rts

; What it has from the beginning
.macro BEGINS_ROTATOR there
	BEGINS there, r_type, PART_ALIVE
	BEGINS there, r_hp, ROTATOR_LIFE
	BEGINS there, r_sounds, SOUND_GROWL
	BEGINS there, r_bits, BIT_NO_WALLS
	BEGINS there, r_look, LOOK_UNDEAD_CORE_ROTATOR
	BEGINS_BOX there, 0, POS($3000), POS($2000), POS($2000)
	BEGINS there, r_view_front, 32
	BEGINS there, r_view_top, 20
.endmacro
.macro BEGINS_STOP there, type, which, back, high	; one of the boxes that stop shots
	BEGINS there, r_type, type
	BEGINS there, r_bits, BIT_NO_WALLS
	BEGINS there, r_count3, which
	BEGINS_BOX there, 0, back, high, high
.endmacro
first:	BEGINS PART0, r_bits, BIT_STOPS_SHOTS | BIT_NO_WALLS | BIT_KILL_EVENT | BIT_SHOWS_DAMAGE
	BEGINS PART0, r_hp, UDC_LIFE
	BEGINS PART0, r_sounds, SOUND_MACHINE_HURT
	BEGINS PART0, r_event, 1000
	BEGINS_AT PART0, UDC_X, UDC_Y
	BEGINS_ROTATOR PART1
	BEGINS_ROTATOR PART2
	BEGINS_ROTATOR PART6
	BEGINS_ROTATOR PART7
	BEGINS PART6, r_count3, 1
	BEGINS PART7, r_count3, 1
	BEGINS PART4, r_type, PART_ALIVE
	BEGINS PART4, r_state, 11
	BEGINS PART4, r_bits, BIT_NO_WALLS
	BEGINS PART4, r_frame, 2
	BEGINS PART4, r_look, LOOK_UNDEAD_CORE_CLOSED
	BEGINS PART4, r_view_front, 36
	BEGINS PART4, r_view_top, 56
	BEGINS_STOP PART8, PART_ALIVE, 0, POS($5000), POS($2000)
	BEGINS_STOP PART9, PART_ALIVE, 1, POS($4800), POS($3000)
	BEGINS_STOP PART10, PART_ALIVE, 2, POS($5800), POS($1000)
	BEGINS_STOP PART11, PART_OF_0, 3, POS($2800), POS($2800)
first_end:
