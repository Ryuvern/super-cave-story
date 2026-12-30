; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 284
; NAME sue_frenzied
; BANK 4
; SPRITES 374
; Sue beside the Undead Core (type 284), made by the script of the Black Space (room 68): she flies straight at Quote or away from him, again and again.
; The original's 0x45F910. States: 0 and 1 she changes, 10 and 11 she has changed, 20 and 21 she comes to rest, 30 and 31 she thinks, 32 and 33 she flies
; past him, 34 and 35 at him, 40 and 41 a hit has stopped her, 42 she falls, 43 she lies, 99 the script holds her, 100 to 102 she is beaten, falls and lies.
; With less than SUE_LEAST of her life left, or when the Core is gone, she is beaten. e_timer = steps in this state.
; What she and Misery share, also their fall: shared_last_fight.inc.
; e_sue_life: her life when it was last looked at; for each 50 less she tells Misery (283, sue_hurt). e_timer2: her throws, two away and two at him.
SUE_LEAST	= 500			; with less life than this she is beaten
SUE_SMALL	= 12			; her picture as she was, still small
OWN_FIELDS
OWN "sue_life", 2
	.include "shared_moves.inc"
	.include "shared_last_fight.inc"

; Does she fly towards the middle of the room, this way? Goes on then, otherwise to `no`. pos, speed = one of her directions, size = the room's.
; Changes A, w_2
.macro SUE_GOES_IN pos, speed, size, no
	.local @far, @near, @yes
	lda size
	lsr a
	sta w_2
	lda pos + 1
	cmp w_2
	bmi @near
	bne @far
	lda pos
	and #$00FF
	beq no
@far:	lda speed
	bpl no
	bra @yes
@near:	lda speed
	beq no
	bmi no
@yes:
.endmacro

	ROUTINE sue_frenzied
	lda e_state
	cmp #100
	jcs @over
	lda e_hp
	cmp #SUE_LEAST
	jcc @beaten
	lda f:CORE_RECORD + r_type
	jeq @beaten
	lda e_state
	cmp #44
	bcs @held
	asl a
	tax
	jmp (.loword(@states),x)
@held:	cmp #99
	bne @flies
	; 99: the script holds her still
	stz e_xspeed
	stz e_yspeed
	jsr @appears
	SHOWS 9
	BITS_OFF BIT_SHOOTABLE
@flies:	FIGHT_MOVES

	; 0, 1: changing
@first:	inc e_state
	lda e_y
	sec
	sbc #$800
	sta e_y
	bcs :+
	dec e_y + 2
:	lda e_hp
	sta e_sue_life
	SOUND SOUND_TELEPORT
@changes:
	UNLESS_TICK_FAR @flies
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(50) + 1
	bcc :+
	ldx #10
	stx e_state
:	and #2
	beq @small
	lda e_frame
	cmp #11
	jeq @flies
@grown:	lda #11
	bra @looks
@small:	lda e_frame
	cmp #SUE_SMALL
	jeq @flies
	lda #SUE_SMALL
@looks:	sta e_frame
	PICTURE_CHANGED
	jmp @flies

	; 10: she has changed, and the red crystals are gone
@changed:
	inc e_state
	lda #TYPE_RED_CRYSTAL
	CALL_FAR obj_delete_type
	jmp @grown

	; 20, 21: coming to rest
@rest_begins:
	inc e_state
	stz e_timer
	stz e_animtimer
	stz e_damage
	jsr @appears
	SHOWS 0
	BITS_ON BIT_SHOOTABLE
	BITS_OFF BIT_NO_WALLS
@rests:	SLOWS e_xspeed
	SLOWS e_yspeed
	FACE_QUOTE DIR_LEFT
	lda e_sue_life
	sec
	sbc #50
	cmp e_hp
	bmi @counts_on
	beq @counts_on
	lda e_hp
	sta e_sue_life
	lda #10
	sta sue_hurt
@counts_on:
	UNLESS_TICK_FAR @flies
	SHOWS_ROUND TIME(20), 0, 1
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(80) + 1
	jcc @flies
	lda #30
	sta e_state
	jmp @flies

	; 30, 31: where to now?
@stops:	inc e_state
	stz e_timer
	SHOWS 2
	stz e_xspeed
	stz e_yspeed
@thinks:
	UNLESS_TICK_FAR @flies
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(16) + 1
	jcc @flies
	lda e_timer2
	inc a
	and #3
	sta e_timer2
	and #1
	asl a
	clc
	adc #32				; away from him, or at him with 34
	sta e_state
	jmp @flies

	; 32, 33: she flies towards a place 160 pixels behind him, and is seen only half of the time
@leaves:
	inc e_state
	stz e_timer
	BITS_OFF BIT_SHOOTABLE
	lda p_x
	cmp e_x
	lda p_x + 2
	sbc e_x + 2
	bmi @beyond_left
	lda #.loword($14000)
	ldy #.hiword($14000)
	bra @throws
@beyond_left:
	lda #.loword(-$14000)
	ldy #.hiword(-$14000)
@throws:
	jsr @flies_to
@slips:	UNLESS_TICK_FAR @touches
	inc e_timer
	lda e_timer
	and #2
	beq @unseen
	jsr @appears
	SHOWS 3
	bra @touches
@unseen:
	lda e_behind
	cmp #NOT_DRAWN
	beq @touches
	HIDE
@touches:
	lda e_timer
	cmp #TIME(50) + 1
	bcs @enough
	lda e_touch
	and #TOUCH_LEFT | TOUCH_RIGHT
	beq :+
@enough:
	lda #20
	sta e_state
:	jmp @flies

	; 34, 35: at him
@strikes:
	inc e_state
	stz e_timer
	lda #4
	sta e_damage
	lda #0
	tay
	jsr @flies_to
@whirls:
	UNLESS_TICK_FAR @hits
	inc e_timer
	SHOWS_ROUND TIME(1), 4, 7
	lda e_timer
	ldx #5
	jsr divide
	dey
	bne @hits
	SOUND SOUND_WINGS
@hits:	lda e_timer
	cmp #TIME(20) + 1
	bcc @touches
	lda e_shaking
	beq @touches
	lda #40
	sta e_state
	jmp @flies

	; 40, 41: hit
@hurts:	inc e_state
	stz e_timer
	SHOWS 2
	stz e_damage
	BITS_OFF BIT_NO_WALLS
@slows:	SLOWS e_xspeed
	SLOWS e_yspeed
	UNLESS_TICK_FAR @flies
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(6) + 1
	jcc @flies
	inc e_state
	stz e_timer
	lda #.loword(-LAUNCH_200_20)
	sta e_yspeed
	lda #.loword(-SPEED($200))
	ldx e_dir
	cpx #DIR_LEFT
	bne :+
	lda #SPEED($200)
:	sta e_xspeed
	jmp @flies

	; 42, 43: she falls, and lies for a moment
@drops:	SHOWS 9
	lda e_touch
	bpl :+
	inc e_state
	stz e_timer
	SHOWS 2
	FACE_QUOTE DIR_LEFT
:	lda e_yspeed
	clc
	adc #ACCEL($20)
	cmp #SPEED($5FF) + 1
	bmi :+
	lda #SPEED($5FF)
:	sta e_yspeed
	jmp @flies
@lies:	UNLESS_TICK_FAR @flies
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(16) + 1
	jcc @flies
	lda #20
	sta e_state
	jmp @flies

	; 100 and more: beaten
@over:	beq @beaten
	cmp #101
	beq @falls
	jmp @flies
@beaten:
	jsr @appears
	FIGHT_BEATEN
@falls:	FIGHT_FALLS 13, @flies

	; @appears: she is seen again, if she was not. Changes A, X, Y, t_1
@appears:
	lda e_behind
	cmp #NOT_DRAWN
	bne :+
	SHOW
:	rts

	; @flies_to: she sets out for the place Y:A to the side of Quote (0: for him), 3 of the original's pixels a step, and looks that way. No wall stops her
	; while she flies towards the middle of the room both ways. Changes everything but D
@flies_to:
	clc
	adc p_x
	sta way_x
	tya
	adc p_x + 2
	sta way_x + 2
	lda way_x
	sec
	sbc e_x
	sta way_x
	lda way_x + 2
	sbc e_x + 2
	sta way_x + 2
	lda p_y
	sec
	sbc e_y
	sta way_y
	lda p_y + 2
	sbc e_y + 2
	sta way_y + 2
	jsr angle_of
	THROW SPEED($600)
	BITS_OFF BIT_NO_WALLS
	SUE_GOES_IN e_x, e_xspeed, map_right, @walls
	SUE_GOES_IN e_y, e_yspeed, map_bottom, @walls
	BITS_ON BIT_NO_WALLS
@walls:	ldx #DIR_LEFT
	lda e_xspeed
	beq :+
	bmi :+
	ldx #DIR_RIGHT
:	cpx e_dir
	beq :+
	stx e_dir
	PICTURE_CHANGED
:	rts

; The way of each state from 0 to 43
@states:
	.word .loword(@first), .loword(@changes)
	.repeat 8
	.word .loword(@flies)
	.endrepeat
	.word .loword(@changed)
	.repeat 9
	.word .loword(@flies)
	.endrepeat
	.word .loword(@rest_begins), .loword(@rests)
	.repeat 8
	.word .loword(@flies)
	.endrepeat
	.word .loword(@stops), .loword(@thinks), .loword(@leaves), .loword(@slips), .loword(@strikes), .loword(@whirls)
	.repeat 4
	.word .loword(@flies)
	.endrepeat
	.word .loword(@hurts), .loword(@slows), .loword(@drops), .loword(@lies)
