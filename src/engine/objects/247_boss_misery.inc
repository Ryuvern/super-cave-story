; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 247
; NAME boss_misery
; BANK 5
; Misery in the last fight (type 247, the Throne Room, 64). On her throne (1, 2) and beside it (21, 22) she only shuts her eyes; the script lets her
; fall (20) and fight (100): she hovers (101), flashes (111) and casts five black shots (112, type 248) or, every third time, a block over his head
; (113, 279). Then she is away (151): two halves of her picture (249) slide apart here and together there, and with less than 340 and 180 hp two
; rings (252) come with her each time. Far from Quote she casts three balls (161, type 250) first. Beaten she trembles (1001) and sinks (1010).
; In the names of this file BALCONY_ means her. e_timer = steps in this state, e_timer2 = spells so far, e_ymark = the height that she hovers
; around, or with e_xmark where she appears or trembles. The original's 0x456110.
OWN_FIELDS
OWN "balcony_hp", 2			; when she began to hover
.include "shared_random_place.inc"
.include "shared_moves.inc"
.include "shared_swing.inc"
.include "shared_chance.inc"
BALCONY_FALLS	= ACCEL($40)
BALCONY_SINKS	= ACCEL($10)
BALCONY_FASTEST	= SPEED($400)
BALCONY_APPEARS	= SPEED($200)		; upwards
BALCONY_SHOT	= SPEED($800)
BALCONY_BLINKS	= TIME(8)
BALCONY_HOVERS	= TIME(200)
BALCONY_FLASHES	= TIME(30)
BALCONY_CASTS	= TIME(30)
BALCONY_BETWEEN	= TIME(6)		; two shots
BALCONY_BLOCK	= TIME(10)
BALCONY_HALVES	= TIME(42)
BALCONY_AWAY	= TIME(50)
BALCONY_BALLS	= TIME(24)
.assert BALCONY_CASTS = 5 * BALCONY_BETWEEN, error, "The five shots are asked for by their steps"
BALCONY_GONE	= 8			; pictures
BALCONY_DEFEATED	= 7

; She shows this picture from now on
.macro BALCONY_PICTURE number
	.if number
	lda #number
	sta e_frame
	.else
	stz e_frame
	.endif
	PICTURE_CHANGED
.endmacro
; Now and then her eyes are shut, in state `state` with this picture. Both ways go on to @moves. For a state in which she only sits or stands
.macro BALCONY_EYES picture, state
	.local @shut, @not
	unless_tick @not
	RANDOM_IS 121, 10, @shut
@not:	jmp @moves
@shut:	lda #state
	sta e_state
	stz e_timer
	BALCONY_PICTURE picture
	jmp @moves
.endmacro
; Her eyes are shut: after BALCONY_BLINKS steps they are open again, in state `state` with this picture
.macro BALCONY_LOOKS picture, state
	.local @not
	unless_tick @not
	inc e_timer
	lda e_timer
	cmp #BALCONY_BLINKS + 1
	bcc @not
	lda #state
	sta e_state
	BALCONY_PICTURE picture
@not:	jmp @moves
.endmacro
; One more of her rings, at `place` of the circle, 256 = once around (252). new_x to new_parent are there already
.macro BALCONY_RING place
	lda #place
	sta new_dir
	MAKE TYPE_MISERY_RING
.endmacro
; One half of her picture, at new_x, new_y
.macro BALCONY_HALF way
	lda #way
	sta new_dir
	MAKE TYPE_MISERY_PHASE
.endmacro

	ROUTINE boss_misery
	lda e_state
	cmp #101
	jeq @hovers
	jcs @fights
	cmp #1
	beq @sits
	bcc @first
	cmp #2
	jeq @sits_blind
	cmp #21
	jeq @stands
	cmp #22
	jeq @stands_blind
	cmp #20
	jeq @falls
	cmp #100
	jeq @begins
	jmp @moves

; State 0
@first:	inc e_state
	lda e_y
	clc
	adc #POS($C00)
	sta e_y
	bcc :+
	inc e_y + 2
:	lda #.loword(POS($8000))
	sta e_ymark
	lda #.hiword(POS($8000))
	sta e_ymark + 2
; State 1 and 21, her eyes open
@sits:	BALCONY_EYES 1, 2
@stands:
	BALCONY_EYES 3, 22

; State 100: the fight begins, and goes on here after each time that she was away
@begins:
	inc e_state
	stz e_timer
	BALCONY_PICTURE 0
	BITS_ON BIT_SHOOTABLE
	lda e_hp
	sta e_balcony_hp
	SHOW
	HOLD HOLD_DOWN

; State 101
@hovers:
	FACE_PLAYER
	SWING e_y, e_yspeed, e_ymark, SWING_PULL_20_200, SWING_LIMIT_20_200
	unless_tick @still
	lda e_timer
	inc a
	sta e_timer
	cmp #BALCONY_HOVERS + 1
	bcs @flash
	lda e_hp			; or until she has lost 80
	clc
	adc #79
	cmp e_balcony_hp
	bmi @flash
@still:	NEXT_OBJECT
@flash:	stz e_timer
	lda #110
	sta e_state
	NEXT_OBJECT

; State 2 and 22, her eyes shut
@sits_blind:
	BALCONY_LOOKS 0, 1
@stands_blind:
	BALCONY_LOOKS 2, 21

; The states above 101
@fights:
	cmp #161
	jeq @balls
	cmp #111
	beq @flashes
	cmp #112
	jeq @shoots
	cmp #151
	jeq @away
	cmp #113
	jeq @drops
	cmp #150
	jeq @leaves
	cmp #160
	jeq @balls_begin
	cmp #1001
	jeq @trembles
	cmp #1010
	jeq @sinks
	cmp #1000
	jeq @beaten
	cmp #110
	beq @flash_begins
	jmp @moves

; State 110 and 111
@flash_begins:
	inc e_state
	stz e_timer
	stz e_yspeed
	BITS_OFF BIT_SHOOTABLE
	HOLD 0
@flashes:
	unless_tick @no_spell
	lda e_timer
	inc a
	sta e_timer
	cmp #BALCONY_FLASHES + 1
	bcs @spell
	lsr a
	lda #5
	bcs :+
	inc a
:	sta e_frame
	PICTURE_IS_A
@no_spell:
	NEXT_OBJECT
@spell:	stz e_timer
	BALCONY_PICTURE 4
	lda #112
	sta e_state
	inc e_timer2
	lda e_timer2			; every third one is the block. The inverse of 3 says whether a number is a multiple of it
	sta FACTOR_1
	lda #$AAAB
	sta FACTOR_2
	nop
	nop
	lda PRODUCT
	cmp #$5556
	bcs @no_spell
	inc e_state
	NEXT_OBJECT

; State 112: a shot every 6 steps, up to 4 of 256 beside him
@shoots:
	unless_tick @no_spell
	lda e_timer
	inc a
	sta e_timer
	cmp #1 * BALCONY_BETWEEN
	beq @shot
	cmp #2 * BALCONY_BETWEEN
	beq @shot
	cmp #3 * BALCONY_BETWEEN
	beq @shot
	cmp #4 * BALCONY_BETWEEN
	beq @shot
	cmp #5 * BALCONY_BETWEEN
	bcc @no_spell
	beq @shot
@spell_ends:
	stz e_timer
	lda #150
	sta e_state
	NEXT_OBJECT
@shot:	NEW_PLAIN
	NEW_HERE
	jsr angle_to_player
	pha
	ldx #.loword(-4)
	ldy #4
	jsr random_between
	clc
	adc 1,s
	sta 1,s
	lda #BALCONY_SHOT
	sta w_1
	lda 1,s
	jsr cosine_times
	sta new_xspeed
	pla
	jsr sine_times
	sta new_yspeed
	lda new_y
	clc
	adc #POS($800)
	sta new_y
	bcc :+
	inc new_y + 2
:	MAKE TYPE_MISERY_SHOT
	SOUND SOUND_FIREBALL
	NEXT_OBJECT

; State 113: a block falls from 64 pixels above him
@drops:	unless_tick @no_block
	lda e_timer
	inc a
	sta e_timer
	cmp #BALCONY_CASTS + 1
	jcs @spell_ends
	cmp #BALCONY_BLOCK
	bne @no_block
	stz new_xspeed
	stz new_yspeed
	stz new_parent
	lda #DIR_UP
	sta new_dir
	lda p_x
	sta new_x
	lda p_x + 2
	sta new_x + 2
	lda p_y
	sec
	sbc #.loword(POS($8000))
	sta new_y
	lda p_y + 2
	sbc #.hiword(POS($8000))
	sta new_y + 2
	MAKE TYPE_FALLING_BLOCK
@no_block:
	NEXT_OBJECT

; State 150 and 151: her picture parts here, and after 42 steps it comes together at a place drawn by chance
@leaves:
	inc e_state
	stz e_timer
	lda #BALCONY_GONE
	sta e_frame
	HIDE
	NEW_PLAIN
	NEW_HERE
	BALCONY_HALF DIR_LEFT
	BALCONY_HALF DIR_RIGHT
	RANDOM_PLACE e_xmark, 9, 31
	RANDOM_PLACE e_ymark, 5, 7
	SOUND SOUND_TELEPORT
@away:	unless_tick @not_yet
	lda e_timer
	inc a
	sta e_timer
	cmp #BALCONY_HALVES
	bne @not_halves
	NEW_PLAIN
	lda e_ymark
	sta new_y
	lda e_ymark + 2
	sta new_y + 2
	lda e_xmark
	clc
	adc #POS($2000)
	sta new_x
	lda e_xmark + 2
	adc #0
	sta new_x + 2
	BALCONY_HALF DIR_LEFT
	lda e_xmark
	sec
	sbc #POS($2000)
	sta new_x
	lda e_xmark + 2
	sbc #0
	sta new_x + 2
	BALCONY_HALF DIR_RIGHT
	NEXT_OBJECT
@not_halves:
	cmp #BALCONY_AWAY + 1
	bcs @there
@not_yet:
	NEXT_OBJECT

; She is there again
@there:	stz e_timer
	lda #.loword(-BALCONY_APPEARS)
	sta e_yspeed
	BITS_ON BIT_SHOOTABLE
	lda e_xmark
	sta e_x
	lda e_xmark + 2
	sta e_x + 2
	lda e_ymark
	sta e_y
	lda e_ymark + 2
	sta e_y + 2
	lda e_hp
	cmp #340
	bpl @no_rings
	stz new_x
	stz new_x + 2
	stz new_y
	stz new_y + 2
	NEW_PLAIN
	THIS_HANDLE
	stx new_parent
	MAKE TYPE_MISERY_RING		; the one that begins at 0 comes looking left
	BALCONY_RING $80
	lda e_hp
	cmp #180
	bpl @no_rings
	BALCONY_RING $40
	BALCONY_RING $C0
@no_rings:
	lda #100
	sta e_state
	WITHIN_ANY e_x, p_x, POS($E000) + 1, POS($E000) + 1, @far
	jmp @moves
@far:	lda #160
	sta e_state
	jmp @moves

; State 160 and 161: three balls, one every 24 steps, while she hovers
@balls_begin:
	inc e_state
	stz e_timer
	BALCONY_PICTURE 4
	FACE_PLAYER
	SHOW
	HOLD HOLD_DOWN
@balls:	unless_tick @swings
	lda e_timer
	inc a
	sta e_timer
	cmp #1 * BALCONY_BALLS
	beq @ball
	cmp #2 * BALCONY_BALLS
	beq @ball
	cmp #3 * BALCONY_BALLS
	bcc @swings
	bne @enough
@ball:	NEW_BESIDE 0, POS($800)
	NEW_PLAIN
	MAKE TYPE_MISERY_BALL
	SOUND SOUND_FIREBALL
	bra @swings
@enough:
	stz e_timer
	lda #100
	sta e_state
@swings:
	SWING e_y, e_yspeed, e_ymark, SWING_PULL_20_200, SWING_LIMIT_20_200
	NEXT_OBJECT

; State 20
@falls:	lda e_yspeed
	clc
	adc #BALCONY_FALLS
	sta e_yspeed
	HOLD_BY_SPEED
	lda e_touch
	bpl @moves			; TOUCH_FLOOR
	inc e_state
	BALCONY_PICTURE 2
	HOLD 0
	bra @moves

; State 1010, which the script gives her
@sinks:	lda e_yspeed
	clc
	adc #BALCONY_SINKS
	sta e_yspeed
	HOLD_BY_SPEED
	lda e_touch
	bpl @moves			; TOUCH_FLOOR
	lda #1020
	sta e_state
	BALCONY_PICTURE BALCONY_DEFEATED
	HOLD 0

; The end of most states: up or down by her speed, which has a limit
@moves:	lda e_yspeed
	bne :+
	NEXT_OBJECT
:	LIMIT e_yspeed, BALCONY_FASTEST
	MOVE_Y
	NEXT_OBJECT

; State 1000 and 1001: beaten
@beaten:
	inc e_state
	stz e_timer
	BITS_OFF BIT_SHOOTABLE
	stz e_yspeed
	lda e_x
	sta e_xmark
	lda e_x + 2
	sta e_xmark + 2
	lda e_y
	sta e_ymark
	lda e_y + 2
	sta e_ymark + 2
	BALCONY_PICTURE 4		; she may have been away
	SHOW
	HOLD 0
	lda #TYPE_MISERY_RING		; her rings and bats end in smoke
	CALL_FAR obj_delete_type
	NEW_HERE
	NEW_PLAIN
	.repeat 3
	MAKE TYPE_CLOUD
	.endrepeat
@trembles:
	unless_tick @done
	lda e_xmark + 2
	sta e_x + 2
	inc e_timer
	lda e_timer
	and #2				; a pixel to the right in two of four steps
	clc
	beq :+
	lda #PIXEL
:	adc e_xmark
	sta e_x
	bcc @done
	inc e_x + 2
@done:	NEXT_OBJECT
