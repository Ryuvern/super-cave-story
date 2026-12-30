; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 12
; NAME balrog_figure
; BANK 1
; SPRITES 132 195
; Balrog as a figure in scenes (type 12): he stands, shakes, smiles, walks, flies away or vanishes as the script says. The original's 0x428B10.
; Scripts put him where the story needs him: the Shack, the Gum Room, the Sand Zone, Jenka's House, the Seal Chamber and others.
; States: 1 stands, 2 shuts his eyes, 11 bends his knees, 12 flies away, 21 is beaten and shakes, 30 smiles, 41 and 43 the spell of the Gum Room,
; 50 turns his back, 61 walks, 71 vanishes, 81 shakes, 101 bends his knees with Quote and Curly, 102 flies through the ceiling with them.
; 10, 20, 40, 42, 60, 70, 80 and 100 are the first step of the state behind them. With any other number he stays as he is.
; Only 21 and 81 have gravity. e_timer2 = steps of the shaking. His pictures are the original's but for 1 = 4, 4 = 6, 6 and 13 = 7.
; In the Gum Room they are greenish (sprite 195): the room's table of pictures has that one at the place of 132.
; Sounds: 72 beaten, 23 his steps, 29 he vanishes, 26 he is out of the room, 44 the ceiling breaks.
.include "shared_far.inc"
.include "shared_chance.inc"
.include "shared_teleport.inc"
.include "shared_people.inc"
OWN_FIELDS
OWN "balrog_smokes", 2			; 1: a cloud now and then
FIGURE_12_PULL	= ACCEL($20)
FIGURE_12_FASTEST = SPEED($5FF)
FIGURE_12_FLIES	= SPEED($800)
FIGURE_12_WALK	= SPEED($200)
FIGURE_12_SHUT	= TIME(16)
FIGURE_12_BENT	= TIME(30)
FIGURE_12_BEATEN = TIME(100)
FIGURE_12_SMILES = TIME(100)
FIGURE_12_STEP	= TIME(3)
FIGURE_12_FADES	= TIME(64)
FIGURE_12_LIFTS	= TIME(20)
FIGURE_12_QUAKE	= TIME(30)
FIGURE_12_STRONG = TIME(10)
FIGURE_12_ROWS	= 35			; the rows of the Seal Chamber
FIGURE_12_AWAY	= POS($4000)		; so far above the room his flight with them ends

; FIGURE_12_WAITS: a step more in e_timer (behind unless_tick); goes to `no` until there were more than `wait`, with a short branch. Changes: A, e_timer
.macro FIGURE_12_WAITS wait, no
	lda e_timer
	inc a
	sta e_timer
	cmp #(wait) + 1
	bcc no
.endmacro
; FIGURE_12_SHAKES: behind unless_tick: shaking, a pixel to the right in two steps, to the left in the next two.
; Changes: A, e_timer2, e_x
.macro FIGURE_12_SHAKES
	.local @right, @done
	inc e_timer2
	lda e_timer2
	and #2
	bne @right
	lda e_x
	sec
	sbc #PIXEL
	sta e_x
	bcs @done
	dec e_x + 2
	bra @done
@right:	lda e_x
	clc
	adc #PIXEL
	sta e_x
	bcc @done
	inc e_x + 2
@done:
.endmacro
; FIGURE_12_TAKES_OFF: the start of his flight: through the ceiling and out of the room. On to the state behind this one. Changes: A, X
.macro FIGURE_12_TAKES_OFF
	inc e_state
	stz e_timer
	lda #3
	sta e_frame
	PICTURE_CHANGED
	lda #.loword(-FIGURE_12_FLIES)
	sta e_yspeed
	BITS_ON BIT_NO_WALLS
	HOLD HOLD_DOWN
.endmacro

	ROUTINE balrog_figure
	lda e_state
	dec a
	jne @other
@stands:
	unless_tick @moves
	RANDOM_IS 101, 0, @shuts
; The end of nearly every state: a cloud of smoke now and then if he smokes, and his way by his speeds. No walls are asked here: those are the engine's
@moves:	lda e_balrog_smokes
	bne @smokes
@goes:	lda e_xspeed			; most of the time he has no speed
	ora e_yspeed
	bne @flies_on
	NEXT_OBJECT
@shuts:	inc e_state
	stz e_timer
	lda #4
	sta e_frame
	PICTURE_CHANGED
	bra @moves
@smokes:
	unless_tick @goes
	RANDOM_IS 11, 0, @a_cloud
	jmp @goes
@flies_on:
	MOVE_X
	MOVE_Y
	NEXT_OBJECT
@a_cloud:
	NEW_HERE
	lda #12
	tay
	ldx #1
	jsr smoke_thrown
	jmp @goes

; A = e_state - 1: less than 0 = new, above 101 = no state of his own
@other:	jmi @first
	cmp #102
	jcs @moves
	asl a
	tax
	jmp (.loword(@states),x)
@first:	inc e_state
	stz e_frame
	PICTURE_CHANGED
	jmp @stands
; 2: his eyes are shut
@shut:	unless_tick @moves_2
	FIGURE_12_WAITS FIGURE_12_SHUT, @moves_2
	dec e_state
	stz e_frame
	PICTURE_CHANGED
@moves_2:
	jmp @moves

; 10, 11: he bends his knees before he flies away
@bends:	inc e_state
	stz e_timer
	stz e_balrog_smokes
	lda #2
	sta e_frame
	PICTURE_CHANGED
@bent:	unless_tick @moves_2
	FIGURE_12_WAITS FIGURE_12_BENT, @moves_2
	FIGURE_12_TAKES_OFF
	jmp @moves
; 12: on his way out. A wall ends only his way across
@flies:	lda e_touch
	and #TOUCH_LEFT | TOUCH_RIGHT
	beq :+
	stz e_xspeed
:	lda e_y + 2
	bpl @moves_2			; his middle is still below the room's upper edge
	SOUND SOUND_QUAKE
@is_out:
	QUAKE FIGURE_12_QUAKE
@last_step:
	lda e_balrog_smokes		; the original draws one more number for the clouds
	beq :+
	RANDOM_IS 11, 0, @last_cloud
:	OBJECT_ENDS
@last_cloud:
	NEW_HERE
	lda #12
	tay
	ldx #1
	jsr smoke_thrown
	OBJECT_ENDS

; 20, 21: he has been beaten in a fight: he falls, smokes and shakes; then he bends his knees (11) and flies away (12)
@is_beaten:
	inc e_state
	stz e_timer
	stz e_timer2
	lda #5
	sta e_frame
	PICTURE_CHANGED
	NEW_HERE
	lda #12
	tay
	ldx #4
	jsr smoke_thrown
	SOUND SOUND_BIG_CRASH
	HOLD HOLD_DOWN
@beaten:
	unless_tick @falls
	lda #1
	sta e_balrog_smokes
	FIGURE_12_SHAKES
	bit e_touch
	bpl @falls			; he shakes for 100 steps on the floor
	FIGURE_12_WAITS FIGURE_12_BEATEN, @falls
	lda #11
	sta e_state
	stz e_timer
	lda #2
	sta e_frame
	PICTURE_CHANGED
; Gravity for the states 21 and 81
@falls:	bit e_touch
	bpl @in_air
	ldx e_behind			; he has landed
	lda f:RECORDS + r_draw,x
	and #HOLD_DOWN
	beq @in_air
	HOLD 0
@in_air:
	lda e_yspeed
	clc
	adc #FIGURE_12_PULL
	cmp #FIGURE_12_FASTEST + 1
	bmi @not_too_fast
	lda #FIGURE_12_FASTEST
@not_too_fast:
	sta e_yspeed
	jmp @moves
; 80, 81: he shakes until the script says something else
@will_shake:
	inc e_state
	stz e_timer2
	HOLD HOLD_DOWN
@shakes:
	SHOWS_PICTURE 5
	stz e_xspeed
	unless_tick @falls_2
	FIGURE_12_SHAKES
@falls_2:
	jmp @falls

; 30: he smiles for 100 steps; state 0 lets him stand again
@smiles:
	SHOWS_PICTURE 6
	unless_tick @moves_3
	FIGURE_12_WAITS FIGURE_12_SMILES, @moves_3
	stz e_state
	stz e_frame
	PICTURE_CHANGED
@moves_3:
	jmp @moves

; 40, 41: the spell of the Gum Room strikes him: he lifts his hands for two steps and has his beaten picture for two
@is_struck:
	inc e_state
	stz e_timer
@struck:
	unless_tick @moves_3
	inc e_animtimer
	lda e_animtimer
	and #2
	beq @hands_up
	SHOWS_PICTURE 5
	jmp @moves
@hands_up:
	SHOWS_PICTURE 7
	jmp @moves
@turns_frog:				; he is there for two steps and gone for two, until the script takes him away
	inc e_state
	stz e_timer
@half_frog:
	unless_tick @moves_3
	inc e_animtimer
	lda e_animtimer
	and #2
	beq @is_seen
	lda e_behind
	cmp #NOT_DRAWN
	beq @moves_3
	HIDE
	jmp @moves
@is_seen:
	SHOWS_PICTURE 7
	lda e_behind
	cmp #NOT_DRAWN
	bne @moves_3
	SHOW
	jmp @moves

; 50: he turns his back
@back:	SHOWS_PICTURE 8
	lda e_xspeed
	beq @moves_4
	stz e_xspeed
	HOLD 0
@moves_4:
	jmp @moves
; 60, 61: he walks to the side that he looks to, with a sound for each foot
@sets_out:
	inc e_state
	stz e_animtimer
	lda #9
	sta e_frame
	PICTURE_CHANGED
	HOLD HOLD_ACROSS
@walks:	AHEAD FIGURE_12_WALK
	sta e_xspeed
	unless_tick @moves_4
	lda e_animtimer
	inc a
	cmp #FIGURE_12_STEP + 1
	bmi @same
	stz e_animtimer
	PICTURE_CHANGED
	lda e_frame
	inc a
	cmp #13
	bcc :+
	lda #9
:	sta e_frame
	cmp #10
	beq @foot
	cmp #11
	bne @moves_4
@foot:	SOUND SOUND_LANDS
	jmp @moves
@same:	sta e_animtimer
	jmp @moves

; 70, 71: he vanishes from his feet up, a row in two steps
@will_vanish:
	inc e_state
	lda #FIGURE_12_FADES
	sta e_timer
	lda #7
	sta e_frame
	SOUND SOUND_TELEPORT
@vanishes:
	unless_tick @moves_4
	lda e_timer
	dec a
	beq @gone
	sta e_timer			; twice the rows; from 48 on more than he has
	CUT_IS_A 1
	jmp @moves
@gone:	jmp @last_step

; 100, 101: he carries Quote (150) and Curly (117) out of the Seal Chamber: their figures go, and two passengers (355) hang on him instead
@bends_with_them:
	inc e_state
	stz e_timer
	lda #2
	sta e_frame
	PICTURE_CHANGED
@bent_with_them:
	unless_tick @moves_5
	FIGURE_12_WAITS FIGURE_12_LIFTS, @moves_5
	FIGURE_12_TAKES_OFF
	lda #150			; Quote and Curly are his passengers now
	jsr type_delete
	lda #117
	jsr type_delete
	stz new_x
	stz new_x + 2
	stz new_y
	stz new_y + 2
	NEW_PLAIN
	THIS_HANDLE
	sta new_parent
	MAKE TYPE_BALROG_PASSENGER
	lda #DIR_UP
	sta new_dir
	MAKE TYPE_BALROG_PASSENGER
@moves_5:
	jmp @moves

; 102: he flies up through the ceiling. Where he meets a block he breaks it and the ones to its left and right
@breaks_out:
	lda e_y + 1			; the row and the column of the block that his middle is in
	bmi @above
	.repeat TILE_SHIFT - 8
	lsr a
	.endrepeat
	cmp #FIGURE_12_ROWS
	bcs @moves_5
	tay
	lda e_x + 1
	.repeat TILE_SHIFT - 8
	lsr a
	.endrepeat
	tax
	lda map_width
	sta FACTOR_1
	sty FACTOR_2
	txa
	phx
	clc
	; A = the column, PRODUCT = the row * the width of the room
	adc PRODUCT
	tax
	lda f:BLOCK_MAP,x
	plx
	and #$00FF
	beq @moves_5
	phy
	phx
	lda #0
	jsr change_tile
	lda 1,s
	dec a
	tax
	lda 3,s
	tay
	lda #0
	jsr change_tile
	plx
	inx
	ply
	lda #0
	jsr change_tile
	SOUND SOUND_BLAST
	QUAKE_STRONG FIGURE_12_STRONG
	jmp @moves
; Above the room: 32 pixels further up he is gone
@above:	cmp #.loword(-FIGURE_12_AWAY / 256)
	jcc @is_out
	jmp @moves
; Where to go for each state, eight in a row: 1 to 8, 9 to 16 ... 97 to 102
@states:	; 1 to 102
	.word .loword(@stands), .loword(@shut), .loword(@moves), .loword(@moves), .loword(@moves), .loword(@moves), .loword(@moves), .loword(@moves)
	.word .loword(@moves), .loword(@bends), .loword(@bent), .loword(@flies), .loword(@moves), .loword(@moves), .loword(@moves), .loword(@moves)
	.word .loword(@moves), .loword(@moves), .loword(@moves), .loword(@is_beaten), .loword(@beaten), .loword(@moves), .loword(@moves), .loword(@moves)
	.word .loword(@moves), .loword(@moves), .loword(@moves), .loword(@moves), .loword(@moves), .loword(@smiles), .loword(@moves), .loword(@moves)
	.word .loword(@moves), .loword(@moves), .loword(@moves), .loword(@moves), .loword(@moves), .loword(@moves), .loword(@moves), .loword(@is_struck)
	.word .loword(@struck), .loword(@turns_frog), .loword(@half_frog), .loword(@moves), .loword(@moves), .loword(@moves), .loword(@moves), .loword(@moves)
	.word .loword(@moves), .loword(@back), .loword(@moves), .loword(@moves), .loword(@moves), .loword(@moves), .loword(@moves), .loword(@moves)
	.word .loword(@moves), .loword(@moves), .loword(@moves), .loword(@sets_out), .loword(@walks), .loword(@moves), .loword(@moves), .loword(@moves)
	.word .loword(@moves), .loword(@moves), .loword(@moves), .loword(@moves), .loword(@moves), .loword(@will_vanish), .loword(@vanishes), .loword(@moves)
	.word .loword(@moves), .loword(@moves), .loword(@moves), .loword(@moves), .loword(@moves), .loword(@moves), .loword(@moves), .loword(@will_shake)
	.word .loword(@shakes), .loword(@moves), .loword(@moves), .loword(@moves), .loword(@moves), .loword(@moves), .loword(@moves), .loword(@moves)
	.word .loword(@moves), .loword(@moves), .loword(@moves), .loword(@moves), .loword(@moves), .loword(@moves), .loword(@moves), .loword(@moves)
	.word .loword(@moves), .loword(@moves), .loword(@moves), .loword(@bends_with_them), .loword(@bent_with_them), .loword(@breaks_out)
