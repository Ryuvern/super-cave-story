; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; BOSS 4 core top 11 segment ENGINE look body
; The Core (Almond): the original's routine 0x474400 with those of its parts (0x4739B0, 0x473BD0, 0x473DE0, 0x474340).
; Parts: 0 its life and its place, without a picture; 4 the body on layer 2; 1 2 3 6 7 the small cores, which shots push away but never hurt; 8 to 11 four
; boxes that stop shots, 11 is its open mouth, whose hits take the life of part 0. Part 5, the body's right half, never comes: the picture of part 4
; has both halves, and nobody else asks for it. Nothing of it hurts Quote or touches him.
; States of part 0: 0 begins, 10 waits for its script, 200 closed for 400 steps, 210 open, 220 it blows (every fourth time, instead of 210), 500 it is
; beaten, 600 it goes away. The scripts set 200, 500 and 600. Of the small cores: 10 wait, 100 fly to a new place, 120 flicker, 130 shoot, 140 stay,
; 200 leave.
;
; At 60 steps it counts on the clock of 50, and its body keeps the original's own steps while it hovers: a pull of 4, a limit of $80, and it is shown
; between two of them (src/engine/objects/shared_between.inc). core_rest_x, core_rest_y: what is left of the last one.
; The small cores and their marks: PULL_NEARER of shared_words.inc.
;
; What it keeps beside the original's fields, to be quick:
;	core_at		where the state stands in its list of counts (below: counts): what happens next
;	core_next	... and the count of the timer at which it does
;	core_limit	open: it closes when its life is below this (count4 - 200)
;	e_xmark, e_ymark	of part 0: where Quote was (count1, count2), kept only for states 220 to 299, which are not told of him any more. The states
;			before ask for him directly. Of the small cores: their marks (count1, count2)
; e_look is made again when e_frame changes, and nowhere else.
;
; The rule for all routines here: D = PARTS and DB = 0, only `mini` runs with D = one small core; new_* and A, X, Y are nobody's between them. A
; state's routine is jumped to, does one step of part 0 and goes on to `parts`, which puts the parts to their places and gives each small core its step.
; shared_made.inc is written by src/engine/make_objects.py: the places of what types of objects share, here of core_blows, curly_time, curly_x and
; curly_y.
.include "shared_words.inc"
.include "../engine/objects/shared_between.inc"
.include "shared_made.inc"

; LOOK_CORE_MINI (looks.txt): + 0 lit, 1 flickers, 2 dark
.ifndef LOOP_CORE			; src/sound/own/sound.inc
LOOP_NONE	= 0
LOOP_CORE	= 2
.endif

.segment "ENGINE"

OWN_VARS
BOSS_VAR "core_next", 2
BOSS_VAR "core_limit", 2
BOSS_VAR "core_at", 2
BOSS_VAR "core_rest_x", 2
BOSS_VAR "core_rest_y", 2
BOSS_VAR "core_i", 2
BOSS_VAR "core_lit", 2		; offset of the small core that begins to flicker in this very step, 0 = none

CORE_X		= POS($9A000)		; where it hangs: 1232, 224
CORE_Y		= POS($1C000)
CORE_LIFE	= 650
CORE_BESIDE	= POS($14000)		; it wants to be so far to the right of him
CORE_FASTEST	= POS($80)
CORE_PULL	= POS(4)
CORE_LOSES	= 200			; it closes earlier when it has lost so much since it opened
CORE_WIND	= ACCEL($20)		; how it blows Quote away
CORE_WIND_BIT	= $20			; PLAYER_WIND of src/player: no friction in his next step
CORE_LEAVES_X	= POS($7E000)		; beaten: it drifts to 1008, 176
CORE_LEAVES_Y	= POS($16000)
CORE_DRIFTS	= SPEED($80)
CORE_FADES	= TIME(112)		; a line of the body in each step
CORE_BLAST	= SPEED($600)
CORE_SHOT	= SPEED($400)
CORE_LEFT	= POS($4800)		; from its middle to that of the body's left half
CORE_MOUTH_X	= POS($3800)
CORE_CLOUDS	= 32
MINI_LIFE	= 1000
MINI_PUSHED	= SPEED($400)		; its mark goes so far to the right in each step after a hit
MINI_LEAVES	= ACCEL($20)
MINI_GONE	= 80 * $2000 + $4000	; 32 pixels behind the end of the room, which is 80 tiles wide

; The body's picture: 0 open, 1 open and white, 2 closed, 3 nothing
.macro BODY_IS frame, look
	lda #frame
	sta a:PART4 + r_frame
	.if (look) = 0
	stz a:PART4 + r_look
	.else
	lda #look
	sta a:PART4 + r_look
	.endif
.endmacro
; A small core's (D = the part)
.macro MINI_IS frame
	lda #frame
	sta e_frame
	lda #LOOK_CORE_MINI + frame
	sta e_look
.endmacro
; The things that happen at a count: DOES_*, or the offset of the small core that begins to flicker
DOES_GHOST	= 1
DOES_CURLY	= 2			; Curly beside Quote sees that it is open
DOES_BLAST	= 4
DOES_END	= 8
.macro AT_COUNT count, does
	.word TIME(count), does
.endmacro
; This state's list of counts begins. Changes A, X
.macro COUNTS_BEGIN list
	ldx #.loword(list - counts)
	stx a:core_at
	lda f:counts,x
	sta a:core_next
.endmacro

; Pulled across (or down) with the limit. In: Y and A = the low and the high word of its place less Quote's or the kept one, the flags of A;
; aside: so far from that is its mark. Changes A, Y
.macro PULLED speed, aside
	.local @less, @more, @store, @none
	.if (aside) <> 0
	cpy #.loword(aside)
	sbc #.hiword(aside)
	.endif
	bmi @less
	bne @more
	cpy #.loword(aside)
	beq @none			; just there: no pull
@more:	lda speed
	sec
	sbc #CORE_PULL
	cmp #.loword(-CORE_FASTEST)
	bpl @store
	lda #.loword(-CORE_FASTEST)
	bra @store
@none:	lda speed
	bra @store
@less:	lda speed
	clc
	adc #CORE_PULL
	cmp #CORE_FASTEST + 1
	bmi @store
	lda #CORE_FASTEST
@store:	sta speed
.endmacro
; Its place less another one, for PULLED. Out: Y and A = the low and the high word, the flags of A
.macro AWAY_FROM pos, mark
	lda pos
	sec
	sbc mark
	tay
	lda pos + 2
	sbc mark + 2
.endmacro

; What is left of its last step comes first: then it is where the original has it. Changes A
.macro CORE_WHOLE_STEP
	LAST_PART e_x, a:core_rest_x
	LAST_PART e_y, a:core_rest_y
.endmacro
; ... and that is all of a frame that does not count: on to `parts`
.macro CORE_STEP_BEGINS
	CORE_WHOLE_STEP
	.if STEPS <> 50
	lda step50
	bne :+
	jmp parts
:	.endif
.endmacro
; After a step at 60: how much of it is shown in this frame, and what is left for the next one. Nothing at 50. Changes A, X, Y
.macro CORE_STEP_ENDS
	BETWEEN_PART
	SHOWN e_x, e_xspeed, a:core_rest_x
	SHOWN e_y, e_yspeed, a:core_rest_y
.endmacro

BOSS 4, core
	lda e_state
	cmp #201
	beq closed
	cmp #211
	beq open
	cmp #221
	bne :+
	jmp blows
:	jmp others

; ---- 201: closed. All that it does hangs on the counts (counts_closed)
closed:	unless_tick near_him
	lda e_timer
	inc a
	sta e_timer
	cmp a:core_next
	bmi near_him
	jsr happens
	and #DOES_END
	beq near_him
	jmp closed_ends

; ---- 211: open (the entry is `open`): its counts are counts_open, and it closes at their end or when it has lost more than CORE_LOSES points
flickers:
	jsr flicker
	bra open_shown
open_event:
	jsr happens
	and #DOES_END
	beq open_life
shuts:	lda #200
	sta e_state
	BODY_IS 2, LOOK_CORE_CLOSED
	jsr moves_on
	lda a:core_lit			; when one began just now it still does
	beq near_him
	tax
	lda #120
	sta a:PARTS + r_state,x
	bra near_him
open:	unless_tick near_him
	lda e_shaking
	ora a:PART4 + r_frame		; open and plain: 0
	bne flickers
open_shown:
	stz a:core_lit
	lda e_timer
	inc a
	sta e_timer
	cmp a:core_next
	bpl open_event
open_life:
	lda e_hp
	cmp a:core_limit
	bmi shuts

; ---- It follows Quote: its mark is CORE_BESIDE to the right of him, and his height
near_him:
	CORE_STEP_BEGINS
	AWAY_FROM e_x, p_x
	PULLED e_xspeed, CORE_BESIDE
	MOVE_BY_A e_x
	AWAY_FROM e_y, p_y
	PULLED e_yspeed, 0
	MOVE_BY_A e_y
	CORE_STEP_ENDS

; ---- The parts, each in its turn: the body and the boxes hang on part 0, then the small cores. Every state comes here at last
parts:	HANG_AT PART4, e_x, -CORE_LEFT
	lda e_y
	sta a:PART4 + r_y
	sta a:PART9 + r_y
	lda e_y + 2
	sta a:PART4 + r_y + 2
	sta a:PART9 + r_y + 2
	lda e_x
	sta a:PART8 + r_x
	lda e_x + 2
	sta a:PART8 + r_x + 2
	HANG_AT PART8, e_y, -POS($4000)
	HANG_AT PART9, e_x, CORE_MOUTH_X
	HANG_AT PART10, e_x, POS($800)
	HANG_AT PART10, e_y, POS($4000)
	HANG_AT PART11, e_x, -CORE_MOUTH_X
	HANG_AT PART11, e_y, POS($800)
	lda a:PART4 + r_state		; 11 nearly always
	cmp #50
	bcs body_goes
minis:	.repeat 5, N
	pea PARTS + (N + 1 + 2 * (N / 3)) * RECORD_SIZE	; 1, 2, 3, 6, 7
	pld
	lda e_type
	beq :+
	jsr mini
:	.endrepeat
	pea PARTS
	pld
	rts
body_goes:
	jsr body_sinks
	bra minis

; ---- 221: it blows him to the left, in every frame, with drops in the wind and three blasts at the end (counts_blow)
blows:	lda p_xspeed
	sec
	sbc #CORE_WIND
	sta p_xspeed
	lda #CORE_WIND_BIT
	tsb p_flags
	unless_tick chases
	inc e_timer
	jsr wind_drop
	lda e_shaking
	ora a:PART4 + r_frame
	beq :+
	jsr flicker
:	lda e_timer
	cmp a:core_next
	bmi chases
	jsr happens
	and #DOES_END
	beq chases
	lda #200
	sta e_state
	BODY_IS 2, LOOK_CORE_CLOSED
	jsr moves_on
; ---- States 220 to 299 are not told of him any more: their mark is where he was before
chases:	CORE_STEP_BEGINS
	AWAY_FROM e_x, e_xmark
	PULLED e_xspeed, CORE_BESIDE
	MOVE_BY_A e_x
	AWAY_FROM e_y, e_ymark
	PULLED e_yspeed, 0
	MOVE_BY_A e_y
	CORE_STEP_ENDS
	jmp parts

; Something happens at this count of e_timer: what the list says there, and core_next becomes the count behind it. Out: A = the list's word: DOES_*, or
; the offset of the small core that begins to flicker. Changes A, X, Y, o_1, core_lit, curly_time, curly_x,
; curly_y, and new_* when it makes something
happens:
	ldx a:core_at
	lda f:counts + 2,x
	sta o_1
	and #DOES_END
	bne :+				; the list goes no further
	lda f:counts + 4,x
	sta a:core_next
	inx
	inx
	inx
	inx
	stx a:core_at
:	lda o_1
	and #$FFF0
	beq :+
	sta a:core_lit
	tax				; this small core begins
	lda #120
	sta a:PARTS + r_state,x
:	lda o_1
	and #DOES_CURLY
	beq @ghost
	ldx #TIME(80)
	ldy #TIME(100)
	jsr random_between
	sta curly_time
	lda a:PART11 + r_x
	sta curly_x
	lda a:PART11 + r_x + 2
	sta curly_x + 2
	lda a:PART11 + r_y
	sta curly_y
	lda a:PART11 + r_y + 2
	sta curly_y + 2
@ghost:	lda o_1
	and #DOES_GHOST
	beq @blast
	jsr ghost
@blast:	lda o_1
	and #DOES_BLAST
	beq @done
	jsr blast
@done:	lda o_1
	rts

; When things happen in the three states: a count of e_timer and what comes then. In all of them the five small cores begin to flicker
; one after the other, every 30 steps from 80 to 200
counts:
counts_closed:
	AT_COUNT 80, 1 * RECORD_SIZE
	AT_COUNT 110, 2 * RECORD_SIZE
	AT_COUNT 140, 3 * RECORD_SIZE
	AT_COUNT 170, 6 * RECORD_SIZE
	AT_COUNT 200, 7 * RECORD_SIZE
	AT_COUNT 401, DOES_END
counts_open:
	AT_COUNT 1, DOES_CURLY | DOES_GHOST
	AT_COUNT 21, DOES_GHOST
	AT_COUNT 41, DOES_GHOST
	AT_COUNT 61, DOES_GHOST
	AT_COUNT 80, 1 * RECORD_SIZE
	AT_COUNT 81, DOES_GHOST
	AT_COUNT 101, DOES_CURLY | DOES_GHOST
	AT_COUNT 110, 2 * RECORD_SIZE
	AT_COUNT 121, DOES_GHOST
	AT_COUNT 140, 3 * RECORD_SIZE
	AT_COUNT 141, DOES_GHOST
	AT_COUNT 161, DOES_GHOST
	AT_COUNT 170, 6 * RECORD_SIZE
	AT_COUNT 181, DOES_GHOST
	AT_COUNT 200, 7 * RECORD_SIZE
	AT_COUNT 201, DOES_CURLY
	AT_COUNT 301, DOES_CURLY
	AT_COUNT 401, DOES_CURLY | DOES_END
counts_blow:
	AT_COUNT 80, 1 * RECORD_SIZE
	AT_COUNT 110, 2 * RECORD_SIZE
	AT_COUNT 140, 3 * RECORD_SIZE
	AT_COUNT 170, 6 * RECORD_SIZE
	AT_COUNT 200, 7 * RECORD_SIZE
	AT_COUNT 300, DOES_BLAST
	AT_COUNT 350, DOES_BLAST
	AT_COUNT 400, DOES_BLAST
	AT_COUNT 401, DOES_END

; 201 is over: it opens, or every fourth time it blows
closed_ends:
	lda #SOUND_THRUST
	jsr sound_new
	BODY_IS 0, LOOK_CORE_OPEN
	ldx #210
	lda e_count3
	inc a
	cmp #4
	bmi :+
	lda p_x				; where he is now stays its mark
	sta e_xmark
	lda p_x + 2
	sta e_xmark + 2
	lda p_y
	sta e_ymark
	lda p_y + 2
	sta e_ymark + 2
	ldx #220
	lda #0
:	sta e_count3
	stx e_state
	jsr moves_on
	jmp near_him

; The body shows whether it is hit: white in two steps of four. Changes A, boss_blink
flicker:
	lda e_shaking
	beq @plain
	lda a:boss_blink		; one byte in the original
	inc a
	and #$00FF
	sta a:boss_blink
	and #2
	bne @plain
	BODY_IS 1, LOOK_CORE_OPEN | LOOK_FLASH
	rts
@plain:	BODY_IS 0, LOOK_CORE_OPEN
	rts

; It opens or closes: the room shakes, all small cores fly to new places, smoke in front of it. Changes A, X, Y, new_*, core_i
moves_on:
	lda #20
	BOSS_FAR_A camera_quake
	lda #100
	jsr minis_state
	lda #SOUND_QUAKE
	jsr sound_new
	lda #8
	sta a:core_i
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
	lda a:PART4 + r_y
	sta new_y
	lda a:PART4 + r_y + 2
	sta new_y + 2
	CLOUD
	dec a:core_i
	bne @cloud
	rts
; All small cores get state A. Changes nothing else
minis_state:
	sta a:PART1 + r_state
	sta a:PART2 + r_state
	sta a:PART3 + r_state
	sta a:PART6 + r_state
	sta a:PART7 + r_state
	rts

; A ghost (179), 16 to 48 pixels to the left of its middle and up to 64 above or below it, by chance. Changes A, X, Y, new_*
ghost:	ldx #.loword(-64)
	ldy #64
	jsr random_between
	jsr boss_pixels
	clc
	adc e_y
	sta new_y
	txa
	adc e_y + 2
	sta new_y + 2
	ldx #.loword(-48)
	ldy #.loword(-16)
	jsr random_between
	jsr boss_pixels
	clc
	adc e_x
	sta new_x
	txa
	adc e_x + 2
	sta new_x + 2
	stz new_xspeed
	stz new_yspeed
	lda #179
; An object of type A, for which new_x, new_y and the speeds are said: it looks to the left and has no parent. Changes A, X, Y
makes:	pha
	lda #DIR_LEFT
	sta new_dir
	stz new_parent
	pla
	BOSS_MAKES
	rts

; A blast (218) towards him, from 40 pixels in front of it, with its sound. Changes A, X, Y, new_*, w_1
blast:	NEW_AT_BODY 0
	jsr angle_to_player
	ldx #CORE_BLAST
	jsr aims
	lda new_x
	sec
	sbc #.loword(POS($5000))
	sta new_x
	lda new_x + 2
	sbc #.hiword(POS($5000))
	sta new_x + 2
	lda #TYPE_CORE_BLAST
	jsr makes
	lda #SOUND_LIGHTNING
	jmp sound_new
; new_xspeed, new_yspeed = the speed X at the angle A. Changes A, X, Y, w_1
aims:	stx w_1
	pha
	jsr sine_times
	sta new_yspeed
	pla
	jsr cosine_times
	sta new_xspeed
	rts

; A drop (199) in its wind, somewhere around him. Changes A, X, Y, new_*
wind_drop:
	ldx #.loword(-160)
	ldy #160
	jsr random_between
	jsr boss_pixels
	clc
	adc p_y
	sta new_y
	txa
	adc p_y + 2
	sta new_y + 2
	ldx #.loword(-50)
	ldy #150
	jsr random_between
	asl a				; two pixels each
	jsr boss_pixels
	clc
	adc p_x
	sta new_x
	txa
	adc p_x + 2
	sta new_x + 2
	stz new_xspeed
	stz new_yspeed
	lda #TYPE_FAN_DROP
	jmp makes

; ---- All other states of part 0. A = its state
others:	CORE_WHOLE_STEP			; if it hovered until now
	lda e_state
	IS_STATE 501, beaten
	IS_STATE 601, goes
	IS_STATE 200, to_closed
	IS_STATE 210, to_open
	IS_STATE 220, to_blows
	IS_STATE 500, to_beaten
	IS_STATE 600, to_goes
	IS_STATE 0, first

; It has no mark: on with the speed it has
coasts:	lda e_xspeed
	MOVE_BY_A e_x
	lda e_yspeed
	MOVE_BY_A e_y
	jmp parts

; 200, 210, 220: each of the three long states begins with its list of counts and goes on in it at once. Its mouth can be shot in the last two
to_closed:
	inc e_state
	stz e_timer
	lda #0
	sta core_blows
	lda #BIT_SHOOTABLE
	trb a:PART11 + r_bits
	COUNTS_BEGIN counts_closed
	lda #LOOP_NONE
	BOSS_FAR_A fsound_loop
	jmp closed
to_open:
	inc e_state
	stz e_timer
	lda e_hp
	sta e_count4
	sec
	sbc #CORE_LOSES
	sta a:core_limit
	lda #BIT_SHOOTABLE
	tsb a:PART11 + r_bits
	COUNTS_BEGIN counts_open
	jmp open
to_blows:
	inc e_state
	stz e_timer
	lda #1
	sta core_blows
	lda #BIT_SHOOTABLE
	tsb a:PART11 + r_bits
	COUNTS_BEGIN counts_blow
	lda #100
	BOSS_FAR_A camera_quake
	lda #LOOP_CORE
	BOSS_FAR_A fsound_loop
	jmp blows

; ---- 501: beaten, it drifts to the middle of the room and shakes in smoke. The script waits for it
beaten:	unless_tick drifts
	lda e_timer
	inc a
	sta e_timer
	and #15
	beq :+
	CLOUD_SPEEDS
	ldy #32
	lda #64
	jsr boss_place_near
	CLOUD
:	lda e_timer
	ldx #POS($200)
	jsr shakes_by
drifts:	lda e_x
	cmp #.loword(CORE_LEAVES_X)
	lda e_x + 2
	sbc #.hiword(CORE_LEAVES_X)
	bmi @right
	lda #.loword(-CORE_DRIFTS)
	bra :+
@right:	lda #CORE_DRIFTS
:	MOVE_BY_A e_x
	lda e_y
	cmp #.loword(CORE_LEAVES_Y)
	lda e_y + 2
	sbc #.hiword(CORE_LEAVES_Y)
	bmi @down
	lda #.loword(-CORE_DRIFTS)
	bra :+
@down:	lda #CORE_DRIFTS
:	MOVE_BY_A e_y
	jmp coasts

; It shakes by X: two counts of the timer (A) to the left, two to the right. Changes A
shakes_by:
	and #2
	bne @left
	txa
	bra :+
@left:	txa
	eor #$FFFF
	inc a
:	MOVE_BY_A e_x
	rts

; 500: no more wind, the small cores leave, a large cloud, and nothing of it can be shot or stops a shot any more
to_beaten:
	inc e_state
	stz e_timer
	stz e_xspeed
	stz e_yspeed
	lda #LOOP_NONE
	BOSS_FAR_A fsound_loop
	BODY_IS 2, LOOK_CORE_CLOSED
	lda #200
	jsr minis_state
	lda #20
	BOSS_FAR_A camera_quake
	.ifdef POOLS
	lda #128
	ldy #64
	ldx #CORE_CLOUDS
	jsr boss_smokes
	.else
	lda #CORE_CLOUDS
	sta a:core_i
@cloud:	CLOUD_SPEEDS
	ldy #64
	lda #128
	jsr boss_place_near
	CLOUD
	dec a:core_i
	bne @cloud
	.endif
	lda #BIT_STOPS_SHOTS | BIT_SHOOTABLE
	.repeat 12, N
	.if N <> 5
	trb a:.ident(.sprintf("PART%d", N)) + r_bits
	.endif
	.endrepeat
	jmp beaten

; ---- 601: it goes, line by line (body_sinks), and shakes
goes:	unless_tick :+
	inc e_timer
	lda e_timer
	ldx #POS($800)
	jsr shakes_by
:	jmp coasts
to_goes:
	inc e_state
	lda #50
	sta a:PART4 + r_state
	lda #BIT_STOPS_SHOTS
	trb a:PART8 + r_bits
	trb a:PART9 + r_bits
	trb a:PART10 + r_bits
	trb a:PART11 + r_bits
	bra goes

; The body, once it goes: one line less in each step, from below (boss_lines). A = part 4's state: 50 it begins, 51 it goes, 100 it is gone. Changes A
body_sinks:
	cmp #51
	beq @sinks
	cmp #50
	bne @gone
	lda #51
	sta a:PART4 + r_state
	lda #CORE_FADES
	sta a:PART4 + r_timer
	sta a:boss_lines
@sinks:	unless_tick @done
	dec a:PART4 + r_timer
	lda a:PART4 + r_timer
	sta a:boss_lines
	bne @done
	lda #100
	sta a:PART4 + r_state
@gone:	BODY_IS 3, 0
@done:	rts

; ---- mini: one step of a small core. In: D = its part. Keeps D. Changes A, X, Y, w_*, new_*. In all states a hit moves its mark to the right (@hit)
mini:	lda e_state
	cmp #140
	beq @stays
	cmp #101
	beq @flies
	IS_STATE 131, @shoots
	IS_STATE 121, @flickers
	jmp @others
@flies:	unless_tick @stays
	inc e_timer
	lda e_timer
	cmp #TIME(51)
	bne @stays
	MINI_IS 0
@stays:	PULL_FACTOR PULL_16
	PULL_NEARER e_x, e_xmark, 4
	PULL_NEARER e_y, e_ymark, 4
@hit:	lda e_shaking
	bne @moved
	rts
@moved:	lda #MINI_LIFE			; shots push it away and take nothing
	sta e_hp
	lda e_xmark
	clc
	adc #MINI_PUSHED
	sta e_xmark
	bcc :+
	inc e_xmark + 2
:	rts

; 131: two shots (178) towards him, two steps apart, and then it stays
@shoots:
	PULL_FACTOR PULL_16
	PULL_NEARER e_x, e_xmark, 4
	PULL_NEARER e_y, e_ymark, 4
	unless_tick @no_shot
	inc e_timer
	lda e_timer
	cmp #TIME(1)
	beq @shot
	cmp #TIME(3)
	beq @shot
	cmp #TIME(51)
	bpl :+
@no_shot:
	jmp @hit
:	lda #140
	sta e_state
	MINI_IS 0
	jmp @hit
@shot:	NEW_AT_BODY 0			; = at this part
	jsr angle_to_player
	pha
	ldx #.loword(-2)
	ldy #2
	jsr random_between
	clc
	adc 1,s
	plx
	and #$00FF
	ldx #CORE_SHOT
	jsr aims
	lda #TYPE_CORE_SHOT
	jsr makes
	lda #SOUND_ENERGY_SHOT
	jsr sound_new
	jmp @hit

; 120, 121: it flickers for 20 steps, the sign that it will shoot
@to_flickers:
	lda #121
	sta e_state
	stz e_timer
@flickers:
	unless_tick @flickered
	lda e_timer
	inc a
	sta e_timer
	and #2
	beq @dim
	MINI_IS 0
	bra :+
@dim:	MINI_IS 1
:	lda e_timer
	cmp #TIME(21)
	bmi @flickered
	lda #130
	sta e_state
@flickered:
	jmp @hit

; 100, 120, 130 and 200, which last one step, 10, in which it waits, and 201, in which it leaves. A = the state
@others:
	cmp #201
	beq @leaves
	IS_STATE 100, @to_flies
	cmp #120
	beq @to_flickers
	cmp #130
	beq @to_shoots
	cmp #200
	beq @to_leaves
	jmp @hit			; 10: it waits
; 200, 201: the Core is beaten; it leaves to the right, faster and faster
@to_leaves:
	lda #201
	sta e_state
	MINI_IS 2
	stz e_xspeed
	stz e_yspeed
@leaves:
	lda e_xspeed
	clc
	adc #MINI_LEAVES
	sta e_xspeed
	MOVE_BY_A e_x
	lda #.loword(MINI_GONE)
	cmp e_x
	lda #.hiword(MINI_GONE)
	sbc e_x + 2
	bpl :+
	stz e_type
:	jmp @hit
; 130: its mark is where it is, 24 to 48 pixels further to the right
@to_shoots:
	lda #131
	sta e_state
	MINI_IS 2
	stz e_timer
	ldx #24
	ldy #48
	jsr random_between
	jsr boss_pixels
	clc
	adc e_x
	sta e_xmark
	txa
	adc e_x + 2
	sta e_xmark + 2
	ldx #.loword(-4)
	ldy #4
	jsr random_between
	jsr boss_pixels
	clc
	adc e_y
	sta e_ymark
	txa
	adc e_y + 2
	sta e_ymark + 2
	jmp @shoots
; 100: its mark is a new place around part 0
@to_flies:
	lda #101
	sta e_state
	MINI_IS 2
	stz e_timer
	ldx #.loword(-128)
	ldy #32
	jsr random_between
	jsr boss_pixels
	clc
	adc a:PARTS + r_x
	sta e_xmark
	txa
	adc a:PARTS + r_x + 2
	sta e_xmark + 2
	ldx #.loword(-64)
	ldy #64
	jsr random_between
	jsr boss_pixels
	clc
	adc a:PARTS + r_y
	sta e_ymark
	txa
	adc a:PARTS + r_y + 2
	sta e_ymark + 2
	lda #BIT_SHOOTABLE
	tsb e_bits
	jmp @flies

; ---- 0: it comes with all its parts, and waits
first:	lda #10
	sta e_state
	lda #BIT_STOPS_SHOTS | BIT_NO_WALLS | BIT_KILL_EVENT | BIT_SHOWS_DAMAGE
	sta e_bits
	lda #CORE_LIFE
	sta e_hp
	lda #SOUND_MACHINE_HURT
	sta e_sounds
	lda #1000
	sta e_event
	lda #.loword(CORE_X)
	sta e_x
	lda #.hiword(CORE_X)
	sta e_x + 2
	lda #.loword(CORE_Y)
	sta e_y
	lda #.hiword(CORE_Y)
	sta e_y + 2
	BEGIN_FIELDS begins, begins_end
	inc a:boss_harmless		; no part has damage, is solid or has a script
	jmp coasts

.macro BEGINS_MINI there, right, down
	BEGINS there, r_type, PART_ALIVE
	BEGINS there, r_state, 10
	BEGINS there, r_hp, MINI_LIFE
	BEGINS there, r_sounds, SOUND_GROWL
	BEGINS there, r_bits, BIT_STOPS_SHOTS | BIT_NO_WALLS
	BEGINS there, r_frame, 2
	BEGINS there, r_look, LOOK_CORE_MINI + 2
	BEGINS_AT there, CORE_X + right, CORE_Y + down
	BEGINS_BOX there, 0, POS($3000), POS($2000), POS($2000)
	BEGINS_VIEW there, 32, 0, 20, 0
.endmacro
.macro BEGINS_STOP there, type, which, back, high	; one of the boxes that stop shots
	BEGINS there, r_type, type
	BEGINS there, r_bits, BIT_STOPS_SHOTS | BIT_NO_WALLS
	BEGINS there, r_count3, which
	BEGINS_BOX there, 0, back, high, high
.endmacro
begins:	BEGINS_MINI PART1, -POS($1000), -POS($8000)
	BEGINS_MINI PART2, POS($2000), 0
	BEGINS_MINI PART3, -POS($1000), POS($8000)
	BEGINS_MINI PART6, -POS($6000), -POS($4000)
	BEGINS_MINI PART7, -POS($6000), POS($4000)
	BEGINS PART4, r_type, PART_ALIVE
	BEGINS PART4, r_state, 11
	BEGINS PART4, r_bits, BIT_NO_WALLS
	BEGINS PART4, r_frame, 2
	BEGINS PART4, r_look, LOOK_CORE_CLOSED
	BEGINS_VIEW PART4, 36, 0, 56, 0
	BEGINS_STOP PART8, PART_ALIVE, 0, POS($5000), POS($2000)
	BEGINS_STOP PART9, PART_ALIVE, 1, POS($4800), POS($3000)
	BEGINS_STOP PART10, PART_ALIVE, 2, POS($5800), POS($1000)
	BEGINS_STOP PART11, PART_OF_0, 3, POS($2800), POS($2800)
begins_end:
