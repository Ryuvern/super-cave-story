; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; BOSS 1 omega top 5 segment ENGINE look pictures
; Omega (Sand). The original's routine 0x47B6F0 with its three helpers.
; Parts: 0 the body, which can be shot while its mouth is open; 1 and 2 the struts between body and feet; 3 and 4 the feet; 5 what pushes
; Quote: soft, as large as the body, lower while the mouth is open.
; States: 0 waits under the sand; 20 and 30 it rises, 40 it stands, 50 the mouth opens, 60 it spits balls (48), 70 the mouth shuts, 80 it
; stands, 90 it sinks, 100 it waits below and comes up elsewhere. Behind the 30 with 280 points or less it stays above: 110 the mouth
; opens, 120 it spits, 130 the mouth shuts, 140 it jumps. 150 and 160 its end. The scripts set 20.
;
; At 60 steps: what moves does so in every frame, the counts wait for the clock of 50. It rises and sinks to the original's own places.
;
; The rule for all routines here: a state's routine is jumped to (omega_states), does one step of it and ends in omega_done, which puts all that hangs
; on the body to its place; only state 0 returns at once while it waits. D = PARTS, DB = 0, and A, X, Y are nobody's between them.
;
; What it keeps beside the original's fields:
;	omega_made	not 0: the parts are made. State 0 makes them in the original in every step of the whole Sand Zone
;	omega_moved	not 0: the body moved in this step or its feet are loose, so all that hangs on it has to go along
.include "shared_asks.inc"
.segment "ENGINE"

OWN_VARS
BOSS_VAR "omega_made", 2
BOSS_VAR "omega_moved", 2
; LOOK_OMEGA_* are the numbers of its pictures (looks.txt): BODY + e_frame, 0 to 3; LEG + r_frame, 0 and 1

OMEGA_X		= POS($1B6000)		; 3504, 256
OMEGA_Y		= POS($20000)
OMEGA_UP	= POS($6000)		; 48 pixels up out of the sand
OMEGA_RISES	= SPEED($200)
OMEGA_WAY	= TIME(48)		; steps of its ways and waits
OMEGA_LIFE	= 400
OMEGA_CHANGES	= 280			; its second form
OMEGA_CLOSES	= TIME(200)
OMEGA_BELOW	= TIME(120)
OMEGA_SPREAD	= 64			; pixels to each side where it comes up
OMEGA_SIDE	= POS($2000)		; the feet and struts beside it
OMEGA_SPITS	= POS($2000)		; the mouth above its middle
OMEGA_PICTURE	= TIME(2)
OMEGA_CLOSES_2	= TIME(50)
OMEGA_BITES	= 20
OMEGA_ACROSS	= SPEED($100)
OMEGA_FALL	= ACCEL($24)
OMEGA_FASTEST	= SPEED($5FF)
OMEGA_FOOT	= POS($3000)		; its feet hang so far below it
OMEGA_WIDE	= POS($3000)		; hit boxes: the mouth shut
OMEGA_NARROW	= POS($2000)		; and open
OMEGA_HIGH	= POS($4800)
OMEGA_LOW	= POS($2000)
OMEGA_LAST	= 150			; the states of its end begin here
OMEGA_BALLS_X	= $100			; random speeds, the original's numbers
OMEGA_BALLS_X_2	= $155
.if STEPS = 50
OMEGA_JUMP	= $5FF
OMEGA_BALLS_Y	= $333
.else
OMEGA_JUMP	= 1277			; as high as the original's: a gravity of 25
OMEGA_BALLS_Y	= 685			; as high as the original's: the balls fall by 3.5 (048_omega_ball.inc)
.endif

; It shows picture e_frame from now on
.macro OMEGA_LOOKS
	lda e_frame
	clc
	adc #LOOK_OMEGA_BODY
	sta e_look
.endmacro
; Foot `foot` hangs at its side: the picture in the air. Changes A
.macro OMEGA_FOOT_LOOKS foot
	lda #1
	sta a:.ident(.sprintf("PART%d", foot)) + r_frame
	lda #LOOK_OMEGA_LEG + 1
	sta a:.ident(.sprintf("PART%d", foot)) + r_look
.endmacro
; Foot `foot` goes half the way to its place below the body: 43.9 % of it at 60 steps. Its picture: 0 on a floor or above its place, else 1.
; Changes A, X, Y
.macro OMEGA_FOOT_SPRINGS foot
	.local F, shows
F	= .ident(.sprintf("PART%d", foot))
	lda e_y
	clc
	adc #OMEGA_FOOT
	sec
	sbc a:F + r_y			; 16 bits reach 64 pixels
	tax
	.if STEPS = 50
	bpl :+
	inc a				; rounded towards 0
:	cmp #$8000
	ror a
	.else
	sta FACTOR_1
	lda #28755			; 65536 * (1 - 0.5 ^ (5/6))
	sta FACTOR_2
	nop
	nop
	lda PRODUCT + 2
	.endif
	MOVE_BY_A a:F + r_y
	ldy #0
	txa
	bpl shows
	lda a:F + r_touch
	bmi shows			; TOUCH_FLOOR
	iny
shows:	tya
	sta a:F + r_frame
	clc
	adc #LOOK_OMEGA_LEG
	sta a:F + r_look
.endmacro
; Strut `strut` hangs half way between the body and foot `foot`, 4 pixels higher. Changes A, X, Y
.macro OMEGA_STRUT_HANGS strut, foot
	lda e_y
	clc
	adc a:.ident(.sprintf("PART%d", foot)) + r_y
	tax
	lda e_y + 2
	adc a:.ident(.sprintf("PART%d", foot)) + r_y + 2
	tay
	txa
	sec
	sbc #POS($1000)
	tax
	tya
	sbc #0
	lsr a
	sta a:.ident(.sprintf("PART%d", strut)) + r_y + 2
	txa
	ror a
	sta a:.ident(.sprintf("PART%d", strut)) + r_y
.endmacro
; One more in e_timer, and it waits for the clock: on to omega_done in a frame that does not count, and while the count is below `count`
.macro OMEGA_COUNTS_TO count
	.local @waits, @there
	unless_tick @waits
	lda e_timer
	inc a
	cmp #count
	beq @there
	sta e_timer
@waits:	jmp omega_done
@there:
.endmacro
; The mouth goes on by `by` pictures, one in three steps; behind it A = e_frame. Else on to omega_done
.macro OMEGA_MOUTH by
	.local wait, turns
	unless_tick wait
	lda e_animtimer
	inc a
	cmp #OMEGA_PICTURE + 1
	bcs turns
	sta e_animtimer
wait:	jmp omega_done
turns:	stz e_animtimer
	lda e_frame
	clc
	adc #.loword(by)
	sta e_frame
	clc
	adc #LOOK_OMEGA_BODY
	sta e_look
	lda e_frame
.endmacro
; A step of its way through the sand: quake, and a sound in every fourth. C = 1 when it is the last one
.macro OMEGA_DIGS
	.local on, waits
	clc
	unless_tick waits
	BOSS_QUAKE 2
	inc e_timer
	lda e_timer
	and #3
	bne on
	BOSS_SOUND SOUND_QUAKE
on:	lda e_timer
	cmp #OMEGA_WAY			; it is never above that
waits:
.endmacro

BOSS 1, omega
	ldx e_state
	jmp (.loword(omega_states),x)

; ---- The end of every state. The usual step comes here: it stands still, nothing hangs loose
omega_done:
	lda e_shaking			; the parts shake with it
	cmp a:PART1 + r_shaking
	bne @shakes
@still:	lda a:omega_moved
	beq :+
	jmp omega_moves
:	lda e_hp
	beq omega_beaten
	rts
@shakes:
	sta a:PART1 + r_shaking
	sta a:PART2 + r_shaking
	sta a:PART3 + r_shaking
	sta a:PART4 + r_shaking
	bra @still

; Its life is 0: from the next step on it dies, and its balls are gone. Its end itself comes here, too, and goes on
omega_beaten:
	lda e_state
	cmp #OMEGA_LAST
	bcs :+
	lda #OMEGA_LAST
	sta e_state
	stz e_timer
	stz e_damage
	stz a:PART5 + r_damage
	lda #TYPE_OMEGA_BALL
	jsl obj_delete_type
:	rts

; ---- The body has moved, or its feet are loose
omega_moves:
	lda a:PART3 + r_state
	cmp #3				; its second form
	bne :+
	jmp omega_springs
:	stz a:omega_moved
	; The feet are fixed at its sides, as high as its middle. No floor counts for them, so their picture is the one in the air
	lda e_y
	sta a:PART3 + r_y
	sta a:PART4 + r_y
	lda e_y + 2
	sta a:PART3 + r_y + 2
	sta a:PART4 + r_y + 2
	OMEGA_FOOT_LOOKS 3
	OMEGA_FOOT_LOOKS 4
omega_hangs:				; the feet and struts to its sides, the struts half way between foot and body, part 5 on the body
	lda e_x
	sec
	sbc #.loword(OMEGA_SIDE)
	sta a:PART1 + r_x
	sta a:PART3 + r_x
	lda e_x + 2
	sbc #.hiword(OMEGA_SIDE)
	sta a:PART1 + r_x + 2
	sta a:PART3 + r_x + 2
	lda e_x
	clc
	adc #.loword(OMEGA_SIDE)
	sta a:PART2 + r_x
	sta a:PART4 + r_x
	lda e_x + 2
	adc #.hiword(OMEGA_SIDE)
	sta a:PART2 + r_x + 2
	sta a:PART4 + r_x + 2
	lda e_x
	sta a:PART5 + r_x
	lda e_x + 2
	sta a:PART5 + r_x + 2
	lda e_y
	sta a:PART5 + r_y
	lda e_y + 2
	sta a:PART5 + r_y + 2
omega_struts:
	OMEGA_STRUT_HANGS 1, 3
	OMEGA_STRUT_HANGS 2, 4
	lda e_hp
	bne :+
	jmp omega_beaten
:	rts

; Its second form: the feet are drawn to their place below the body, half the way in each step, and the floor stops them
omega_springs:
	OMEGA_FOOT_SPRINGS 3
	OMEGA_FOOT_SPRINGS 4
	lda e_x				; part 5 is where the body was in the step before
	cmp a:PART5 + r_x
	bne @all
	lda e_y
	cmp a:PART5 + r_y
	beq @feet
@all:	jmp omega_hangs
@feet:	lda a:PART1 + r_x		; it stands: only a wall may have moved a foot, no wall counts for the strut above it
	sta a:PART3 + r_x
	lda a:PART1 + r_x + 2
	sta a:PART3 + r_x + 2
	lda a:PART2 + r_x
	sta a:PART4 + r_x
	lda a:PART2 + r_x + 2
	sta a:PART4 + r_x + 2
	jmp omega_struts

; ---- The states
; State 0
omega_waits:
	lda a:omega_made
	beq omega_begins
	lda e_x + 1			; in the whole Sand Zone, until the script calls it
	sta a:boss_sleeps
	rts

; State 0, in the first step of the room: the places, boxes and numbers of the parts
omega_begins:
	inc a:omega_made
	inc a:omega_moved
	lda #DIR_LEFT
	sta e_dir
	sta a:PART1 + r_dir
	sta a:PART3 + r_dir
	sta a:PART5 + r_dir
	stz a:PART2 + r_dir		; DIR_RIGHT
	stz a:PART4 + r_dir
	lda #.loword(OMEGA_X)
	sta e_x
	sta e_count1
	lda #.hiword(OMEGA_X)
	sta e_x + 2
	lda #.loword(OMEGA_Y)
	sta e_y
	sta e_count2
	lda #.hiword(OMEGA_Y)
	sta e_y + 2
	lda #40
	sta e_view_front
	sta e_view_top
	sta e_view_back
	lda #16
	sta e_view_bottom
	sta a:PART3 + r_view_top
	sta a:PART3 + r_view_back
	sta a:PART3 + r_view_bottom
	sta a:PART4 + r_view_top
	sta a:PART4 + r_view_back
	sta a:PART4 + r_view_bottom
	lda #24
	sta a:PART3 + r_view_front
	sta a:PART4 + r_view_front
	lda #12
	sta a:PART1 + r_view_front
	sta a:PART1 + r_view_back
	sta a:PART2 + r_view_front
	sta a:PART2 + r_view_back
	lda #8
	sta a:PART1 + r_view_top
	sta a:PART1 + r_view_bottom
	sta a:PART2 + r_view_top
	sta a:PART2 + r_view_bottom
	lda #SOUND_LARGE_HURT		; the sound of a hit
	sta e_sounds
	sta a:PART3 + r_sounds
	sta a:PART4 + r_sounds
	lda #POS($1000)
	sta e_hit_front
	sta e_hit_back
	.repeat 2, N
	sta a:.ident(.sprintf("PART%d", 3 + N)) + r_hit_front
	sta a:.ident(.sprintf("PART%d", 3 + N)) + r_hit_top
	sta a:.ident(.sprintf("PART%d", 3 + N)) + r_hit_back
	sta a:.ident(.sprintf("PART%d", 3 + N)) + r_hit_bottom
	.endrepeat
	lda #POS($3000)
	sta e_hit_top
	lda #POS($2000)
	sta e_hit_bottom
	sta a:PART5 + r_hit_bottom
	lda #POS($2800)
	sta a:PART5 + r_hit_front
	sta a:PART5 + r_hit_back
	lda #OMEGA_HIGH
	sta a:PART5 + r_hit_top
	lda #BIT_SHOWS_DAMAGE | BIT_KILL_EVENT | BIT_NO_WALLS
	sta e_bits
	lda #BIT_NO_WALLS
	sta a:PART1 + r_bits
	sta a:PART2 + r_bits
	sta a:PART3 + r_bits
	sta a:PART4 + r_bits
	lda #BIT_SOFT | BIT_NO_WALLS
	sta a:PART5 + r_bits
	lda #3
	sta e_size
	lda #210
	sta e_event
	lda #OMEGA_LIFE
	sta e_hp
	lda #PART_ALIVE
	.repeat 5, N
	sta a:.ident(.sprintf("PART%d", 1 + N)) + r_type
	.endrepeat
	sta a:PART3 + r_state		; 1
	sta a:PART4 + r_state
	sta a:PART5 + r_state
	lda #LOOK_OMEGA_STRUT
	sta a:PART1 + r_look
	sta a:PART2 + r_look
	OMEGA_LOOKS
	jmp omega_done

; State 20, from the script: it wakes. 30: it rises out of the sand
; Behind its way it is as high as the original's, and stands; or, with little life left, it begins its second form
omega_wakes:
	lda #30
	sta e_state
	stz e_timer
	stz e_frame
	OMEGA_LOOKS
omega_rises:
	inc a:omega_moved
	lda e_y
	sec
	sbc #OMEGA_RISES
	sta e_y
	bcs :+
	dec e_y + 2
:	OMEGA_DIGS
	bcs :+
	jmp omega_done
:	lda #.loword(OMEGA_Y - OMEGA_UP)
	sta e_y
	lda #.hiword(OMEGA_Y - OMEGA_UP)
	sta e_y + 2
	stz e_timer
	lda #40
	sta e_state
	lda e_hp
	cmp #OMEGA_CHANGES + 1
	bpl @done
	lda #110			; from now on it stays above, and floors and walls count for it
	sta e_state
	lda #BIT_SHOOTABLE
	tsb e_bits
	lda #BIT_NO_WALLS
	trb e_bits
	trb a:PART3 + r_bits
	trb a:PART4 + r_bits
	lda #3
	sta a:PART3 + r_state
	sta a:PART4 + r_state
	lda #OMEGA_LOW
	sta a:PART5 + r_hit_top
@done:	jmp omega_done

; State 40: it stands above the sand, then the mouth begins to open
omega_stands:
	OMEGA_COUNTS_TO OMEGA_WAY
	stz e_timer
	lda #50
	sta e_state
	stz e_animtimer
	lda #OMEGA_LOW
	sta a:PART5 + r_hit_top
	BOSS_SOUND SOUND_JAWS
	jmp omega_done

; State 50: when the mouth is wide open it can be shot, but its sides no longer: the hit box is narrower
omega_opens:
	OMEGA_MOUTH 1
	cmp #3
	bne :+
	lda #60
	sta e_state
	stz e_timer
	lda #BIT_SHOOTABLE
	tsb e_bits
	lda #OMEGA_NARROW
	sta e_hit_front
	sta e_hit_back
:	jmp omega_done

; State 60: from the 21st to the 79th step a ball in every third, one in five of them a hard one. A bursting missile shuts the mouth
omega_fires:
	unless_tick @bursts
	lda e_timer
	inc a
	sta e_timer
	cmp #OMEGA_CLOSES
	beq @closes
	cmp #TIME(80)
	bcs @bursts
	cmp #TIME(21)
	bcc @bursts
	IS_MULTIPLE 3, @bursts
	lda #10
	jsr random_below
	ldy #DIR_LEFT
	cmp #8
	bcc :+
	ldy #DIR_RIGHT			; a hard one
:	sty new_dir
	ldx #.loword(-OMEGA_BALLS_X)
	ldy #OMEGA_BALLS_X
	jsr omega_spits
@bursts:
	lda f:missile_bursting
	bne @closes
	jmp omega_done
@closes:
	stz e_animtimer
	lda #70
	sta e_state
	BOSS_SOUND SOUND_JAWS
	jmp omega_done

; State 70: the mouth bites while it shuts. From then on no shot hurts it until the mouth is open again
omega_shuts:
	OMEGA_MOUTH -1
	beq @shut
	cmp #1
	bne :+
	lda #OMEGA_BITES
	sta e_damage
:	jmp omega_done
@shut:	BOSS_SOUND_STOPS SOUND_JAWS
	BOSS_SOUND SOUND_BREAK
	lda #80
	sta e_state
	stz e_timer
	lda #BIT_SHOOTABLE
	trb e_bits
	lda #OMEGA_WIDE
	sta e_hit_front
	sta e_hit_back
	lda #OMEGA_HIGH
	sta a:PART5 + r_hit_top
	stz e_damage
	jmp omega_done

; State 80
omega_rests:
	OMEGA_COUNTS_TO OMEGA_WAY
	stz e_timer
	lda #90
	sta e_state
	jmp omega_done

; State 90: back into the sand
omega_sinks:
	inc a:omega_moved
	lda e_y
	clc
	adc #OMEGA_RISES
	sta e_y
	bcc :+
	inc e_y + 2
:	OMEGA_DIGS
	bcs :+
	jmp omega_done
:	.if STEPS <> 50
	lda #.loword(OMEGA_Y)
	sta e_y
	lda #.hiword(OMEGA_Y)
	sta e_y + 2
	.endif
	stz e_timer
	lda #100
	sta e_state
	jmp omega_done

; State 100: under the sand it goes to a new place, not far from the first one, and rises again
omega_below:
	OMEGA_COUNTS_TO OMEGA_BELOW
	stz e_timer
	lda #30
	sta e_state
	inc a:omega_moved
	ldx #.loword(-OMEGA_SPREAD)
	ldy #OMEGA_SPREAD
	jsr random_between
	jsr boss_pixels
	clc
	adc #.loword(OMEGA_X)
	sta e_x
	txa
	adc #.hiword(OMEGA_X)
	sta e_x + 2
	lda #.loword(OMEGA_Y)
	sta e_y
	lda #.hiword(OMEGA_Y)
	sta e_y + 2
	jmp omega_done

; ---- Its second form
; State 110. It can be shot all the time from here on
omega_opens_2:
	OMEGA_MOUTH 1
	cmp #3
	bne :+
	lda #120
	sta e_state
	stz e_timer
	lda #OMEGA_NARROW
	sta e_hit_front
	sta e_hit_back
:	jmp omega_done

; State 120: a ball in every fifth step up to the 25th, and one more when the mouth shuts, because the count is 0 then
omega_fires_2:
	unless_tick @bursts
	lda e_timer
	inc a
	sta e_timer
	cmp #OMEGA_CLOSES_2
	beq @closes
	lda f:missile_bursting
	bne @closes
	lda e_timer
	cmp #TIME(30)
	bcs @done
	IS_MULTIPLE 5, @done
@ball:	lda #DIR_LEFT
	sta new_dir
	ldx #.loword(-OMEGA_BALLS_X_2)
	ldy #OMEGA_BALLS_X_2
	jsr omega_spits
@done:	jmp omega_done
@bursts:
	lda f:missile_bursting
	beq @done
@closes:
	lda #130
	sta e_state
	BOSS_SOUND SOUND_JAWS
	stz e_timer
	stz e_animtimer
	bra @ball

; State 130: the mouth shuts, and it jumps towards him
omega_shuts_2:
	OMEGA_MOUTH -1
	beq @shut
	cmp #1
	bne :+
	lda #OMEGA_BITES
	sta e_damage
:	jmp omega_done
@shut:	lda #140
	sta e_state
	lda #BIT_SHOOTABLE
	tsb e_bits
	lda #OMEGA_NARROW
	sta e_hit_front
	sta e_hit_back
	lda #.loword(-OMEGA_JUMP)
	sta e_yspeed
	BOSS_SOUND_STOPS SOUND_JAWS
	BOSS_SOUND SOUND_BREAK
	BOSS_SOUND SOUND_POP
	lda e_x				; towards the player; just at his x it keeps its speed
	cmp p_x
	bne :+
	lda e_x + 2
	cmp p_x + 2
	beq @known
	lda e_x
	cmp p_x
:	lda e_x + 2
	sbc p_x + 2
	asl a
	ldx #.loword(-OMEGA_ACROSS)
	bcc :+
	ldx #OMEGA_ACROSS
:	stx e_xspeed
@known:	stz e_damage
	lda #OMEGA_HIGH
	sta a:PART5 + r_hit_top
	jmp omega_done

; State 140: it jumps. While it falls it hurts who stands on a floor below
omega_jumps:
	ldx #0
	lda p_touch
	bpl :+				; TOUCH_FLOOR
	lda e_yspeed
	beq :+
	bmi :+
	ldx #OMEGA_BITES
:	stx a:PART5 + r_damage
	lda e_yspeed
	clc
	adc #OMEGA_FALL
	cmp #OMEGA_FASTEST + 1
	bmi :+
	lda #OMEGA_FASTEST
:	sta e_yspeed
	MOVE_BY_A e_y
	MOVE_X
	bit e_touch
	bmi :+				; TOUCH_FLOOR
	jmp omega_done
:	lda #110
	sta e_state
	stz e_timer
	stz e_animtimer
	lda #OMEGA_LOW
	sta a:PART5 + r_hit_top
	stz a:PART5 + r_damage
	BOSS_SOUND SOUND_QUAKE
	BOSS_SOUND SOUND_BREAK
	BOSS_QUAKE 30
	jmp omega_done

; ---- Its end: 100 steps of smoke, the star, 50 more of a quake
omega_dies_not:				; within reach of the branch behind it
	jmp omega_done
; State 150
omega_dies:
	unless_tick omega_dies_not
	BOSS_QUAKE 2
	lda e_timer
	inc a
	sta e_timer
	and #3
	bne @no_sound
	lda e_timer
	IS_MULTIPLE 3, @no_sound
	BOSS_SOUND SOUND_LARGE_HURT	; every twelfth step
@no_sound:
	ldx #.loword(-48)		; the way down is drawn first
	ldy #24
	jsr random_between
	jsr boss_pixels
	clc
	adc e_y
	sta new_y
	txa
	adc e_y + 2
	sta new_y + 2
	ldx #.loword(-48)
	ldy #48
	jsr random_between
	jsr boss_pixels
	clc
	adc e_x
	sta new_x
	txa
	adc e_x + 2
	sta new_x + 2
	D_ZERO
	lda #0				; a cloud just there: the original's spread of 1 is less than a pixel
	ldx #1
	jsr smoke_right
	D_PARTS
	lda e_timer
	cmp #TIME(100) + 1
	bcc @done
	stz e_timer
	lda #160
	sta e_state
	BOSS_STAR
	BOSS_SOUND SOUND_EXPLOSION
@done:	jmp omega_done

; State 160: the star covers it, and all of it goes
omega_ends:
	unless_tick @done
	BOSS_QUAKE 40
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(50) + 1
	bcc @done
	BOSS_GONE
	stz e_type
	.repeat 5, N
	stz a:.ident(.sprintf("PART%d", 1 + N)) + r_type
	.endrepeat
@done:	jmp omega_done

; ---- omega_spits: a ball (48) out of its mouth, with its sound.
; In: X, Y = the least and the largest speed to a side, the original's numbers; new_dir = DIR_LEFT, or DIR_RIGHT for a hard one. Changes A, X, Y, new_*
omega_spits:
	jsr random_between
	BOSS_SPEED_IS_A
	sta new_xspeed
	lda #.loword(-OMEGA_BALLS_Y)
	sta new_yspeed
	stz new_parent
	NEW_AT_BODY -OMEGA_SPITS
	lda #TYPE_OMEGA_BALL
	BOSS_MAKES
	lda #SOUND_ENERGY_SHOT
	jmp sound_new

; Where each state begins. They are tens, so a state's number is its distance in this table; what lies between them is never asked for
omega_states:
	.word .loword(omega_waits), 0, 0, 0, 0		; 0
	.word .loword(omega_done), 0, 0, 0, 0		; 10
	.word .loword(omega_wakes), 0, 0, 0, 0		; 20
	.word .loword(omega_rises), 0, 0, 0, 0		; 30
	.word .loword(omega_stands), 0, 0, 0, 0		; 40
	.word .loword(omega_opens), 0, 0, 0, 0		; 50
	.word .loword(omega_fires), 0, 0, 0, 0		; 60
	.word .loword(omega_shuts), 0, 0, 0, 0		; 70
	.word .loword(omega_rests), 0, 0, 0, 0		; 80
	.word .loword(omega_sinks), 0, 0, 0, 0		; 90
	.word .loword(omega_below), 0, 0, 0, 0		; 100
	.word .loword(omega_opens_2), 0, 0, 0, 0		; 110
	.word .loword(omega_fires_2), 0, 0, 0, 0		; 120
	.word .loword(omega_shuts_2), 0, 0, 0, 0		; 130
	.word .loword(omega_jumps), 0, 0, 0, 0		; 140
	.word .loword(omega_dies), 0, 0, 0, 0		; 150
	.word .loword(omega_ends)		; 160
