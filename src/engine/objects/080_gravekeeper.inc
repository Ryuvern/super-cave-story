; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 80
; NAME gravekeeper
; BANK 2
; BETWEEN x=keeper_rest_x y=keeper_rest_y
; The Gravekeeper (type 80), in the Graveyard: he walks at Quote, lifts his blade when he is near, and strikes. Only then a shot can hurt him, and
; only with the lifted blade his hit box is long enough for the blow. The original's 0x436AE0.
; States: 0 new, 1 stands, 2 walks at Quote, 3 his blade is up, 4 the blow, 5 the blade is down. e_timer = steps of the states 3 to 5; e_timer2 = 1:
; a wall has stopped him. Far from Quote he stands and looks at him: the usual way.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_moves.inc"
.include "shared_between.inc"
OWN_FIELDS
OWN "keeper_rest_x", 2
OWN "keeper_rest_y", 2

KEEPER_FALL	= POS($20)
KEEPER_WALKS	= POS($100)
KEEPER_MOST	= POS($400)
; A slip of the original: in a fall faster than $5FF it sets the speed to the side, and the fall has no limit. The speed is that before this step's pull
KEEPER_SLIDES	= POS($5FF)
KEEPER_TOO_FAST	= POS($600 - $20)
KEEPER_TOO_HIGH	= POS($5FF + $20)
KEEPER_SEES_X	= POS($10000)
KEEPER_SEES_UP	= POS($6000)
KEEPER_SEES_DOWN = POS($4000)
KEEPER_NEAR	= POS($2000)

; It shows this picture from now on. Changes A
.macro KEEPER_SHOWS number
	.local @same
	lda e_frame
	cmp #number
	beq @same
	lda #number
	sta e_frame
	PICTURE_CHANGED
@same:
.endmacro

	ROUTINE gravekeeper
	FLIES_BEGINS e_keeper_rest_x, e_keeper_rest_y
	lda e_state
	dec a
	jne @busy
@stands:
	lda e_frame
	bne @picture
@pictured:
	lda e_x + 1			; from him to Quote: which way he looks, and whether he sees him
	sec
	sbc p_x + 1
	beq @close
	jmi @right
@left:	ldx e_dir
	dex
	beq @looks_left
	ldx #DIR_LEFT
	stx e_dir
	PICTURE_CHANGED
@looks_left:
	cmp #KEEPER_SEES_X / 256
	bcc @seen
	bne @idles
	sep #$20			; just so far: the lowest bytes decide
	.a8
	lda e_x
	cmp p_x
	rep #$20
	.a16
	bcs @idles
@seen:	lda e_y + 1
	sec
	sbc p_y + 1
	WITHIN_2 e_y, p_y, KEEPER_SEES_DOWN, KEEPER_SEES_UP, @idles
	lda #2				; he comes
	sta e_state
	stz e_animtimer
@idles:	lda e_shaking
	bne @hit
@rests:	IF_RESTS @on
	jmp @finish
@on:	jmp @moves
@picture:
	stz e_frame
	PICTURE_CHANGED
	jmp @pictured
@close:	sep #$20			; the same half pixel: he is near enough, and the lowest bytes say on which side
	.a8
	lda p_x
	cmp e_x
	rep #$20
	.a16
	lda #0
	jcc @left
	dec a
@right:	ldx e_dir
	bne @turns_right
@looks_right:
	cmp #.loword(-KEEPER_SEES_X / 256)
	beq @edge_right
	bcs @seen
	bra @idles
@turns_right:
	stz e_dir
	PICTURE_CHANGED
	bra @looks_right
@edge_right:				; just so far: the lowest bytes decide
	sep #$20
	.a8
	lda p_x
	cmp e_x
	rep #$20
	.a16
	jcc @seen
	bra @idles
@hit:	lda #2				; something hits him: he comes, however far Quote is
	sta e_state
	stz e_animtimer
	dec a
	sta e_frame
	PICTURE_CHANGED
	BITS_OFF BIT_SHOOTABLE
	jmp @moves

@first:	lda #1
	sta e_state
	BITS_OFF BIT_SHOOTABLE
	stz e_damage
	lda #4
	jsr @reaches
	jmp @stands
; His hit box reaches A pixels to the front, and 12 up, 4 back and 8 down. Changes A, X, Y, t_*
@reaches:
	sta t_1
	lda #12
	sta t_2
	lda #4
	sta t_3
	asl a
	sta t_4
	THIS_HANDLE
	jmp object_hit_box

; A = e_state - 1
@busy:	bmi @first
	dec a
	jne @blade
	ANIMATE TIME(6), 0, 3
@walks:	WITHIN e_x, p_x, KEEPER_NEAR, @beyond
	lda #3
	sta e_state
	stz e_timer
	lda #18
	jsr @reaches
	BITS_ON BIT_SHOOTABLE
	SOUND SOUND_FIREBALL
@beyond:
	FACE_QUOTE DIR_RIGHT
	ldx e_xspeed
	lda e_dir
	beq :+
	lda #.loword(-KEEPER_WALKS)
	bra @pace_set
:	lda #KEEPER_WALKS
@pace_set:
	sta e_xspeed
	txa
	beq @stood
	lda e_timer2
	jeq @moves
	lda e_touch			; he was at a wall, and has made a step
	and #TOUCH_LEFT | TOUCH_RIGHT
	jne @moves
	stz e_timer2
	bra @holds
@stood:	lda e_timer2			; at a wall he tries it every second step: not yet
	jne @moves
@holds:	HOLD_ON HOLD_ACROSS
	jmp @moves

@blade:	dec a
	bne @blow
	lda e_xspeed			; the blade is up
	beq :+
	stz e_xspeed
	HOLD_ACROSS_ENDS		; he may still fall
:	KEEPER_SHOWS 4
	inc e_timer
	lda e_timer
	cmp #TIME(40) + 1
	jcc @moves
	lda #4
	sta e_state
	stz e_timer
	SOUND SOUND_BLADE
	jmp @moves
@blow:	dec a
	bne @strikes
	lda #10
	sta e_damage
	KEEPER_SHOWS 5
	inc e_timer
	lda e_timer
	cmp #TIME(2) + 1
	jcc @moves
	lda #5
	sta e_state
	stz e_timer
	jmp @moves
@strikes:
	dec a
	bne @moves			; no state of its own
	KEEPER_SHOWS 6			; the blade is down, and still hurts
	inc e_timer
	lda e_timer
	cmp #TIME(60) + 1
	jcc @moves
	stz e_state

; The end of every state, except when he rests in state 1: his speed to the side has a limit and a wall ends it, then he falls
@moves:	lda e_xspeed
	beq @falls
	bmi @leftwards
	cmp #KEEPER_MOST + 1
	bcc :+
	lda #KEEPER_MOST
	sta e_xspeed
:	lda e_touch
	lsr a
	bcs @stopped
	bra @speed
@leftwards:
	cmp #.loword(-KEEPER_MOST)
	bcs :+
	lda #.loword(-KEEPER_MOST)
	sta e_xspeed
:	bit e_touch
	bvs @stopped
@speed:	lda e_yspeed
	beq :+
	jsr @slip
:	MOVE_X
	bra @down
@stopped:
	stz e_xspeed
	HOLD_ACROSS_ENDS
	lda #1
	sta e_timer2
@falls:	lda e_yspeed
	beq @down
	jsr @slip
	lda e_xspeed
	beq @down
	HOLD_ON HOLD_ACROSS
	MOVE_X
@down:	FALL_HOLDS KEEPER_FALL
	jmp @finish
; The slip above: falling or rising too fast sets the speed to the side. Changes A
@slip:	lda e_yspeed
	bmi :+
	cmp #KEEPER_TOO_FAST
	bcc @no_slip
	lda #KEEPER_SLIDES
	sta e_xspeed
	rts
:	cmp #.loword(-KEEPER_TOO_HIGH)
	bcs @no_slip
	lda #.loword(-KEEPER_SLIDES)
	sta e_xspeed
@no_slip:
	rts
@finish:	FLIES_ENDS e_keeper_rest_x, e_keeper_rest_y
