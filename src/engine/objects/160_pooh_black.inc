; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 160
; NAME pooh_black
; BANK 3
; Black Pooh (type 160): he falls on Quote from above the room, stands and loses bubbles (161) when he is hit, and jumps away after the 31st; then
; the bubbles rain on Quote, and he falls again. The original's 0x447700. The script of the Clinic Ruins makes him.
; States: 0 new, 1 falls from far above, through everything, 2 falls, and the floor counts, 3 has landed, 4 stands, 5 flies up, 6 is away. e_timer2
; = bubbles that he has lost, or steps in 5 and 6. bubble_x, bubble_y = where all bubbles fly to.
.include "shared_pooh.inc"
POOH_FALLS	= SPEED($A00)
POOH_JUMPS	= SPEED($C00)
POOH_COMES	= SPEED($5FF)
POOH_LANDED	= TIME(24)
POOH_LOSES	= 30
POOH_FLIES	= TIME(60)
POOH_AWAY	= TIME(110)
POOH_HURTS	= 20
POOH_SOLID	= POS($10000)		; so far below the top of the room the walls count for him
POOH_DEEP	= POS($320000)
.assert .loword(POOH_SOLID) = 0, error, "Black Pooh: asked with the upper half alone"

	POOH_BUBBLES_VANISH pooh_vanish
	POOH_THROWS pooh_throws

pooh_loses:				; hit: a bubble in every second step while he shakes
	unless_tick pooh_end
	jsr pooh_throws
	MAKE TYPE_POOH_BUBBLE
	lda e_timer2
	inc a
	cmp #POOH_LOSES + 1
	bcs :+
	sta e_timer2
	bra pooh_end
:	stz e_timer2
	inc e_state
	lda #.loword(-POOH_JUMPS)
	sta e_yspeed
	BITS_ON BIT_NO_WALLS
	HOLD HOLD_DOWN
	lda #3
	sta e_frame
	PICTURE_CHANGED
	bra pooh_moves

; The entry. The states stand before and behind it, so that short branches reach them
	ROUTINE pooh_black
	lda e_state
	cmp #4
	bne pooh_busy
	lda e_x
	sta bubble_x
	lda e_x + 2
	sta bubble_x + 2
	lda e_y
	sta bubble_y
	lda e_y + 2
	sta bubble_y + 2
	lda e_shaking
	lsr a
	bcs pooh_loses
pooh_end:				; he stands. But he can have landed on a block's corner, whose wall has then pushed him aside: he falls on
	lda e_yspeed
	bne pooh_moves
	NEXT_OBJECT

pooh_busy:
	jcc pooh_comes
	cmp #5
	bne pooh_away
	lda e_x				; flying up, the bubbles behind him
	sta bubble_x
	lda e_x + 2
	sta bubble_x + 2
	lda e_y
	sta bubble_y
	lda e_y + 2
	sta bubble_y + 2
	unless_tick pooh_moves
	lda e_timer2
	inc a
	cmp #POOH_FLIES + 1
	bcc :+
	inc e_state
	lda #0
:	sta e_timer2
pooh_moves:
	MOVE_Y
	NEXT_OBJECT

pooh_away:	lda p_x				; the bubbles rain
	sta bubble_x
	lda p_x + 2
	sta bubble_x + 2
	lda #.loword(POOH_DEEP)
	sta bubble_y
	lda #.hiword(POOH_DEEP)
	sta bubble_y + 2
	unless_tick pooh_moves
	lda e_timer2
	inc a
	sta e_timer2
	cmp #POOH_AWAY + 1
	bcc pooh_moves
	lda #10
	sta e_timer2
	lda p_x
	sta e_x
	lda p_x + 2
	sta e_x + 2
	stz e_y
	stz e_y + 2
	lda #POOH_COMES
	sta e_yspeed
	lda #1
	sta e_state
	bra pooh_moves

pooh_comes:	cmp #2
	jeq pooh_falls
	bcs pooh_landed
	dec a
	beq pooh_drops
	inc e_state			; his first step
	BITS_OFF BIT_SOFT
	HOLD HOLD_DOWN
	lda #3
	sta e_frame
	PICTURE_CHANGED
pooh_drops:	FACE_QUOTE DIR_LEFT
	lda #POOH_FALLS
	sta e_yspeed
	lda e_y + 2
	dec a
	bpl :+
	unless_tick pooh_to_moves
	inc e_timer2
	bra pooh_to_moves
:	BITS_OFF BIT_NO_WALLS
	inc e_state
pooh_to_moves:	jmp pooh_moves

pooh_landed:
	unless_tick @on
	stz e_damage
	lda e_timer
	inc a
	sta e_timer
	cmp #POOH_LANDED + 1
	bcc @on
	stz e_timer2
	inc e_state
	stz e_frame
	PICTURE_CHANGED
@on:	jmp pooh_end

pooh_falls:	lda #POOH_FALLS
	sta e_yspeed
	lda e_touch
	bpl :+				; TOUCH_FLOOR
	jsr pooh_lands
:	lda e_y				; he hurts only who stands below him
	cmp p_y
	lda e_y + 2
	sbc p_y + 2
	bpl pooh_harmless
	lda p_touch
	bpl pooh_harmless
	lda #POOH_HURTS
	bra :+
pooh_harmless:
	lda #0
:	sta e_damage
	bra pooh_to_moves

; pooh_lands: the bubbles are gone, smoke, a quake and two sounds; state 3. Changes A, X, Y, o_1, t_*, h_*, new_*
pooh_lands:
	jsr pooh_vanish
	NEW_HERE
	lda #POOH_BESIDE
	tay
	ldx #4
	jsr smoke_thrown
	lda #3
	sta e_state
	stz e_timer
	QUAKE TIME(30)
	SOUND SOUND_QUAKE
	SOUND SOUND_BIG_CRASH
	HOLD 0
	lda #2
	sta e_frame
	PICTURE_CHANGED
	rts
