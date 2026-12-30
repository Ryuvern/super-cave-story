; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; BOSS 2 balfrog top 2 segment ENGINE look pictures
; Balfrog (Frog). The original's routine 0x479030 with its two helpers.
; Parts: 0 the body, whose life counts and which the walls stop; 1 the head with the mouth, which can be shot while the mouth is open and
; whose hits take the life of part 0; 2 the box of the body. 1 and 2 stop shots.
; States: 0 waits; 10 Balrog becomes Balfrog; 20 flickers; 100 stands, 102 crouches, 103 gets up, 104 jumps; 110 slides, 112 crouches,
; 113 the mouth is open and he spits (108), 114 it shuts, and after the third time 120, the jump to the ceiling: 121 to 124. 130 he is
; beaten, 132 flickers between Balfrog and Balrog, 140 Balrog falls, 142 stands and 143 leaves upwards. The scripts set 10, 20, 100 and 130.
;
; At 60 steps: falls, jumps, slides and the ways of the parts go on in every frame, the counts wait for the clock of 50.
;
; What it keeps beside the original's fields:
;	balfrog_made	not 0: state 0 has set up the parts. In the original it does so in every step of the room
;	balfrog_i	clouds or frogs still to come, while a loop makes them
;
; The rule for all routines here: a state's routine is jumped to (balfrog_states), does one step of it and ends in balfrog_falls, which moves him and
; the two boxes. D = PARTS, DB = 0, and A, X, Y are nobody's between them.
.include "shared_asks.inc"
.segment "ENGINE"

OWN_VARS
BOSS_VAR "balfrog_made", 2
BOSS_VAR "balfrog_i", 2
; LOOK_BALFROG_BODY is the number of his first picture (looks.txt): + e_frame, 0 to 8; 0 is no picture

BALFROG_X	= POS($C000)		; 96, 200
BALFROG_Y	= POS($19000)
BALFROG_LIFE	= 300
BALFROG_EVENT	= 1000
BALFROG_FALL	= ACCEL($40)
BALFROG_FASTEST	= SPEED($5FF)
BALFROG_ACROSS	= SPEED($200)
BALFROG_MOUTH	= POS($4000)		; where the shots begin: 32 pixels before him, 8 above
BALFROG_MOUTH_Y	= POS($1000)
BALFROG_HEAD	= POS($3000)		; part 1: 24 pixels before him
BALFROG_SHOTS	= 16
BALFROG_HURTS	= 90			; so much life, and the mouth shuts
BALFROG_SMOKE	= 12			; pixels to each side
FROG_PLACES	= 128
DIR_FALLS	= 4			; the frogs begin in the air
.if STEPS = 50
BALFROG_JUMP	= $400
BALFROG_LEAPS	= $A00
BALFROG_LEAVES	= $A00
SLIDE_9		= 7282			; 65536 / 9 and / 11
SLIDE_9_ROUNDS	= 8
SLIDE_11	= 5958
SLIDE_11_ROUNDS	= 10
.else
BALFROG_JUMP	= 844			; as high as the original's: a gravity of 44
BALFROG_LEAPS	= 2118
BALFROG_LEAVES	= SPEED($A00 - $40) + BALFROG_FALL	; every step has the same speed, less one gravity
SLIDE_9		= 6128			; 65536 * (1 - (8 / 9) ^ (5 / 6)) and with 10 / 11
SLIDE_9_ROUNDS	= 10
SLIDE_11	= 5004
SLIDE_11_ROUNDS	= 13
.endif

; He shows picture `number` from now on
.macro FROG_SHOWS number
	lda #number
	sta e_frame
	.if (number) = 0
	stz e_look
	.else
	lda #LOOK_BALFROG_BODY + (number)
	sta e_look
	.endif
.endmacro
; One more in `field`, in a frame that counts; on to balfrog_falls unless it is above `count`
.macro FROG_COUNTS field, count
	.local @waits, @there
	unless_tick @waits
	lda field
	inc a
	sta field
	cmp #(count) + 1
	bcs @there
@waits:	jmp balfrog_falls
@there:
.endmacro
; e_xspeed less a part of it, rounded towards 0 as the original's division
.macro FROG_SLIDES part, rounds
	.local left, done
	lda e_xspeed
	beq done
	bmi left
	clc
	adc #rounds
	sta FACTOR_1
	lda #part
	sta FACTOR_2
	lda e_xspeed
	sec
	sbc PRODUCT + 2
	sta e_xspeed
	bra done
left:	eor #$FFFF
	clc
	adc #rounds + 1
	sta FACTOR_1
	lda #part
	sta FACTOR_2
	lda e_xspeed
	clc
	adc PRODUCT + 2
	sta e_xspeed
done:
.endmacro
; His view box: so many pixels above and below his middle
.macro FROG_VIEW top, bottom
	lda #top
	sta e_view_top
	lda #bottom
	sta e_view_bottom
.endmacro

BOSS 2, balfrog
	lda e_state
	asl a
	tax
	jmp (.loword(balfrog_states),x)

; ---- The end of every state: he falls and moves, and the two boxes go along
balfrog_falls:
	lda e_yspeed
	clc
	adc #BALFROG_FALL
	cmp #BALFROG_FASTEST + 1
	bmi :+
	lda #BALFROG_FASTEST
:	sta e_yspeed
	MOVE_BY_A e_y
	lda e_xspeed
	beq :+
	MOVE_BY_A e_x
:	lda e_frame			; with the pictures 1 to 5, those of Balfrog
	beq @done
	cmp #6
	bcs @done
	asl a
	tax
	lda e_x
	sta a:PART2 + r_x
	lda e_x + 2
	sta a:PART2 + r_x + 2
	lda e_y
	sta a:PART2 + r_y
	clc
	adc f:balfrog_heads - 2,x	; higher than he is, so the upper word of it is -1
	sta a:PART1 + r_y
	lda e_y + 2
	sta a:PART2 + r_y + 2
	adc #$FFFF
	sta a:PART1 + r_y + 2
	lda e_dir
	bne @left
	lda e_x
	clc
	adc #.loword(BALFROG_HEAD)
	sta a:PART1 + r_x
	lda e_x + 2
	adc #.hiword(BALFROG_HEAD)
	sta a:PART1 + r_x + 2
@done:	rts
@left:	lda e_x
	sec
	sbc #.loword(BALFROG_HEAD)
	sta a:PART1 + r_x
	lda e_x + 2
	sbc #.hiword(BALFROG_HEAD)
	sta a:PART1 + r_x + 2
	rts
balfrog_heads:				; how high the head is, for the pictures 1 to 5
	.word .loword(-POS($3000)), .loword(-POS($2800)), .loword(-POS($2000)), .loword(-POS($2000)), .loword(-POS($5600))

; ---- State 0: the script has not shown him yet
balfrog_waits:
	lda #.loword(BALFROG_X)
	sta e_x
	lda #.hiword(BALFROG_X)
	sta e_x + 2
	lda #.loword(BALFROG_Y)
	sta e_y
	lda #.hiword(BALFROG_Y)
	sta e_y + 2
	lda a:balfrog_made
	beq :+
	jmp balfrog_falls
:	inc a:balfrog_made
	stz e_dir			; DIR_RIGHT
	lda #48
	sta e_view_front
	sta e_view_top
	lda #32
	sta e_view_back
	lda #16
	sta e_view_bottom
	lda #SOUND_LARGE_HURT		; the sound of a hit
	sta e_sounds
	sta a:PART1 + r_sounds
	sta a:PART2 + r_sounds
	lda #POS($3000)
	sta e_hit_front
	sta e_hit_back
	sta a:PART2 + r_hit_front
	sta a:PART2 + r_hit_back
	lda #POS($2000)
	sta e_hit_top
	sta e_hit_bottom
	sta a:PART2 + r_hit_top
	sta a:PART2 + r_hit_bottom
	sta a:PART1 + r_hit_front
	sta a:PART1 + r_hit_top
	sta a:PART1 + r_hit_back
	sta a:PART1 + r_hit_bottom
	lda #3
	sta e_size
	sta a:PART1 + r_size
	sta a:PART2 + r_size
	lda #BALFROG_EVENT
	sta e_event
	lda #BIT_KILL_EVENT | BIT_SHOWS_DAMAGE
	tsb e_bits
	lda #BIT_STOPS_SHOTS
	sta a:PART1 + r_bits
	sta a:PART2 + r_bits
	lda #BALFROG_LIFE
	sta e_hp
	lda #DIR_LEFT			; the two boxes have the original's 0
	sta a:PART1 + r_dir
	sta a:PART2 + r_dir
	jmp balfrog_falls

; State 10: he is there
balfrog_begins:
	lda #11
	sta e_state
	FROG_SHOWS 3
	lda #PART_OF_0
	sta a:PART1 + r_type
	lda #PART_ALIVE
	sta a:PART2 + r_type
	lda #BALFROG_EVENT
	sta a:PART1 + r_event
	lda #5
	sta a:PART1 + r_damage
	sta a:PART2 + r_damage
	lda #8
	jsr frog_smokes
	jmp balfrog_falls

; State 20, 21: he comes and goes in steps of two, until the script goes on
balfrog_flickers:
	lda #21
	sta e_state
	stz e_timer
balfrog_flicker:
	unless_tick @done
	lda e_timer
	inc a
	sta e_timer
	and #2
	bne @there
	FROG_SHOWS 0
@done:	jmp balfrog_falls
@there:	FROG_SHOWS 3
	jmp balfrog_falls

; ---- 100 to 104: he stands, crouches and jumps
; State 100, 101
frog_stands:
	lda #101
	sta e_state
	stz e_timer
	FROG_SHOWS 1
	stz e_xspeed
frog_stand:
	FROG_COUNTS e_timer, 50
	lda #102
; He crouches. A = the state in which he does: 102 before a jump, 112 before the mouth opens, 122 before the jump to the ceiling
frog_to_crouch:
	sta e_state
	stz e_animtimer
	FROG_SHOWS 2
	jmp balfrog_falls

; State 102
frog_crouches:
	FROG_COUNTS e_animtimer, 10
	lda #103
; He gets up. A = his next state: 103 and 123, the last moment before a jump, or 100 and 120, standing
frog_rises:
	sta e_state
	stz e_animtimer
	FROG_SHOWS 1
	jmp balfrog_falls

; State 103: up, and to the side to which he looks
frog_jumps:
	FROG_COUNTS e_animtimer, 4
	lda #104
	sta e_state
	lda #.loword(-BALFROG_JUMP)
	sta e_yspeed
	ldx #BALFROG_ACROSS
	lda e_dir
	beq :+
	ldx #.loword(-BALFROG_ACROSS)
:	stx e_xspeed
; Both jumps: the picture in the air, which is higher
frog_flies:
	FROG_SHOWS 5
	FROG_VIEW 64, 24
	BOSS_SOUND SOUND_POP
	jmp balfrog_falls

; State 104: he turns at a wall. On the floor he goes on standing, or slides when the player is behind him; a small frog falls
frog_in_air:
	lda e_dir
	beq @right
	bit e_touch
	bvc @floor			; TOUCH_LEFT
	stz e_dir
	lda #BALFROG_ACROSS
	sta e_xspeed
@right:	lda e_touch
	lsr a				; TOUCH_RIGHT
	bcc @floor
	lda #DIR_LEFT
	sta e_dir
	lda #.loword(-BALFROG_ACROSS)
	sta e_xspeed
@floor:	bit e_touch
	bmi :+				; TOUCH_FLOOR
	jmp balfrog_falls
:	BOSS_SOUND SOUND_QUAKE
	BOSS_QUAKE 30
	jsr frog_lands
	lda #TYPE_MINIFROG
	jsr frog_from_above
	lda #4
	jsr frog_dusts
	jmp balfrog_falls

; ---- 110 to 114: he slides, crouches, opens the mouth and spits
; State 110, 111: he has turned, and still goes the way of his jump, slower and slower
frog_slides:
	FROG_SHOWS 1
	stz e_timer
	lda #111
	sta e_state
frog_slide:
	FROG_SLIDES SLIDE_9, SLIDE_9_ROUNDS
	FROG_COUNTS e_timer, 50
	lda #112
	jmp frog_to_crouch

; State 112: from now on the head can be shot
frog_opens:
	FROG_COUNTS e_animtimer, 4
	lda #113
	sta e_state
	stz e_timer
	FROG_SHOWS 3
	lda #BALFROG_SHOTS
	sta e_count3
	lda #BIT_SHOOTABLE
	tsb a:PART1 + r_bits
	lda e_hp
	sta e_count1
	jmp balfrog_falls

; State 113: every 17th step a shot at the player, up to 16 or until he has lost more than 90 points
frog_spits:
	FROG_SLIDES SLIDE_11, SLIDE_11_ROUNDS
	unless_tick @done
	ldx #3				; the picture: another one by turns while he is hurt
	lda e_shaking
	beq @calm
	lda e_count4
	inc e_count4
	and #2
	beq @shows
	inx
	bra @shows
@calm:	stz e_count4
@shows:	stx e_frame
	.assert LOOK_BALFROG_BODY = 1, error, "frog_spits: the number of the picture"
	inx
	stx e_look
	lda e_timer
	inc a
	sta e_timer
	cmp #16 + 1
	bcs @spits
@done:	jmp balfrog_falls
@spits:	stz e_timer
	dec e_count3
	jsr frog_spits_one
	lda e_count3
	beq @shuts
	lda e_count1
	sec
	sbc #BALFROG_HURTS
	cmp e_hp
	beq @done
	bmi @done
@shuts:	lda #114
	sta e_state
	stz e_timer
	stz e_animtimer
	FROG_SHOWS 2
	lda #BIT_SHOOTABLE
	trb a:PART1 + r_bits
	jmp balfrog_falls

; State 114: every third time the great jump is next
frog_shuts:
	FROG_COUNTS e_animtimer, 10
	ldx #100
	lda a:PART1 + r_count3
	inc a
	cmp #3
	bmi :+
	lda #0
	ldx #120
:	sta a:PART1 + r_count3
	txa
	jmp frog_rises

; ---- 120 to 124: the great jump
; State 120, 121
frog_waits_2:
	lda #121
	sta e_state
	stz e_timer
	FROG_SHOWS 1
	stz e_xspeed
frog_wait_2:
	FROG_COUNTS e_timer, 50
	lda #122
	jmp frog_to_crouch
; State 122
frog_crouches_2:
	FROG_COUNTS e_animtimer, 20
	lda #123
	jmp frog_rises
; State 123: straight up, 2.5 times as fast
frog_jumps_2:
	FROG_COUNTS e_animtimer, 4
	lda #124
	sta e_state
	lda #.loword(-BALFROG_LEAPS)
	sta e_yspeed
	jmp frog_flies
; State 124: when he lands, two frogs and six small ones fall
frog_in_air_2:
	bit e_touch
	bmi :+				; TOUCH_FLOOR
	jmp balfrog_falls
:	BOSS_SOUND SOUND_QUAKE
	BOSS_QUAKE 60
	lda #2
	sta a:balfrog_i
:	lda #TYPE_FROG
	jsr frog_from_above
	dec a:balfrog_i
	bne :-
	lda #6
	sta a:balfrog_i
:	lda #TYPE_MINIFROG
	jsr frog_from_above
	dec a:balfrog_i
	bne :-
	lda #8
	jsr frog_dusts
	jsr frog_lands
	jmp balfrog_falls

; ---- 130 to 143: his end
; State 130, 131: his head and the box of his body (parts 1 and 2) are gone, and he shivers in smoke for 100 steps
balfrog_beaten:
	lda #131
	sta e_state
	FROG_SHOWS 3
	stz e_timer
	stz e_xspeed
	BOSS_SOUND SOUND_BIG_CRASH
	lda #8
	jsr frog_smokes
	stz a:PART1 + r_type
	stz a:PART2 + r_type
balfrog_shivers:
	unless_tick @done
	lda e_timer
	inc a
	sta e_timer
	IS_MULTIPLE 5, @moves
	lda #1
	jsr frog_smokes
@moves:	lda e_timer
	and #2
	bne @left
	lda e_x
	clc
	adc #PIXEL
	sta e_x
	bcc @count
	inc e_x + 2
	bra @count
@left:	lda e_x
	sec
	sbc #PIXEL
	sta e_x
	bcs @count
	dec e_x + 2
@count:	lda e_timer
	cmp #100 + 1
	bcc @done
	stz e_timer
	lda #132
	sta e_state
@done:	jmp balfrog_falls

; State 132: Balfrog and Balrog by turns, each with his own view box
balfrog_changes:
	unless_tick @done
	lda e_timer
	inc a
	sta e_timer
	and #2
	beq @frog
	lda #20
	sta e_view_front
	sta e_view_back
	FROG_VIEW 12, 12
	FROG_SHOWS 6
	bra @smokes
@frog:	lda #48
	sta e_view_front
	lda #32
	sta e_view_back
	FROG_VIEW 48, 16
	FROG_SHOWS 3
@smokes:
	lda e_timer
	IS_MULTIPLE 9, @count
	lda #1
	jsr frog_smokes
@count:	lda e_timer
	cmp #150 + 1
	bcc @done
	lda #140
	sta e_state
	lda #POS($1800)
	sta e_hit_bottom
@done:	jmp balfrog_falls

; State 140, 141: Balrog falls until he stands on the floor
balrog_falls:
	lda #141
	sta e_state
balrog_fall:
	bit e_touch
	bpl @done			; TOUCH_FLOOR
	lda #142
	sta e_state
	stz e_timer
	FROG_SHOWS 7
@done:	jmp balfrog_falls

; State 142: he stands, then nothing stops him on his way up
balrog_stands:
	FROG_COUNTS e_timer, 30
	FROG_SHOWS 8
	lda #.loword(-BALFROG_LEAVES)
	sta e_yspeed
	lda #BIT_NO_WALLS
	tsb e_bits
	lda #143
	sta e_state
	jmp balfrog_falls

; State 143: once he is above the room there is no boss any more
balrog_leaves:
	lda #.loword(-BALFROG_LEAVES)
	sta e_yspeed
	lda e_y + 2
	bpl :+
	stz e_type
	BOSS_SOUND SOUND_QUAKE
	BOSS_QUAKE 30
:	jmp balfrog_falls

; ---- Helpers
; frog_lands: after a jump he stands, and when the player is behind him he turns and slides. Changes A, X, e_state, e_dir, his picture and view box
frog_lands:
	lda #100
	sta e_state
	FROG_SHOWS 1
	FROG_VIEW 48, 16
	lda e_x
	cmp p_x
	bne :+
	ldx e_x + 2
	cpx p_x + 2
	beq @done
:	lda e_x + 2			; the carry is that of the lower words
	sbc p_x + 2
	bpl @left_of_him
	lda e_dir			; the player is on his right
	beq @done			; DIR_RIGHT
	stz e_dir
	bra @turns
@left_of_him:
	lda e_dir
	bne @done
	inc e_dir			; DIR_LEFT
@turns:	lda #110
	sta e_state
@done:	rts

; frog_from_above: an object of type A falls from the ceiling, 64 to 256 pixels from the left, 0 to 64 from above, by chance. Changes A, X, Y, new_*
frog_from_above:
	pha
	ldx #0
	ldy #4
	jsr random_between
	jsr @tiles
	sta new_y
	stx new_y + 2
	ldx #4
	ldy #16
	jsr random_between
	jsr @tiles
	sta new_x
	stx new_x + 2
	stz new_xspeed
	stz new_yspeed
	stz new_parent
	lda #DIR_FALLS
	sta new_dir
	pla
	ldy #FROG_PLACES
	jmp create_object
@tiles:					; X:A = A * 16 pixels, A up to 31
	pha
	lsr a
	lsr a
	lsr a
	tax
	pla
	and #7
	xba
	asl a
	asl a
	asl a
	asl a
	asl a
	rts

; The original gives each cloud of smoke a speed by chance that nobody ever sees, because smoke without a direction takes another in its first step.
; So only the comparison build draws these two numbers
.macro SMOKE_CHANCES
	.if STEPS = 50
	jsr random_next
	jsr random_next
	.endif
.endmacro
; frog_smokes, frog_dusts: A clouds of smoke, 1 or more, around him or at his feet. Change A, X, Y, new_*
frog_smokes:
	sta a:balfrog_i
@next:	SMOKE_CHANCES
	lda #BALFROG_SMOKE
	ldy #BALFROG_SMOKE
	jsr boss_place_near
	jsr smoke_makes
	bne @next
	rts
frog_dusts:
	sta a:balfrog_i
@next:	SMOKE_CHANCES
	lda e_y
	clc
	adc e_hit_bottom
	sta new_y
	lda e_y + 2
	adc #0
	sta new_y + 2
	ldx #.loword(-BALFROG_SMOKE)
	ldy #BALFROG_SMOKE
	jsr random_between
	jsr boss_pixels
	clc
	adc e_x
	sta new_x
	txa
	adc e_x + 2
	sta new_x + 2
	jsr smoke_makes
	bne @next
	rts
; One of them at new_x, new_y. Out: Z set = that was the last one
smoke_makes:
	stz new_xspeed
	stz new_yspeed
	stz new_parent
	lda #DIR_LEFT
	sta new_dir
	lda #TYPE_CLOUD
	BOSS_MAKES
	dec a:balfrog_i
	rts

; frog_spits_one: a shot out of the mouth at the player, up to 16 of 256 parts of a turn beside him, with its sound. Changes A, X, Y, new_*, w_1
frog_spits_one:
	ldx #.loword(BALFROG_MOUTH)
	ldy #.hiword(BALFROG_MOUTH)
	lda e_dir
	beq :+
	ldx #.loword(-BALFROG_MOUTH)
	ldy #.hiword(-BALFROG_MOUTH)
:	txa
	clc
	adc e_x
	sta new_x
	tya
	adc e_x + 2
	sta new_x + 2
	lda e_y
	sec
	sbc #BALFROG_MOUTH_Y
	sta new_y
	lda e_y + 2
	sbc #0
	sta new_y + 2
	jsr angle_to_player
	pha
	ldx #.loword(-16)
	ldy #16
	jsr random_between
	clc
	adc 1,s
	sta 1,s
	lda #SPEED($200)
	sta w_1
	lda 1,s
	jsr cosine_times
	sta new_xspeed
	pla
	jsr sine_times
	sta new_yspeed
	stz new_parent
	lda #DIR_LEFT
	sta new_dir
	lda #TYPE_BALFROG_SHOT
	BOSS_MAKES
	BOSS_SOUND SOUND_ENERGY_SHOT
	rts

; Where each state begins; in those that nobody sets he only falls
balfrog_states:
	.word .loword(balfrog_waits)	; 0
	.repeat 9
	.word .loword(balfrog_falls)
	.endrepeat
	.word .loword(balfrog_begins)	; 10
	.repeat 9
	.word .loword(balfrog_falls)
	.endrepeat
	.word .loword(balfrog_flickers)	; 20
	.word .loword(balfrog_flicker)	; 21
	.repeat 78
	.word .loword(balfrog_falls)
	.endrepeat
	.word .loword(frog_stands)	; 100
	.word .loword(frog_stand)	; 101
	.word .loword(frog_crouches)	; 102
	.word .loword(frog_jumps)	; 103
	.word .loword(frog_in_air)	; 104
	.repeat 5
	.word .loword(balfrog_falls)
	.endrepeat
	.word .loword(frog_slides)	; 110
	.word .loword(frog_slide)	; 111
	.word .loword(frog_opens)	; 112
	.word .loword(frog_spits)	; 113
	.word .loword(frog_shuts)	; 114
	.repeat 5
	.word .loword(balfrog_falls)
	.endrepeat
	.word .loword(frog_waits_2)	; 120
	.word .loword(frog_wait_2)	; 121
	.word .loword(frog_crouches_2)	; 122
	.word .loword(frog_jumps_2)	; 123
	.word .loword(frog_in_air_2)	; 124
	.repeat 5
	.word .loword(balfrog_falls)
	.endrepeat
	.word .loword(balfrog_beaten)	; 130
	.word .loword(balfrog_shivers)	; 131
	.word .loword(balfrog_changes)	; 132
	.repeat 7
	.word .loword(balfrog_falls)
	.endrepeat
	.word .loword(balrog_falls)	; 140
	.word .loword(balrog_fall)	; 141
	.word .loword(balrog_stands)	; 142
	.word .loword(balrog_leaves)	; 143
