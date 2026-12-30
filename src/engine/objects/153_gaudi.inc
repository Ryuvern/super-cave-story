; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 153
; NAME gaudi
; BANK 4
; Gaudi (type 153): it stands, blinks, turns and walks by chance, and jumps when it comes to a wall. The original's 0x446020. Where: Labyrinth H, W
; and M, and the Labyrinth Shop.
; States: 0 new, 1 stands, 2 eyes shut, 10 sets out, 11 walks, 20 jumps, 21 has landed. e_timer = steps in this state, or left to walk; e_timer2 =
; how long it has pushed against the wall in its jump. Picture 12 is the original's 20.
.include "shared_moves.inc"
.include "shared_gaudi.inc"
GAUDI_FALL	= ACCEL($40)
GAUDI_FASTEST	= SPEED($5FF)
GAUDI_WALKS	= SPEED($200)
GAUDI_FLIES	= SPEED($100)
GAUDI_SINKS	= POS($600)
GAUDI_BLINKS	= TIME(20)
GAUDI_LANDS	= TIME(10)
GAUDI_PUSHES	= TIME(10)
GAUDI_CHANCE	= 101			; each thing happens when random(0, 100) is 1

; GAUDI_DRAWS: the next number of the generator (random.s), written out for three in a row. In: A = `low`, the lower word of the last number, `high`
; = its upper one, FACTOR_1 = $43FD. Out: A = the lower word, `next` = the upper one, of which the original takes 15 bits. Changes X, Y, t_1
.macro GAUDI_DRAWS low, high, next
	sta FACTOR_2
	asl a
	sta t_1
	lda high
	adc #0
	tay
	lda PRODUCT
	ldx PRODUCT + 2
	sty FACTOR_2
	clc
	adc #.loword(2531011)
	tay
	txa
	adc #.hiword(2531011)
	clc
	adc PRODUCT
	clc
	adc t_1
	clc
	adc low
	sta next
	tya
.endmacro
; GAUDI_HIT: goes to `hit` when A, such an upper word, has the rest 1 by 101. Twice the number less 1 is a multiple of 202 then, and only then is
; its product with the inverse of 101 modulo 65536 (FACTOR_1) so small.
; Changes: A.
; Cost:    22 cycles when it does not go there, counted; REST_OF (random.inc) alone takes 37, counted the same way.
GAUDI_INVERSE	= 45421
.assert (GAUDI_INVERSE * GAUDI_CHANCE) & $FFFF = 1, error, "The inverse of 101"
.macro GAUDI_HIT hit
	asl a
	dec a
	dec a
	sta FACTOR_2
	lda #65534 / GAUDI_CHANCE
	cmp PRODUCT
	bcc :+
	jmp hit
:
.endmacro

	ROUTINE gaudi
	GAUDI_SLEEPS
	lda e_state
	dec a
	beq @stands
	jmp @others
@stands:				; the usual state, and the dearest: three draws in every step
	UNLESS_TICK_FAR @falls
	lda #$43FD
	sta FACTOR_1
	lda seed
	GAUDI_DRAWS seed, seed + 2, o_1
	sta o_3
	GAUDI_DRAWS o_3, o_1, o_2
	sta o_4
	GAUDI_DRAWS o_4, o_2, seed + 2
	sta seed
	lda seed + 2
	ldx #GAUDI_INVERSE
	stx FACTOR_1
	GAUDI_HIT @wants_to_walk
@second:
	lda o_2
	GAUDI_HIT @turns
@third:	lda o_1
	GAUDI_HIT @blinks
@falls:	FALL_HOLDS GAUDI_FALL, GAUDI_FASTEST
	lda e_xspeed
	beq @stays
	MOVE_BY_A e_x
@stays:	lda e_hp
	cmp #GAUDI_LIFE
	bmi @beaten
	NEXT_OBJECT
@beaten:
	GAUDI_BEATEN
	NEXT_OBJECT

@wants_to_walk:				; the last of the three draws wins over the first
	lda #10
	sta e_state
	jmp @second
@turns:	ldx #DIR_LEFT
	lda e_dir
	cmp #DIR_LEFT
	bne :+
	ldx #DIR_RIGHT
:	stx e_dir
	PICTURE_CHANGED
	jmp @third
@blinks:
	lda #1
	sta e_frame
	PICTURE_CHANGED
	stz e_timer
	lda e_state
	cmp #10
	beq :+
	lda #2
	sta e_state
:	jmp @falls

@others:				; A = the state less 1
	cmp #11 - 1
	bne :+
	jmp @walks
:	cmp #2 - 1
	beq @shut
	cmp #20 - 1
	bne :+
	jmp @jumps
:	cmp #21 - 1
	beq @landed
	cmp #10 - 1
	beq @sets_out
	cmp #0
	bmi @first
	jmp @falls			; no state of its own
@first:	lda #1
	sta e_state
	stz e_xspeed
	stz e_frame
	PICTURE_CHANGED
	lda e_y				; the map holds it 3 pixels too high
	clc
	adc #GAUDI_SINKS
	sta e_y
	bcc :+
	inc e_y + 2
:	jmp @stands

@shut:	lda #GAUDI_BLINKS
	bra :+
@landed:
	lda #GAUDI_LANDS
:	sta o_1
	UNLESS_TICK_FAR @falls
	lda e_timer
	cmp o_1
	inc e_timer
	bcs @stands_again
	jmp @falls
@stands_again:
	lda #1
	sta e_state
	stz e_frame
	PICTURE_CHANGED
	jmp @falls

@sets_out:
	lda #11
	sta e_state
	lda #100 - 25 + 1
	jsr random_below
	clc
	adc #TIME(25)
	sta e_timer
	lda #2
	sta e_frame
	PICTURE_CHANGED
	stz e_animtimer
	HOLD_ON HOLD_ACROSS
@walks:	ldx #GAUDI_WALKS
	lda e_dir
	cmp #DIR_LEFT
	bne :+
	ldx #.loword(-GAUDI_WALKS)
:	stx e_xspeed
	unless_tick @wall
	lda e_animtimer
	inc a
	cmp #TIME(3) + 1
	bcc @same
	lda e_frame
	inc a
	cmp #6
	bcc :+
	lda #2
:	sta e_frame
	PICTURE_CHANGED
	lda #0
@same:	sta e_animtimer
	lda e_timer
	beq @tired
	dec a
	sta e_timer
@wall:	lda e_dir			; at a wall it jumps, also in its last step
	beq @right
	cmp #DIR_LEFT
	bne @goes_on
	bit e_touch
	bvs @up
@goes_on:
	jmp @falls
@right:	lda e_touch
	lsr a
	bcc @goes_on
@up:	lda #2
	sta e_frame
	PICTURE_CHANGED
	lda #.loword(-LAUNCH_5FF_40)
	sta e_yspeed
	lda #20
	sta e_state
	HOLD_ON HOLD_ACROSS | HOLD_DOWN	; (across too: it may have stopped in this very step)
	lda #SOUND_ENEMY_JUMPS
@sounds:				; none in the ending, where he is hidden
	tay
	lda p_flags
	and #2
	bne @goes_on
	tya
	jsr sound_new
	jmp @falls
@tired:	lda #1
	sta e_state
	stz e_frame
	PICTURE_CHANGED
	stz e_xspeed
	HOLD_BY_SPEED
	bra @wall

@jumps:	unless_tick @flies		; after ten steps at the wall it turns round
	lda e_dir
	beq @to_right
	cmp #DIR_LEFT
	bne @free
	bit e_touch
	bvs @pushes
@free:	stz e_timer2
	bra @flies
@to_right:
	lda e_touch
	lsr a
	bcc @free
@pushes:
	lda e_timer2
	inc a
	sta e_timer2
	cmp #GAUDI_PUSHES + 1
	bmi @flies
	ldx #DIR_LEFT
	lda e_dir
	beq :+
	ldx #DIR_RIGHT
:	stx e_dir
	PICTURE_CHANGED
@flies:	ldx #GAUDI_FLIES
	lda e_dir
	cmp #DIR_LEFT
	bne :+
	ldx #.loword(-GAUDI_FLIES)
:	stx e_xspeed
	bit e_touch
	bmi @lands
	jmp @falls
@lands:	lda #21
	sta e_state
	lda #12
	sta e_frame
	PICTURE_CHANGED
	stz e_timer
	stz e_xspeed
	HOLD 0
	lda #23
	jmp @sounds
