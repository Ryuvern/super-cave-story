; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 82
; NAME misery_stand
; BANK 1
; Misery stands, casts her spells and flies away (type 82), in the scenes of the Storehouse, the Sand Zone, the Core,
; the Throne Room and the Black Space.
; The original's 0x4375E0. Its picture 7 is 4 here.
; States: 0 new, 1 stands, 2 her eyes are shut, 11 floats, 14 stands with another picture, 15 and 16 make her bubble (66), 20 and 21 she flies away,
; 25 to 27 a spell, 30 to 32 she raises her staff, 40 and 41 three shots, 50 shows the picture 8.
; She has no speed to the side: no script and no line of hers gives her one.
; Sounds: 21 the bubble, 101 the thunder, 33 her shots at the Doctor's ghost.
.include "shared_misery.inc"
.include "shared_moves.inc"
MISERY_WINKS	= TIME(8)
MISERY_LIFTS	= TIME(10)
MISERY_HOLDS	= TIME(100)
MISERY_SHOT_1	= TIME(30)
MISERY_SHOT_2	= TIME(40)
MISERY_SHOT_3	= TIME(50)
MISERY_SHOT	= SPEED($600)

	ROUTINE misery_stand
	lda e_state
	cmp #14
	jeq @stands
	dec a
	jne @other
@waits:	unless_tick @moves
	RANDOM_IS 121, 10, @winks
@moves:
	lda e_yspeed			; only when she flies away
	beq :+
	MOVE_BY_A e_y
:	NEXT_OBJECT
@winks:	inc e_state
	stz e_timer
	lda #3
	bra @shows

@other:	jmi @first
	dec a
	jne @spells
	unless_tick @moves		; 2: her eyes are shut
	lda e_timer
	inc a
	sta e_timer
	cmp #MISERY_WINKS + 1
	bcc @moves
@waits_again:
	lda #1
	sta e_state
	inc a
@shows:	sta e_frame
	PICTURE_CHANGED
	bra @moves

@stands:
	lda e_yspeed
	beq :+
	MOVE_BY_A e_y
:	MISERY_BLINKS 2, 3
@floats:				; nothing in the game asks for it here
	MOVE_Y
	MISERY_BLINKS 0, 1

@spells:
	lda e_state
	cmp #21
	jeq @away_goes
	bcs @above_21
	cmp #16
	jeq @bubble_goes
	bcs :+
	cmp #15
	jeq @bubble
	cmp #11
	jeq @floats
	jmp @moves
:	cmp #20
	jeq @away
	jmp @moves
@above_21:
	cmp #32
	beq @holds
	bcs @above_32
	cmp #31
	beq @lifts
	cmp #30
	beq @staff
	cmp #26
	jeq @spell_goes
	cmp #27
	jeq @spell_waits
	cmp #25
	jeq @spell
@moves_too:
	jmp @moves

@staff:	inc e_state			; she raises her staff
	stz e_animtimer
	lda #3
	sta e_frame
	PICTURE_CHANGED
@lifts:	unless_tick @moves_too
	lda e_animtimer
	inc a
	sta e_animtimer
	cmp #MISERY_LIFTS + 1
	bcc @moves_too
	inc e_state
	stz e_animtimer
	lda #4
	jmp @shows
@holds:	unless_tick @moves_too
	lda e_animtimer
	inc a
	sta e_animtimer
	cmp #MISERY_HOLDS + 1
	bcc @moves_too
	jmp @waits_again

@above_32:
	cmp #41
	beq @shoots
	cmp #40
	beq @takes_aim
	cmp #50
	bne @moves_too
	MISERY_SHOWS 8
	jmp @moves
; 40 and 41: three shots to the right (11), each a little upwards by chance; then she is new again
@takes_aim:
	inc e_state
	stz e_timer
@shoots:
	MISERY_SHOWS 4
	unless_tick @moves_too
	lda e_timer
	inc a
	sta e_timer
	cmp #MISERY_SHOT_1
	beq @shot
	cmp #MISERY_SHOT_2
	beq @shot
	cmp #MISERY_SHOT_3
	beq @shot
	jcc @moves_too
	stz e_state
	jmp @moves
@shot:	NEW_BESIDE 8 * PIXEL, -8 * PIXEL
	NEW_PLAIN
	lda #MISERY_SHOT
	sta new_xspeed
	lda #$200 + 1			; the original's random(-$200, 0)
	jsr random_below
	sec
	sbc #$200
	SPEED_IS_A
	sta new_yspeed
	MAKE TYPE_IGOR_SHOT
	SOUND SOUND_SNAKE
	jmp @moves

	MISERY_MAKES_BUBBLE @bubble, @bubble_goes, @moves_too, @stands_far
	MISERY_LEAVES @away, @away_goes, @moves_too
	MISERY_CASTS @spell, @spell_goes, @spell_waits, @moves_far, @calm
@moves_far:
	jmp @moves
@stands_far:
	jmp @stands
@calm:	stz e_state
	stz e_frame
	PICTURE_CHANGED
	jmp @moves
@first:	inc e_state
	lda #2
	sta e_frame
	PICTURE_CHANGED
	jmp @waits
