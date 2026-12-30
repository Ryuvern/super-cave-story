; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The fans (types 96 to 99) in one text: FAN is the whole routine. A fan blows Quote away, and drops (199) show the wind. States: 0 new: with the
; direction right (0) it blows from the next step on, else it stays off; 1 off; 2 it blows.
; way: DIR_* of the drops; new_across, e_across, new_along, e_along: the drops begin up to 8 pixels beside its middle on the first axis; p_across,
; p_along: Quote's place on both. The wind reaches him while he is less than 8 pixels beside its middle on the first axis and in front of it, less
; than 96 pixels away, on the other; before: he is in front of it when his place is smaller (1) or greater (0); p_speed: which speed he gets.
.include "shared_draw.inc"
.if .not .definedmacro(FAN)
FAN_SEES_X	= POS($28000)
FAN_SEES_Y	= POS($1E000)
FAN_WIND	= $20			; PLAYER_WIND of src/player: no friction in his next step
FAN_BLOWS_BESIDE = POS($1000)
FAN_BLOWS_FAR	= POS($C000)
FAN_BLOWS	= ACCEL($88)

.macro FAN way, new_across, e_across, new_along, e_along, p_across, p_along, before, p_speed
	lda e_state
	dec a
	dec a
	beq :+
	jmp @off
@no_drop:
	jmp @wind
:	unless_tick @no_drop
	.ifdef RESTING			; three pictures, a new one in each step. Fans side by side turn alike, whoever of them rested (step.s)
	lda f:TURNS
	and #3
	.else
	lda e_frame
	inc a
	cmp #3
	bcc :+
	lda #0
:
	.endif
	sta e_frame
	asl a				; the same to both sides
	asl a
	adc e_pics
	sta e_pic
; A drop, one step in six, only where somebody can see it
	WITHIN e_x, p_x, FAN_SEES_X, @far
	IF_WITHIN e_y, p_y, FAN_SEES_Y, @draws
@far:	jmp @wind
@draws:
	DRAW_15				; random(0, 5) == 1: it is odd, and half of it a multiple of 3
	lsr a
	bcc @wind
	IS_MULTIPLE 3, $AAAB, @wind
	jmp @drop
@wind:	WITHIN e_across, p_across, FAN_BLOWS_BESIDE, @end
	.if before			; how far in front of it he is, in half pixels
	lda e_along + 1
	sec
	sbc p_along + 1
	.else
	lda p_along + 1
	sec
	sbc e_along + 1
	.endif
	beq @beside
	cmp #FAN_BLOWS_FAR / 256
	beq @farthest
	bcs @end			; also when he is behind it
@blows:	lda p_speed
	.if before
	sec
	sbc #FAN_BLOWS
	.else
	clc
	adc #FAN_BLOWS
	.endif
	sta p_speed
	.if way < 2
	lda #FAN_WIND
	tsb p_flags
	.endif
@end:	NEXT_OBJECT
	; The lowest bytes decide
@beside:
	.if before
	lda p_along
	cmp e_along
	.else
	lda e_along
	cmp p_along
	.endif
	bcc @blows
	NEXT_OBJECT
@farthest:
	sep #$20
	.a8
	.if before
	lda e_along
	cmp p_along
	.else
	lda p_along
	cmp e_along
	.endif
	rep #$20
	.a16
	bcc @blows
	NEXT_OBJECT

; A drop at the fan's mouth
@drop:	NEW_SPREAD new_across, e_across, 8
	lda e_along
	sta new_along
	lda e_along + 2
	sta new_along + 2
	stz new_xspeed			; the drop draws its own
	stz new_yspeed
	stz new_parent
	lda #way
	sta new_dir
	MAKE TYPE_FAN_DROP
	jmp @wind

; Here A = the state less 2
@off:	inc a
	beq @still			; state 1
	inc a
	bne @rests
	lda e_dir			; state 0, also when a script sets it: to the right (0) it blows from the next step on
	bne @still
	lda #2
	sta e_state
@still:	lda e_frame
	beq @rests
	stz e_frame
	PICTURE_CHANGED
@rests:	NEXT_OBJECT
.endmacro
.endif
