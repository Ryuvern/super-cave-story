; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 72
; NAME sprinkler
; BANK 2
; Sprinkler (type 72), in Yamashita Farm, on the Plantation, in its Hideout and in the Rest Area: it throws drops of water (73), one and two in turn,
; while Quote is near. The original's 0x435DE0. Any direction but left: it is off.
; e_state counts the steps in which it throws. In every fourth step the picture's number is 0 again, but the old picture stays and no water comes.
.include "shared_moves.inc"
.include "shared_draw.inc"
SPRINKLER_SEES_X = POS($28000)
SPRINKLER_SEES_Y = POS($1E000)

	ROUTINE sprinkler
	lda e_dir
	dec a				; DIR_LEFT
	bne @none
	unless_tick @none
	lda e_animtimer
	eor #1
	sta e_animtimer
	beq @next
	lda e_frame
	bne @throws
	bra @shows
@none:	NEXT_OBJECT
@pauses:
	stz e_frame
	lda e_pics
	clc
	adc #4				; picture 1, to the right
	sta e_pic
	NEXT_OBJECT
@next:	lda e_frame
	bne @pauses
	inc e_frame
@shows:	PICTURE_CHANGED
@throws:
	WITHIN e_x, p_x, SPRINKLER_SEES_X, @off
	IF_WITHIN e_y, p_y, SPRINKLER_SEES_Y, @near
@off:	NEXT_OBJECT
; He is near: one drop, and a second one when e_state has become odd
@near:	NEW_HERE
	stz new_parent
	lda #DIR_LEFT
	sta new_dir
	inc e_state
	lda e_state
	lsr a
	bcc @one
	jsr @drop
@one:	jsr @drop
	NEXT_OBJECT

; One drop from where NEW_HERE has set the place, with a speed of its own. Changes A, X, Y, t_*
	; Up to $600 upwards and $180 down, up to $400 to a side
@drop:	ldx #.loword(-$200)
	ldy #$80
	jsr random_between
	sta new_yspeed
	asl a
	clc
	adc new_yspeed			; * 3
	SPEED_IS_A
	sta new_yspeed
	ldx #.loword(-$200)
	ldy #$200
	jsr random_between
	asl a
	SPEED_IS_A
	sta new_xspeed
	MAKE TYPE_WATER_DROP
	rts
