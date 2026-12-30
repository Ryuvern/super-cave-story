; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 267
; NAME doctor_frenzied
; BANK 4
; BETWEEN x=doctor_rest_x y=doctor_rest_y
; The Doctor's second form (type 267, room 65; the script makes it when the first one, 263, is beaten): he jumps, dashes, throws bats and teleports in
; a fixed row (@row), and sheds red energy all the time. The original's 0x459D80. His states stand at their labels; a state without one does nothing
; of its own.
; e_timer2 = which attack of his row is next, 0 to 10; e_doctor_life = his life when he came down; e_xmark, e_ymark = where he teleports to, or
; the place around which he trembles. e_own_10 = how much of his picture is cut off, for the drawing: CUT_* + rows.
; crystal_x, crystal_y: where the red crystals (257) circle.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_between.inc"
DOCTOR_FASTEST	= POS($5FF)
DOCTOR_CLOSED	= 28			; rows gone at each end, 2 more in each step. From 24 on nothing is left of his 48
DOCTOR_ROWS	= 48
CUT_BOTH	= $0200
CUT_ABOVE	= $0C00			; and drawn 16 pixels higher: he stands so much lower while he dissolves
EARLY_PLACES	= 170
DOCTOR_SPARKS	= 100
.ifdef POOLS
DOCTOR_AT_ONCE	= 20			; of them in one step: the pool takes 24, and he sheds some of his own
.else
DOCTOR_AT_ONCE	= DOCTOR_SPARKS
.endif
OWN_FIELDS
OWN "doctor_life", 2
OWN "doctor_waits", 2			; sparks of his shower that come in the next steps
OWN "doctor_rest_x", 2
OWN "doctor_rest_y", 2
OWN "doctor_unused", 2			; so that the next one is e_own_10
OWN "doctor_cut", 2
	.include "shared_moves.inc"
	.include "shared_last_fight.inc"

; new = pos + A pixels, A from -100 to 100. Changes A, w_2
.macro DOCTOR_BESIDE pos, new
	.local @minus, @upper
	sta w_2
	asl a
	xba
	and #$FF00
	clc
	adc pos
	sta new
	lda w_2
	bmi @minus
	lda #0
	bra @upper
@minus:	lda #$FFFF
@upper:	adc pos + 2
	sta new + 2
.endmacro
; A = random(-most, most) of the original's speeds, times 3 when it says so, for this build. Changes X, Y, t_1 to t_3, and w_2 for the three times
.macro DOCTOR_ANY_SPEED three
	ldx #.loword(-512)
	ldy #512
	jsr random_between
	.ifnblank three
	sta w_2
	asl a
	clc
	adc w_2
	.endif
	SPEED_IS_A
.endmacro

	ROUTINE doctor_frenzied
	.ifdef POOLS
	lda e_state
	beq @no_shower			; not his own yet
	lda e_doctor_waits
	beq @no_shower
	jsr @showers
@no_shower:
	.endif
	FLIES_BEGINS e_doctor_rest_x, e_doctor_rest_y
	lda e_state
	cmp #42
	bcs @far
	asl a
	tax
	jmp (.loword(@states),x)
@far:	sec
	sbc #100
	cmp #4
	bcs @further
	asl a
	tax
	jmp (.loword(@teleports),x)
@further:
	lda e_state
	cmp #500
	jeq @beaten
	cmp #501
	jeq @trembles
	cmp #510
	jeq @dissolves_now
	cmp #511
	jeq @dissolves
	cmp #520
	jne @ends
	; 520: the crystals leave through the ceiling
	stz e_damage
	lda #.loword(-$4000)
	sta crystal_y
	lda #.hiword(-$4000)
	sta crystal_y + 2
	jmp @ends

	; 0, 1, 2: he appears out of the first form, where the crystals are
@first:	.ifdef POOLS
	stz e_doctor_waits
	.endif
	ldx #DIR_LEFT
	lda p_x
	cmp crystal_x
	lda p_x + 2
	sbc crystal_x + 2
	bmi :+
	ldx #DIR_RIGHT
:	stx e_dir
	PICTURE_CHANGED
	lda crystal_x
	cpx #DIR_LEFT
	beq @begins_left
	clc
	adc #$C00
	sta e_x
	lda crystal_x + 2
	adc #0
	bra @x_known
@begins_left:
	sec
	sbc #$C00
	sta e_x
	lda crystal_x + 2
	sbc #0
@x_known:
	sta e_x + 2
	lda crystal_y
	sta e_y
	lda crystal_y + 2
	sta e_y + 2
	lda e_x
	PUT_X
	lda e_y
	PUT_Y
@second:
	lda #2
	sta e_state
@appears:
	lda #POS($80)
	jsr @falls_by
	inc e_timer
	SHOWS_IN_TURN 0, 3
	jmp @ends

	; 5, 6: out of breath
@sinks:	inc e_state
	SHOWS 1
	stz e_animtimer
@breathes:
	lda #POS($80)
	jsr @falls_by
	SHOWS_ROUND TIME(40), 1, 2
	jmp @ends

	; 7, 8: the fight begins
@begins:
	inc e_state
	stz e_timer
	SHOWS 3
@waits:	lda #POS($40)
	jsr @falls_by
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(40) + 1
	jcc @ends
	lda #10
	sta e_state
	jmp @ends

	; 10, 11: on the ground between two attacks
@lands:	inc e_state
	BITS_ON BIT_STOPS_SHOTS
	stz e_xspeed
	stz e_timer
	stz e_animtimer
	SHOWS 1
	lda e_hp
	sta e_doctor_life
@stands:
	lda #POS($80)
	jsr @falls_by
	FACE_PLAYER
	stz o_1				; 1 = he was hurt much since he landed
	lda e_doctor_life
	sec
	sbc #20
	cmp e_hp
	bmi :+
	beq :+
	inc o_1
:	lda e_touch
	bmi @on_floor
	SHOWS 4
	bra @counts
@on_floor:
	lda o_1
	beq @calm
	lda e_frame
	cmp #6
	beq @counts
	lda p_touch
	bpl @counts
	WITHIN e_x, p_x, POS($6000), @counts
	jsr @bursts
	bra @counts
@calm:
	SHOWS_ROUND TIME(10), 1, 2
@counts:
	inc e_timer
	lda o_1
	bne @next
	lda e_timer
	cmp #TIME(30) + 1
	jcc @ends
@next:	lda e_timer2
	inc a
	cmp #11
	bcc :+
	lda #0
:	sta e_timer2
	asl a
	tax
	lda f:@row,x
	sta e_state
	cmp #15
	jne @ends
	stz e_timer			; the high jump counts on from here instead, so it comes at once
	jmp @ends

	; 15: a jump at Quote
@crouches:
	SHOWS 3
	FACE_PLAYER
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(20) + 1
	jcc @ends
	lda #.loword(-POS($600))
@jumps:	sta e_yspeed
	inc e_state
	stz e_animtimer
	SHOWS 4
	lda #POS($400)
	ldx e_dir
	cpx #DIR_LEFT
	bne :+
	lda #.loword(-POS($400))
:	sta e_xspeed
	jmp @ends

	; 16: in the air
@flies:	lda #POS($40)
	jsr @falls_by
	FACE_PLAYER
	SHOWS_ROUND TIME(1), 4, 5
@came_down:
	lda e_touch
	jpl @ends
	lda e_yspeed
	jeq @ends
	jmi @ends
	lda #17
	sta e_state
	jmp @ends

	; 17, 18: he lands and slides
@quakes:
	inc e_state
	stz e_timer
	QUAKE TIME(10)
	SOUND SOUND_QUAKE
@slides:
	SHOWS 3
	SLOWS e_xspeed, 8192, 7
	lda #POS($80)
	jsr @falls_by
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(10) + 1
	jcc @ends
	lda #10
	sta e_state
	jmp @ends

	; 20, 21: arms out: a bat every third step
@arms_out:
	inc e_state
	stz e_timer
@throws:
	SHOWS 6
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(20) + 1
	jcc @ends
	ldx #3
	jsr divide
	dey
	jne @thrown
	NEW_PLAIN
	DOCTOR_ANY_SPEED
	sta new_yspeed
	ldx #256
	ldy #512
	jsr random_between
	asl a
	asl a
	SPEED_IS_A
	sta new_xspeed
	lda e_dir
	cmp #DIR_LEFT
	bne @to_right
	lda #0
	sec
	sbc new_xspeed
	sta new_xspeed
	NEW_BESIDE -POS($1000), -POS($800)
	bra @bat
@to_right:
	stz new_dir			; DIR_RIGHT
	NEW_BESIDE POS($1000), -POS($800)
@bat:	MAKE TYPE_DOCTOR_BAT
	SOUND SOUND_ENERGY_SHOT
@thrown:
	lda e_timer
	cmp #TIME(90) + 1
	jcc @ends
	lda #10
	sta e_state
	jmp @ends

	; 30, 31, 32: a dash with the elbow. No shot hurts him from here to its end
@draws_back:
	inc e_state
	stz e_timer
	BITS_ON BIT_SOFT
	BITS_OFF BIT_SHOOTABLE
@aims:	SHOWS 3
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(20) + 1
	jcc @ends
	inc e_state
	stz e_timer
	SHOWS 7
	BITS_ON BIT_FRONT_ONLY
	lda #10
	sta e_damage
	SOUND SOUND_POP
	lda #DOCTOR_FASTEST
	ldx e_dir
	cpx #DIR_LEFT
	bne :+
	lda #.loword(-DOCTOR_FASTEST)
:	sta e_xspeed
	jmp @ends
@dashes:
	stz e_yspeed
	inc e_timer
	SHOWS_IN_TURN 7, 8
	lda e_touch
	and #TOUCH_LEFT | TOUCH_RIGHT
	bne @wall
	lda e_timer
	cmp #TIME(30) + 1
	jcc @ends
	lda #18
	bra @stops
@wall:	lda #15
@stops:	sta e_state
	stz e_timer
	lda #5
	sta e_damage
	BITS_OFF BIT_SOFT | BIT_FRONT_ONLY
	BITS_ON BIT_SHOOTABLE
	jmp @ends

	; 40, 41: a high jump; above Quote he drops onto him
@crouches_low:
	SHOWS 3
	FACE_PLAYER
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(20) + 1
	jcc @ends
	lda #.loword(-POS($800))
	jmp @jumps
@flies_high:
	lda #POS($40)
	jsr @falls_by
	SHOWS_ROUND TIME(1), 4, 5
	lda e_y				; is Quote below him?
	cmp p_y
	lda e_y + 2
	sbc p_y + 2
	jpl @came_down
	WITHIN e_x, p_x, POS($1000), @not_above
	lda #16
	sta e_state
	lda #DOCTOR_FASTEST
	sta e_yspeed
	stz e_xspeed
@not_above:
	jmp @came_down

	; 100 to 103: he teleports to a place above Quote
@leaves:
	inc e_state
	stz e_timer
	BITS_OFF BIT_STOPS_SHOTS | BIT_SHOOTABLE
	stz e_damage
	SOUND SOUND_TELEPORT
@closes:
	inc e_timer
	inc e_timer
	lda e_timer
	cmp #DOCTOR_CLOSED + 1
	jcc @ends
	inc e_state
	stz e_timer
	SHOWS 0
	lda p_y
	sec
	sbc #$4000
	tax
	lda p_y + 2
	sbc #0
	bmi @too_high
	bne @high_enough
	cpx #$8000
	bcs @high_enough
@too_high:
	lda #0
	ldx #$8000
@high_enough:
	stx e_ymark
	sta e_ymark + 2
	ldx p_x
	lda p_x + 2
	bmi @too_left
	bne @not_left
	cpx #$8000
	bcs @mark_x
@too_left:
	lda #0
	ldx #$8000
	bra @mark_x
@not_left:
	cmp #4				; $48000 at the most
	bcc @mark_x
	bne @too_right
	cpx #$8000
	bcc @mark_x
@too_right:
	lda #4
	ldx #$8000
@mark_x:
	stx e_xmark
	sta e_xmark + 2
	jmp @ends

@away:
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(40) + 1
	jcc @ends
	inc e_state
	lda #DOCTOR_CLOSED
	sta e_timer
	SHOWS 4
	stz e_yspeed
	lda e_xmark
	sta e_x
	lda e_xmark + 2
	sta e_x + 2
	lda e_ymark
	sta e_y
	PUT_Y
	lda e_ymark + 2
	sta e_y + 2
	lda e_x
	PUT_X
	FACE_PLAYER
	jmp @ends

@opens:
	dec e_timer
	dec e_timer
	beq @is_there
	jpl @ends
@is_there:
	lda #16
	sta e_state
	BITS_ON BIT_STOPS_SHOTS | BIT_SHOOTABLE
	lda #5
	sta e_damage
	lda #.loword(-POS($200))
	sta e_yspeed
	stz e_xspeed
	jmp @ends

	; 500: beaten, he falls, and his bats are gone
@beaten:
	lda #TYPE_DOCTOR_BAT
	CALL_FAR obj_delete_type
	BITS_OFF BIT_SHOOTABLE
	SHOWS 4
	lda #POS($20)
	jsr @falls_by
	stz e_xspeed
	lda e_touch
	jpl @ends
	inc e_state
	stz e_timer
	jsr @marks
	FACE_PLAYER
	jmp @ends

	; 501: he trembles until the script goes on
@trembles:
	SHOWS 9
	inc e_timer
	jsr @shakes
	jmp @ends

	; 510, 511: he dissolves from the top, a row in 8 steps
@dissolves_now:
	inc e_state
	stz e_timer
	SHOWS 9
	jsr @marks
	lda e_y
	clc
	adc #$2000
	sta e_y
	PUT_Y
	bcc :+
	inc e_y + 2
:	BITS_ON BIT_NO_WALLS
@dissolves:
	QUAKE TIME(2)
	inc e_timer
	lda e_timer
	ldx #6
	jsr divide
	cpy #3
	bne :+
	SOUND SOUND_POP
:	jsr @shakes
	lda e_timer
	cmp #TIME(352) + 1
	bcc @ends
	SHOWS 0
	inc e_state

	; ---- The end of every step. The crystals get his place before he moves, or the one to which he teleports
@ends:	lda e_state
	cmp #11
	bcc @moves
	cmp #501
	bcs @moves
	cmp #102
	beq @there
	lda e_x
	sta crystal_x
	lda e_x + 2
	sta crystal_x + 2
	lda e_y
	sta crystal_y
	lda e_y + 2
	sta crystal_y + 2
	bra @moves
@there:	lda e_xmark
	sta crystal_x
	lda e_xmark + 2
	sta crystal_x + 2
	lda e_ymark
	sta crystal_y
	lda e_ymark + 2
	sta crystal_y + 2
@moves:	lda e_xspeed
	MOVE_BY_A e_x
	lda e_yspeed
	cmp #DOCTOR_FASTEST + 1
	bmi :+
	lda #DOCTOR_FASTEST
	sta e_yspeed
:	MOVE_BY_A e_y

	; What is seen of him
	ldx #0
	lda e_frame
	beq @unseen
	lda e_state
	cmp #101
	beq @both_ends
	cmp #103
	beq @both_ends
	cmp #511
	bne @seen
	lda e_timer
	lsr a
	lsr a
	lsr a
	ora #CUT_ABOVE
	bra @cut
@both_ends:
	lda e_timer
	cmp #DOCTOR_ROWS / 2
	bcs @unseen
	ora #CUT_BOTH
@cut:	tax
@seen:	cpx e_doctor_cut
	beq @cut_told
	stx e_doctor_cut
	PICTURE_CHANGED
	THIS_HANDLE
	jsr object_cut
@cut_told:
	lda e_behind
	cmp #NOT_DRAWN
	bne @holds
	SHOW
	bra @holds
@unseen:
	stz e_doctor_cut
	lda e_behind
	cmp #NOT_DRAWN
	beq @holds
	HIDE
@holds:	; The drawing hears whether he moves. On a floor his fall is none
	lda #0
	ldx e_xspeed
	beq :+
	lda #CHAIN_CLOSER | HOLD_ACROSS
:	ldx e_yspeed
	beq @told
	bmi @down
	ldx e_touch
	bpl @down
	sta w_2				; ... but along a slope he goes down
	txa
	and #TOUCH_SLOPE_L | TOUCH_SLOPE_R
	beq @flat
	lda w_2
	beq @told
	bra @down
@flat:	lda w_2
	bra @told
@down:	ora #CHAIN_CLOSER | HOLD_DOWN
@told:	sta w_2
	ldx e_behind
	lda f:RECORDS + r_draw,x
	and #CHAIN_HANDLE
	ora w_2
	sta f:RECORDS + r_draw,x

	; Red energy: now and then, or from the row at which his picture begins by now
	lda e_state
	cmp #510
	bcs @sprays
	cmp #102
	beq @end
	cmp #103
	beq @end
	jsr random_next
	and #3
	cmp #2
	bne @end
	ldx #.loword(-8)
	ldy #4
	jsr random_between
	DOCTOR_BESIDE e_y, new_y
	jsr @across
	lda e_xspeed
	SPEED_IS_A
	sta new_xspeed
	stz new_yspeed
	lda #LATE_PLACES
	jsr @sheds
@end:	jmp @finish
@sprays:
	cmp #512
	bcs @end
	lda #4
	sta o_1
@spray:	ldx #.loword(-512)
	ldy #0
	jsr random_between
	asl a
	SPEED_IS_A
	sta new_yspeed
	stz new_xspeed
	lda o_1
	cmp #3
	bcc :+
	DOCTOR_ANY_SPEED
	sta new_xspeed
:	jsr @across
	lda #336			; (336 - timer) / 8 rows above his middle, rounded towards 0
	sec
	sbc e_timer
	bpl :+
	clc
	adc #7
:	cmp #$8000
	ror a
	cmp #$8000
	ror a
	cmp #$8000
	ror a
	eor #$FFFF
	inc a
	DOCTOR_BESIDE e_y, new_y
	lda #EARLY_PLACES
	jsr @sheds
	dec o_1
	jne @spray
	jmp @finish

; @across: new_x = a place by chance, 16 pixels at most beside his middle, for a spark at new_y. Changes A, X, Y, t_1 to t_3, w_2
@across:
	ldx #.loword(-16)
	ldy #16
	jsr random_between
	DOCTOR_BESIDE e_x, new_x
	rts
; @sheds: ... the spark (270) flies down and is nobody's. A = where its place is looked for from. Changes A, X, Y, t_*, new_dir, new_parent
@sheds:	tay
	lda #DIR_DOWN
	sta new_dir
	stz new_parent
	lda #TYPE_RED_ENERGY
	jmp create_object

; @bursts: in reach, and hurt much: he hurls Quote away in a shower of sparks, and Quote loses 5 life, unless he was hurt a moment ago. Keeps o_1,
; which @counts still needs. Changes A, X, Y, t_*, h_*, w_1, w_2, o_2, new_*, Quote's speed
@bursts:
	SHOWS 6
	lda #5
	jsr player_hurt
	CALL_NEAR death_early
	QUAKE TIME(10)
	SOUND SOUND_QUAKE
	lda #.loword(-SPEED($400))
	sta p_yspeed
	ldx #SPEED($5FF)
	lda p_x
	cmp e_x
	lda p_x + 2
	sbc e_x + 2
	bpl :+
	ldx #.loword(-SPEED($5FF))
:	stx p_xspeed
	lda #DOCTOR_SPARKS
; @showers: A of them are still to come: as many as a step takes come now, the others wait in e_doctor_waits. Keeps o_1. Changes A, X, Y, t_*, w_2,
; o_2, new_*
@showers:
	.ifdef POOLS
	cmp #DOCTOR_AT_ONCE
	bcs @too_many
	sta o_2
	stz e_doctor_waits
	bra @spark
@too_many:
	sbc #DOCTOR_AT_ONCE		; C = 1
	sta e_doctor_waits
	lda #DOCTOR_AT_ONCE
	.endif
	sta o_2
@spark:	DOCTOR_ANY_SPEED three
	sta new_yspeed
	DOCTOR_ANY_SPEED three
	sta new_xspeed
	ldx #.loword(-16)
	ldy #16
	jsr random_between
	DOCTOR_BESIDE e_y, new_y
	jsr @across
	lda #EARLY_PLACES
	jsr @sheds
	dec o_2
	jne @spark
	rts

; @marks: his place across is the one around which he trembles. Changes A
@marks:	lda e_x
	sta e_xmark
	lda e_x + 2
	sta e_xmark + 2
	rts
; @shakes: ... two steps there, two a pixel to the right of it, by e_timer. Changes A
@shakes:
	lda e_xmark + 2
	sta e_x + 2
	lda e_timer
	and #2
	eor #2
	xba				; 0 or 512
	clc
	adc e_xmark
	sta e_x
	bcc :+
	inc e_x + 2
:	rts
; @falls_by: his speed down grows by A. Changes A
@falls_by:
	clc
	adc e_yspeed
	sta e_yspeed
	rts

; His attacks in their fixed row, as states: e_timer2 counts through them
@row:	.word 15, 40, 100, 30, 15, 15, 30, 100, 20, 40, 15
; The routines of the states 100 to 103, and of 0 to 41
@teleports:
	.word .loword(@leaves), .loword(@closes), .loword(@away), .loword(@opens)
@states:
	.word .loword(@first), .loword(@second), .loword(@appears), .loword(@ends), .loword(@ends), .loword(@sinks), .loword(@breathes)
	.word .loword(@begins), .loword(@waits), .loword(@ends), .loword(@lands), .loword(@stands), .loword(@ends), .loword(@ends)
	.word .loword(@ends), .loword(@crouches), .loword(@flies), .loword(@quakes), .loword(@slides), .loword(@ends)
	.word .loword(@arms_out), .loword(@throws)
	.repeat 8
	.word .loword(@ends)
	.endrepeat
	.word .loword(@draws_back), .loword(@aims), .loword(@dashes)
	.repeat 7
	.word .loword(@ends)
	.endrepeat
	.word .loword(@crouches_low), .loword(@flies_high)
@finish:
	.if STEPS <> 50
	lda e_state			; no walls count for him where he dissolves
	cmp #511
	jcs @shown
	.endif
	FLIES_ENDS e_doctor_rest_x, e_doctor_rest_y, , @shown
