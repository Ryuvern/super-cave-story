; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 340
; NAME ballos_priest
; BANK 7
; REST off
; Ballos as a man (type 340), in the Seal Chamber (room 87): he talks (0, 1), smiles (10, 11; the smile is type 341, which looks at his state), and then
; again and again: his stance (110, 111) and a row of four rushes at Quote (200 to 232), or for each fifth row lightning (300 to 320; its marks are type
; 333). Beaten he falls and leaves through the ceiling (1000 to 1005). The original's 0x469B40.
; Rushes: 200 begins a row, 201 to 203 braking, 210 to 212 across, 220 to 222 up, 230 to 232 down, 240 to 242 he sinks to the floor.
; e_timer = steps in this state, e_timer2 = rushes of this row, e_xmark = his life at the start of his stance, later a place.
; How he shows his pictures (SHOWS), as Misery and Sue do: shared_last_fight.inc.
; Sounds: 25 a rush, 26 a crash, 29 he is gone, 72 beaten.
.include "shared_last_fight.inc"
.include "shared_moves.inc"
OWN_FIELDS
OWN "priest_rows", 2			; how many rows and lightnings he has begun
PRIEST_RUSH	= SPEED($800)
PRIEST_FALL	= ACCEL($80)
PRIEST_DROPS	= ACCEL($20)
PRIEST_FASTEST	= SPEED($5FF)
PRIEST_SWINGS	= SWING_PULL_40_400
PRIEST_SWING_MOST = SWING_LIMIT_40_400
PRIEST_RISES	= SPEED($600)
PRIEST_LEAVES	= SPEED($A00)
PRIEST_CEILING	= POS($6000)
PRIEST_SKY	= POS($16000)		; he swings around this height
PRIEST_FLOOR	= POS($26000)		; where the lightning strikes
PRIEST_NEAR	= POS($2000)
PRIEST_DUST	= POS($1400)		; how far from his middle: the dust of a crash, and who throws the bones
PRIEST_BONES	= POS($1800)
PRIEST_ROOM	= POS($4000)		; the first of the ten strikes, and the way to the next one
PRIEST_FURTHER	= POS($8000)
.if STEPS = 50
PRIEST_8_9	= 7282			; what 8 / 9 loses: 65536 / 9
PRIEST_8_9_ROUNDS = 8
PRIEST_3_4	= 16384			; and 3 / 4
PRIEST_3_4_ROUNDS = 3
.else
PRIEST_8_9	= 6127			; 65536 * (1 - (8 / 9) ^ (5 / 6))
PRIEST_8_9_ROUNDS = 10
PRIEST_3_4	= 13971			; 65536 * (1 - (3 / 4) ^ (5 / 6))
PRIEST_3_4_ROUNDS = 4
.endif

; Friction: the speed loses this part of it and is rounded towards 0. Changes A
.macro PRIEST_BRAKES speed, loses, rounds
	.local @back, @known, @done
	lda speed
	beq @done
	bmi @back
	clc
	adc #rounds
	sta FACTOR_1
	lda #loses
	sta FACTOR_2
	lda speed
	sec
	sbc PRODUCT + 2
	bra @known
@back:	eor #$FFFF
	clc
	adc #(rounds) + 1
	sta FACTOR_1
	lda #loses
	sta FACTOR_2
	lda speed
	clc
	adc PRODUCT + 2
@known:	sta speed
@done:
.endmacro
; He shows `odd` and `even`, two steps each, by this count. Changes A
.macro PRIEST_FLICKERS count, odd, even
	.local @even, @set, @same
	lda count
	and #2
	beq @even
	lda #odd
	bra @set
@even:	lda #even
@set:	cmp e_frame
	beq @same
	sta e_frame
	PICTURE_IS_A
@same:
.endmacro
; He looks to this side. Changes A
.macro PRIEST_LOOKS side
	.local @same
	lda e_dir
	.if side
	cmp #side
	beq @same
	lda #side
	sta e_dir
	.else
	beq @same
	stz e_dir
	.endif
	PICTURE_CHANGED
@same:
.endmacro
; Down by this pull. Changes A
.macro PRIEST_FALLS pull
	lda e_yspeed
	clc
	adc #pull
	cmp #PRIEST_FASTEST + 1
	bmi :+
	lda #PRIEST_FASTEST
:	sta e_yspeed
.endmacro
; One more step in this state, in a frame that counts. Changes A
.macro PRIEST_COUNTS
	.if STEPS = 50
	inc e_timer
	.else
	lda e_timer
	clc
	adc step50
	sta e_timer
	.endif
.endmacro
; He stands for 30 steps, then the next rush, or behind the fourth one state `after`. Ends the routine
.macro PRIEST_WAITS picture, after
	.local @on
	stz e_xspeed
	SHOWS picture
	unless_tick @on
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(30) + 1
	bcc @on
	lda #201
	ldx e_timer2
	cpx #4
	bcc :+
	lda #after
:	sta e_state
@on:	jmp @moves
.endmacro
; Quote is nearer than 16 pixels, and this is not the fourth rush: he brakes for the next one. pos, player = e_x and p_x, or e_y and p_y.
; Ends the routine
.macro PRIEST_TURNS pos, player
	.local @no
	lda e_timer2
	cmp #4
	bcs @no
	WITHIN pos, player, PRIEST_NEAR, @no
	lda #201
	sta e_state
@no:	jmp @moves
.endmacro
; The next state: a rush begins, and hurts with 10. Changes A, X, Y
.macro PRIEST_RUSHES
	inc e_state
	stz e_timer
	stz e_animtimer
	lda #10
	sta e_damage
	SOUND SOUND_POP
.endmacro
; He has hit a wall, the ceiling or the floor: he waits in this state, and hurts with 3. Changes A
.macro PRIEST_CRASHES state
	lda #state
	sta e_state
	stz e_timer
	lda #3
	sta e_damage
.endmacro

	ROUTINE ballos_priest
	lda e_state
	cmp #200
	jcc @before
	cmp #243
	jcs @behind
	sec
	sbc #200
	asl a
	tax
	jmp (.loword(@rushes),x)
; The way of each state from 200 to 242
@rushes:
	.word .loword(@row), .loword(@next_rush), .loword(@brakes_across), .loword(@brakes_upright)
	.repeat 6
	.word .loword(@moves)
	.endrepeat
	.word .loword(@across), .loword(@goes_across), .loword(@at_wall)
	.repeat 7
	.word .loword(@moves)
	.endrepeat
	.word .loword(@up), .loword(@goes_up), .loword(@at_ceiling)
	.repeat 7
	.word .loword(@moves)
	.endrepeat
	.word .loword(@down), .loword(@goes_down), .loword(@at_floor)
	.repeat 7
	.word .loword(@moves)
	.endrepeat
	.word .loword(@sinks), .loword(@sinking), .loword(@lands)

; The end of every state in which he may move
@moves:	HOLD_BY_SPEED
@moves_on:
	MOVE_Y
	MOVE_X
	NEXT_OBJECT

; ---- A row of rushes
@row:	stz e_timer2
; 201: the next rush begins with a brake, 202 before one across, 203 before one up or down
@next_rush:
	ldx #202
	lda e_xspeed
	beq :+
	inx				; after a rush across comes one up or down
:	stx e_state
	stz e_timer
	SHOWS 3
	lda #3
	sta e_damage
	inc e_timer2
@brakes_across:
	FACE_QUOTE DIR_RIGHT
	jsr @brakes
	UNLESS_TICK_FAR @moves
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(20) + 1
	jcc @moves
	lda #210
	sta e_state
	jmp @moves
@brakes_upright:
	jsr @brakes
	unless_tick @moves_3
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(20) + 1
	bcc @moves_3
	ldy #230
	lda p_y				; up when Quote is less than 12 pixels below him
	sec
	sbc e_y
	tax
	lda p_y + 2
	sbc e_y + 2
	bmi @is_above
	bne :+
	cpx #POS($1800)
	bcs :+
@is_above:
	ldy #220
:	sty e_state
@moves_3:
	lda e_touch			; pressed against a wall he stands, whatever is left of his speed
	and #TOUCH_LEFT | TOUCH_RIGHT
	bne :+
	jmp @moves
:	HOLD_BY_SPEED
	HOLD_ACROSS_ENDS
	jmp @moves_on

; 210 to 212: across, to Quote's side, until a wall is there
@across:
	stz e_yspeed
	FACE_QUOTE DIR_RIGHT
	PRIEST_RUSHES
@goes_across:
	PRIEST_COUNTS
	PRIEST_FLICKERS e_timer, 6, 7
	lda e_dir
	bne @goes_left
	lda #PRIEST_RUSH
	sta e_xspeed
	lda e_touch
	lsr a				; TOUCH_RIGHT
	bcs @hits_wall
	bra @past
@goes_left:
	lda #.loword(-PRIEST_RUSH)
	sta e_xspeed
	bit e_touch
	bvc @past			; TOUCH_LEFT
@hits_wall:
	PRIEST_CRASHES 212
	jsr @quakes
@past:	PRIEST_TURNS e_x, p_x
@at_wall:
	PRIEST_WAITS 6, 240

; 220 to 222: up, to the ceiling
@up:	stz e_xspeed
	PRIEST_LOOKS DIR_LEFT
	PRIEST_RUSHES
@goes_up:
	lda #.loword(-PRIEST_RUSH)
	sta e_yspeed
	PRIEST_COUNTS
	PRIEST_FLICKERS e_timer, 8, 9
	lda e_y + 1
	cmp #.loword(PRIEST_CEILING / 256)
	bpl @still_up
	lda #.loword(PRIEST_CEILING)	; the ceiling is a height, not a wall
	sta e_y
	stz e_y + 2
	stz e_yspeed
	PRIEST_CRASHES 222
	NEW_BESIDE 0, -PRIEST_DUST
	lda #.loword(PRIEST_DUST - PRIEST_BONES)
	jsr @crash
@still_up:
	PRIEST_TURNS e_y, p_y
@at_ceiling:
	PRIEST_WAITS 8, 240

; 230 to 232: down, to the floor
@down:	stz e_xspeed
	PRIEST_LOOKS DIR_RIGHT
	PRIEST_RUSHES
@goes_down:
	lda #PRIEST_RUSH
	sta e_yspeed
	PRIEST_COUNTS
	PRIEST_FLICKERS e_timer, 8, 9
	bit e_touch
	bpl @still_down
	PRIEST_CRASHES 232
	FACE_QUOTE DIR_RIGHT
	NEW_BESIDE 0, PRIEST_DUST
	lda #PRIEST_BONES - PRIEST_DUST
	jsr @crash
@still_down:
	PRIEST_TURNS e_y, p_y
@at_floor:
	PRIEST_WAITS 3, 242

; 240 to 242: the row is over: he sinks to the floor, and takes his stance
@sinks:	inc e_state
	PRIEST_LOOKS DIR_LEFT
@sinking:
	PRIEST_FALLS PRIEST_FALL
	.if STEPS = 50
	inc e_animtimer
	.else
	lda e_animtimer
	clc
	adc step50
	sta e_animtimer
	.endif
	bit e_touch
	bmi @is_down
	PRIEST_FLICKERS e_animtimer, 4, 5
	jmp @moves
@is_down:
	inc e_state
	stz e_timer
	SHOWS 3
	FACE_QUOTE DIR_RIGHT
	jmp @moves
@lands:	PRIEST_BRAKES e_xspeed, PRIEST_3_4, PRIEST_3_4_ROUNDS
	SHOWS 3
	unless_tick @moves_4
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(10) + 1
	bcc @moves_4
	lda #110
	sta e_state
@moves_4:
	jmp @moves

; @brakes: both speeds lose a ninth in a step. Changes A
@brakes:
	PRIEST_BRAKES e_xspeed, PRIEST_8_9, PRIEST_8_9_ROUNDS
	PRIEST_BRAKES e_yspeed, PRIEST_8_9, PRIEST_8_9_ROUNDS
	rts
; @quakes: a crash: the room shakes strongly for 10 steps, with its sound. Changes A, X, Y
@quakes:
	QUAKE_STRONG TIME(10)
	SOUND SOUND_QUAKE
	rts
; @crash: dust at new_x, new_y, two who throw bones (332), A further down than the dust and 24 pixels to each side, and @quakes.
; Changes A, X, Y, new_*, t_*, o_1, o_3 to o_5
@crash:	sta o_3
	lda new_x
	sta o_4
	lda new_x + 2
	sta o_5
	NEW_PLAIN
	lda #8
	sta o_1
@dust:	lda #33				; random(-16, 16) pixels beside him
	jsr random_below
	sec
	sbc #16
	ldy o_5
	cmp #0
	bpl :+
	dey
:	xba
	and #$FF00
	asl a
	clc
	adc o_4
	sta new_x
	tya
	adc #0
	sta new_x + 2
	MAKE TYPE_CLOUD
	dec o_1
	bne @dust
	ldy #0
	lda o_3
	bpl :+
	dey
:	clc
	adc new_y
	sta new_y
	tya
	adc new_y + 2
	sta new_y + 2
	lda o_4
	sec
	sbc #POS($1800)
	sta new_x
	lda o_5
	sbc #0
	sta new_x + 2
	MAKE TYPE_BALLOS_BONE_SPAWNER
	lda o_4
	clc
	adc #POS($1800)
	sta new_x
	lda o_5
	adc #0
	sta new_x + 2
	stz new_dir			; DIR_RIGHT
	MAKE TYPE_BALLOS_BONE_SPAWNER
	jmp @quakes

; ---- Before the fight, and his stance
; Any state below 200
@before:
	cmp #111
	jeq @stance
	cmp #1
	beq @idle
	jcc @first
	cmp #11
	beq @smiles
	cmp #10
	beq @to_smile
	cmp #110
	beq @to_stance
	cmp #100
	beq @fights
@idle:	lda e_xspeed			; he talks, or is gone: most of the time there is nothing to do
	ora e_yspeed
	bne :+
	NEXT_OBJECT
:	jmp @moves
@to_smile:
	inc e_state
	stz e_timer
@smiles:
	unless_tick @idle
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(100) + 1
	bcc @idle
	lda #100
	sta e_state
	bra @idle
@fights:
	stz e_timer
	stz e_animtimer
	SHOWS 1
	BITS_ON BIT_SHOOTABLE
; State 110: he takes his stance, and remembers how much life he has
@to_stance:
	lda e_frame			; from the floor he comes with picture 3
	cmp #3
	bcc @takes_stance
	lda e_animtimer			; which is not to change in the same step, however long he sank
	cmp #TIME(10)
	bcc :+
	lda #$FFFF
	sta e_animtimer
:	SHOWS 1
@takes_stance:
	lda #111
	sta e_state
	lda #3
	sta e_damage
	lda e_hp
	sta e_xmark
	stz e_xmark + 2
; State 111: for 150 steps, or until he has lost more than 50 of his life
@stance:
	FACE_QUOTE DIR_RIGHT
	unless_tick @asks_life
	lda e_animtimer
	inc a
	sta e_animtimer
	cmp #TIME(10) + 1
	bcc @counts
	stz e_animtimer
	lda e_frame
	eor #3				; 1 and 2 take turns
	sta e_frame
	PICTURE_CHANGED
@counts:
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(150) + 1
	bcs @attacks
@asks_life:
	lda e_hp			; or he has lost more than 50
	clc
	adc #50
	cmp e_xmark
	bcc @attacks
	jmp @moves
; The next row, or with every fifth time the lightning
@attacks:
	lda e_priest_rows
	inc e_priest_rows
	ldx #5
	jsr divide
	lda #200
	cpy #4
	bne :+
	lda #300
:	sta e_state
	jmp @moves

; State 0: 6 pixels higher, and his smile is made (341)
@first:	inc e_state
	PRIEST_LOOKS DIR_LEFT
	stz e_damage
	lda #1
	sta e_exp
	lda e_y
	sec
	sbc #POS($C00)
	sta e_y
	bcs :+
	dec e_y + 2
:	NEW_BESIDE 0, -POS($2000)
	NEW_PLAIN
	THIS_HANDLE
	stx new_parent
	MAKE TYPE_BALLOS_SMILE
	jmp @moves

; ---- Lightning
; Any state behind the rushes. 300: up into the air
@behind:
	cmp #310
	beq @swings
	cmp #320
	beq @to_strikes
	cmp #300
	beq @rises
	jmp @beaten
@to_strikes:
	jmp @strikes
@rises:	lda #310
	sta e_state
	stz e_timer
	stz e_animtimer
	lda #.loword(-PRIEST_RISES)
	sta e_yspeed
	lda p_x
	sta e_xmark
	lda p_x + 2
	sta e_xmark + 2
	lda #.loword(PRIEST_SKY)
	sta e_ymark
	lda #.hiword(PRIEST_SKY)
	sta e_ymark + 2
; 310: he swings around that place, and calls lightning where Quote is
@swings:
	lda e_x
	cmp e_xmark
	lda e_x + 2
	sbc e_xmark + 2
	bmi @pulled_right
	PUSH e_xspeed, -PRIEST_SWINGS, PRIEST_SWING_MOST
	bra @and_up
@pulled_right:
	PUSH e_xspeed, PRIEST_SWINGS, PRIEST_SWING_MOST
@and_up:
	lda e_y
	cmp e_ymark
	lda e_y + 2
	sbc e_ymark + 2
	bmi @pulled_down
	PUSH e_yspeed, -PRIEST_SWINGS, PRIEST_SWING_MOST
	bra @calls
@pulled_down:
	PUSH e_yspeed, PRIEST_SWINGS, PRIEST_SWING_MOST
@calls:	unless_tick @moves_5
	inc e_animtimer
	PRIEST_FLICKERS e_animtimer, 4, 5
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(200) + 1
	bcs @glows
	PRIEST_LOOKS DIR_LEFT
@moves_5:
	jmp @moves
@glows:	lda e_animtimer			; for 20 steps, looking right
	cmp #TIME(20)
	bcs :+
	PRIEST_LOOKS DIR_RIGHT
	bra @asks_call
:	PRIEST_LOOKS DIR_LEFT
@asks_call:
	lda e_timer			; every 40 steps, eight times, where Quote is
	sec
	sbc #TIME(201)
	ldx #TIME(40)
	jsr divide
	tya
	bne @asks_end
	stz e_animtimer
	lda p_x
	sta new_x
	lda p_x + 2
	sta new_x + 2
	jsr @marks
@asks_end:
	lda e_timer
	cmp #TIME(480) + 1
	bcc @moves_5
	lda #320
	sta e_state
	stz e_timer
	jmp @moves

; @marks: a mark (333) at new_x, for lightning on the floor. Changes A, X, Y, t_*, new_y and what NEW_PLAIN sets
@marks:	lda #.loword(PRIEST_FLOOR)
	sta new_y
	lda #.hiword(PRIEST_FLOOR)
	sta new_y + 2
	NEW_PLAIN
	MAKE TYPE_BALLOS_TARGET
	rts

; 320: ten strikes all through the room, from the left to the right
@strikes:
	stz e_xspeed
	stz e_yspeed
	PRIEST_LOOKS DIR_RIGHT
	UNLESS_TICK_FAR @moves_5
	inc e_animtimer
	PRIEST_FLICKERS e_animtimer, 4, 5
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(40)
	bne :+
	CALL_FAR screen_flash
	jmp @moves
:	sec
	sbc #TIME(51)
	bcc @moves_6
	ldx #TIME(10)
	jsr divide
	cpy #0
	bne @moves_6
	lsr a				; 64 pixels further each time
	sta new_x + 2
	lda #PRIEST_ROOM
	bcc :+
	lda #PRIEST_ROOM + PRIEST_FURTHER
:	sta new_x
	jsr @marks
	lda e_timer
	cmp #TIME(140) + 1
	bcc @moves_6
	lda #240
	sta e_state
@moves_6:
	jmp @moves

; ---- Beaten: the script sets state 1000
@beaten:
	cmp #1001
	jeq @drops
	jcc @is_beaten
	cmp #1003
	jeq @gets_up
	bcc @lies
	cmp #1004
	jeq @leaves
	jmp @idle
; 1002: he trembles on the floor for 150 steps
@lies:	UNLESS_TICK_FAR @trembles
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(150) + 1
	jcc @trembles
	stz e_timer
	inc e_state
	SHOWS 3
	bra @trembles
; 1000: he is beaten, 1001: he falls
@is_beaten:
	cmp #1000
	jne @idle
	inc e_state
	stz e_timer
	SHOWS 10
	lda e_x
	sta e_xmark
	lda e_x + 2
	sta e_xmark + 2
	stz e_xspeed
	BITS_OFF BIT_SHOOTABLE
	NEW_HERE
	lda #0				; all from one place: the original gives 16 for a width that counts in 1/512 pixel
	ldx #16
	CALL_NEAR smoke_right
	SOUND SOUND_BIG_CRASH
@drops:	PRIEST_FALLS PRIEST_DROPS
	PRIEST_COUNTS
	bit e_touch
	bpl @trembles
	jsr @trembling
	inc e_state
	stz e_timer
	jmp @moves
@trembles:
	jsr @trembling
	jmp @moves
; @trembling: he is a pixel to the left or right of his place (e_xmark), two steps each. Changes A
@trembling:
	lda e_timer
	and #2
	beq @to_his_left
	lda e_xmark
	clc
	adc #PIXEL
	sta e_x
	lda e_xmark + 2
	adc #0
	sta e_x + 2
	rts
@to_his_left:
	lda e_xmark
	sec
	sbc #PIXEL
	sta e_x
	lda e_xmark + 2
	sbc #0
	sta e_x + 2
	rts
; 1003: he gets up, and flies off
@gets_up:
	unless_tick @moves_7
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(30) + 1
	bcc @moves_7
	stz e_timer
	inc e_state
	SHOWS 3
	lda e_yspeed
	sec
	sbc #PRIEST_LEAVES
	sta e_yspeed
	PRIEST_LOOKS DIR_LEFT
	BITS_ON BIT_NO_WALLS
@moves_7:
	jmp @moves
; 1004: up, until he is above the room; then he is gone (1005)
@leaves:
	bit e_y + 2
	bpl @still_inside		; above the room he is gone, and the next Ballos comes
	stz e_xspeed
	stz e_yspeed
	inc e_state
	stz e_timer
	CALL_FAR screen_flash
	SOUND SOUND_TELEPORT
@still_inside:
	PRIEST_COUNTS
	PRIEST_FLICKERS e_timer, 8, 9
	jmp @moves
