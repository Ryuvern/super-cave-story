; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 200
; NAME dragon_zombie
; BANK 5
; Zombie dragon of the ruined Egg Corridor (type 200, eight in room 49): it never moves; when Quote is near it breathes five shots (202) at the
; place where he stood. The original's 0x44E5F0.
; States: 0 its first step, 10 waits, 20 and 21 looks at him, 30 and 31 breathes, 100 is beaten and stays. e_timer = steps in this state; e_timer2 =
; the pause until it looks for him again; e_xmark, e_ymark = where he stood when it began to breathe.
; Sounds: 33 breathes, 72 beaten.
.if .not .definedmacro(jeq)
.macpack longbranch
.endif
DRAGON_LIFE	= 950			; of its 1000: with less it is beaten
DRAGON_SEES	= POS($E000)
DRAGON_PICTURE	= TIME(30)
DRAGON_LOOKS	= TIME(30)
DRAGON_LAST	= TIME(40)
DRAGON_BREATHES	= TIME(60)
DRAGON_MOUTH	= POS($1C00)
DRAGON_SHOT	= SPEED($600)

	ROUTINE dragon_zombie
	lda e_hp
	cmp #DRAGON_LIFE
	jmi	@beaten
	lda e_state
	cmp #10
	jne	@other
@waits:	unless_tick @looks
	lda e_animtimer
	inc a
	cmp #DRAGON_PICTURE + 1
	bcs @next
	sta e_animtimer
	lda e_frame			; it comes from picture 4
	cmp #2
	bcs @first
; State 10: two pictures in turn, and is he near? Not during the pause
@counts:
	lda e_timer2
	beq @sees
	dec a
	sta e_timer2
	beq @sees
@end:	NEXT_OBJECT
@looks:	lda e_timer2
	bne @end
@sees:	WITHIN e_x, p_x, DRAGON_SEES, @end
	lda #20
	sta e_state
	NEXT_OBJECT
@next:	stz e_animtimer
	lda e_frame
	bne @first
	lda #1
	bra @shows
@first:	lda #0
@shows:	sta e_frame
	PICTURE_CHANGED
	bra @counts
; Beaten: smoke, its experience, and it stays as a wreck that nothing strikes any more
@beaten:
	lda e_state
	cmp #100
	bcs @end
	SOUND SOUND_BIG_CRASH
	NEW_HERE
	ldx #8
	lda #20
	CALL_NEAR smoke_right
	NEW_HERE
	lda e_exp
	jsr exp_drop
	BITS_OFF BIT_SHOOTABLE
	stz e_damage
	lda #100
	sta e_state
	lda #5
	sta e_frame
	PICTURE_CHANGED
	NEXT_OBJECT
@other:	bcc @begins
	cmp #30
	bcc @watches
	jeq	@aims
	cmp #31
	jne	@end
; State 31: a shot with every eighth of 40 steps, then it only stands with its mouth open, then the pause
@breathes:
	unless_tick @end_3
	lda e_timer
	inc a
	sta e_timer
	cmp #DRAGON_LAST
	bcs @late
	and #7				; every eighth step
	dec a
	jeq	@shot
@end_3:	NEXT_OBJECT
@late:	cmp #DRAGON_BREATHES + 1
	bcc @end_2
	lda #10
	sta e_state
	stz e_animtimer
	lda #100 + 1
	jsr random_below
	clc
	adc #TIME(100)
	sta e_timer2
@end_2:	NEXT_OBJECT
@begins:
	cmp #0
	bne @end_2
	lda #10
	sta e_state
	stz e_timer2
	jmp @waits
; State 20 and 21: it blinks, and looks at him
@watches:
	cmp #21
	beq @blinks
	bcs @end_2
	inc e_state
	stz e_timer
@blinks:
	unless_tick @faces
	inc e_timer
	lda e_timer
	ldx #3
	bit #2
	beq :+
	dex
:	cpx e_frame
	beq :+
	stx e_frame
	PICTURE_CHANGED
:	cmp #DRAGON_LOOKS + 1
	bcc @faces
	lda #30
	sta e_state
@faces:	FACE_PLAYER
	NEXT_OBJECT
; State 30
@aims:	inc e_state
	stz e_timer
	lda #4
	sta e_frame
	PICTURE_CHANGED
	lda p_x
	sta e_xmark
	lda p_x + 2
	sta e_xmark + 2
	lda p_y
	sta e_ymark
	lda p_y + 2
	sta e_ymark + 2
	jmp @breathes
; A shot from its mouth
@shot:	lda e_dir
	dec a
	beq @left
	NEW_BESIDE DRAGON_MOUTH, 0
	bra @aimed
@left:	NEW_BESIDE -DRAGON_MOUTH, 0
@aimed:	NEW_PLAIN
	lda e_xmark
	sec
	sbc new_x
	sta way_x
	lda e_xmark + 2
	sbc new_x + 2
	sta way_x + 2
	lda e_ymark
	sec
	sbc e_y
	sta way_y
	lda e_ymark + 2
	sbc e_y + 2
	sta way_y + 2
	jsr angle_of
	sta o_1
	lda #13				; up to 6 of 256 beside it
	jsr random_below
	clc
	adc o_1
	sec
	sbc #6
	and #$FF
	sta o_1
	MAKE TYPE_DRAGON_SHOT
	bcs @breath
	lda #DRAGON_SHOT
	sta w_1
	lda o_1
	jsr object_throw
@breath:
	lda p_flags
	and #PLAYER_HIDDEN
	bne @quiet
	SOUND SOUND_SNAKE
@quiet:	NEXT_OBJECT
