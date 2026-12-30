; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 88
; NAME igor
; BANK 1
; BETWEEN x=igor_rest_x y=igor_rest_y
; The fight with Igor in the Egg Corridor (type 88). The original's 0x438B10. He stands (0, 1), walks at Quote (2, 3), strikes when he is near (4 to 6),
; jumps when he does not reach him (7, 8), and with half of his life gone he turns away each third time and spits (9, 10). Pictures: 0, 1 standing,
; 2 to 5 walking, 6 his fist is up, 7 the blow, 8, 9 his mouth is open, 10 in the air, 11 landed.
; e_timer2 = attacks, igor_spits = 1: he is going to spit, igor_slopes: for FALL_NOTED.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_igor.inc"
.include "shared_between.inc"
OWN_FIELDS
OWN "igor_slopes", 2
OWN "igor_spits", 2
OWN "igor_rest_x", 2
OWN "igor_rest_y", 2
IGOR_NEAR	= POS($3000)

; His hit box, whole pixels to the front and up; to the back 8, down 16. Changes A, X, Y, t_*
.macro IGOR_REACHES front, top
	THIS_HANDLE
	lda #front
	sta t_1
	lda #top
	sta t_2
	lda #8
	sta t_3
	lda #16
	sta t_4
	jsr object_hit_box
	VOID_BOX
.endmacro

	ROUTINE igor
	FLIES_BEGINS e_igor_rest_x, e_igor_rest_y
	lda e_state
	cmp #3
	jne @other
@walks:
	inc e_timer
	PICTURES 3, 2, 5
	lda e_timer
	cmp #TIME(16) + 1
	bcc @near
	ldx e_igor_spits
	jne @opens
	cmp #TIME(50) + 1
	jcs @jumps
@near:	lda e_dir			; near enough: also when Quote is behind him
	cmp #DIR_LEFT
	bne @right
	lda e_igor_spits
	bne @to_left
	IS_BELOW e_x, p_x, IGOR_NEAR, @to_left
	inc e_state
@to_left:
	GOES_LEFT POS($200)
	jmp @falls
@right:	lda e_igor_spits
	bne @to_right
	IS_BELOW p_x, e_x, IGOR_NEAR, @to_right
	inc e_state
@to_right:
	GOES_RIGHT POS($200)
@falls:	FALL_NOTED POS($40), POS($5FF), e_igor_slopes, @finish

@goes:	MOVE_X
	jmp @falls
; He is going to spit: his mouth opens
@opens:	lda #9
	sta e_state
	stz e_xspeed
	PICTURE 8
	WALK_ENDS
	jmp @falls
@jumps:	lda #7
	sta e_state
	stz e_timer
	PICTURE 10
	lda #.loword(-POS($400))
	sta e_yspeed
	AHEAD_AT POS($300)
	lda #2
	sta e_damage
	NOTE_DOWN e_igor_slopes
	jmp @goes

@other:	cmp #1
	beq @stands
	cmp #11
	jcs @goes
	asl a
	tax
	jmp (.loword(@states),x)
; From state 0 on; 1 and 3 were asked for before
@states:
	.word .loword(@begins), 0, .loword(@sets_out), 0, .loword(@raises), .loword(@lifts), .loword(@blow), .loword(@flies), .loword(@landed)
	.word .loword(@turns), .loword(@spits)

@begins:
	lda #1
	sta e_state
	stz e_xspeed
	stz e_animtimer
	PICTURE 0
	WALK_ENDS
@stands:
	PICTURES 5, 0, 1
	inc e_timer			; after an attack it begins where that has left it
	lda e_timer
	cmp #TIME(50) + 1
	bcc @on
	inc e_state
@on:	jmp @falls

@sets_out:
	inc e_state
	stz e_timer
	stz e_animtimer
	PICTURE 2
	stz e_igor_spits
	inc e_timer2
	lda e_timer2
	cmp #3
	bcc @at_him
	lda e_hp
	cmp #150 + 1			; of 300
	bpl @at_him
	inc e_igor_spits
	TURNS_TO_PLAYER DIR_RIGHT, DIR_LEFT
	bra @sets
@at_him:
	TURNS_TO_PLAYER DIR_LEFT, DIR_RIGHT
@sets:	WALK_BEGINS
	jmp @walks

@raises:
	inc e_state
	stz e_xspeed
	stz e_timer
	PICTURE 6
	WALK_ENDS
; 5: his fist is up for 12 steps, then he strikes: 5 life, and a hit box as long as his arm
@lifts:
	inc e_timer
	lda e_timer
	cmp #TIME(12) + 1
	bcc @waits
	inc e_state
	stz e_timer
	PICTURE 7
	SOUND SOUND_SMALL_CRASH
	lda #5
	sta e_damage
	IGOR_REACHES 24, 0		; the box of his fist; the original's begins 1/512 pixel above his middle
	lda #1
	sta e_hit_top
	inc e_span_y
@waits:	jmp @falls

@blow:
	inc e_timer
	lda e_timer
	cmp #TIME(10) + 1
	bcc @waits
	IGOR_REACHES 8, 16
@calm:	stz e_state
	stz e_damage
	PICTURE 0
	jmp @goes

@in_air:
	jmp @goes
; 7: he jumps, until he lands in smoke
@flies:	bit e_touch
	bpl @in_air			; TOUCH_FLOOR
	inc e_state
	PICTURE 11
	SOUND SOUND_QUAKE
	QUAKE TIME(30)
	stz e_damage
	NEW_HERE
	lda #12
	ldx #4
	ldy #12
	jsr smoke_thrown
	jmp @goes

@landed:
	lda e_xspeed
	beq :+
	stz e_xspeed
	WALK_ENDS
:
	inc e_timer
	lda e_timer
	cmp #TIME(10) + 1
	bcs @calm
@stay:	jmp @falls

; 9 and 10: he turns to Quote; after 50 steps his mouth flickers, after 100 he spits at every sixth, and after 132 it is over
@turns:	inc e_state
	stz e_timer
	TURNS_TO_PLAYER DIR_LEFT, DIR_RIGHT
@spits:
	inc e_timer
	lda e_timer
	cmp #TIME(100) + 1
	bcc @mouth
	ldx #TIME(6)
	jsr divide
	dey
	bne @mouth
	IGOR_SPITS $600
@mouth:	ldx #8
	lda e_timer
	cmp #TIME(50) + 1
	bcc :+
	and #2
	beq :+
	inx
:	cpx e_frame
	beq :+
	stx e_frame
	PICTURE_CHANGED
:	lda e_timer
	cmp #TIME(132) + 1
	jcc @stay
	stz e_state
	stz e_timer2
	PICTURE 0
	jmp @goes
@finish:	FLIES_ENDS e_igor_rest_x, e_igor_rest_y
