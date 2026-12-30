; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 10
; NAME balrog_shooting
; BANK 1
; SPRITES 132
; 10 (NXEngine has no name for it): a Balrog who shoots three times, jumps at the player and lands with a quake. Nothing in the game
; makes him; the original has this type, so it has a routine here too.
N010_ACCEL_20 = ACCEL($20)
N010_SPEED_5FF = SPEED($5FF)

; The original's 0x428540. States: 0 new, 1 stands for 12 steps, 2 shoots after every 16 steps, three times, 3 bends his knees, 4 jumps at the player,
; 5 has landed. e_timer = steps of the state, e_timer2 = shots left.
; The code stands here twice, for 50 and for 60 steps: speeds and the numbers that belong to them differ. The comments in the middle are the routine in C:
; o = the object, xinertia and yinertia = its two speeds, DX and DY = how far the player is to its right and below it, blockl, blockr and blockd =
; a wall at its left, at its right, the floor. TIME, SPEED and POS turn the original's numbers into those of the build, and
; PLAIN leaves a number as it is. A speed has 16 bits: the upper half of what wide_divide_010 gives is lost.
.if STEPS = 50

L_ai_balrog_shooting_010 = ENGINE_LOCALS_END + 0
	ROUTINE balrog_shooting
						; switch (o->state)
	lda e_state
	cmp #2
	beq @s9
	cmp #4
	bne @s6
						; if (o->blockl || o->blockr)
	bit e_touch
	bvs @s2
	lda e_touch
	and #1
	bne @s1
						; o->damage = (DY > POS(0x2000)) ? PLAIN(5) : 0;
	lda e_y+1
	sbc p_y+1
	cmp #$FFE0
	bmi @s3
@b55:
	beq @s4
@b58:
	lda #0
						; if (o->blockd)
	bit e_touch
	bmi @s5
@b107:
	sta e_damage
						; o->dir = (DX - o->xinertia > 0) ? RIGHT : LEFT; // he looks at the player from where he will be after this step
	lda p_x
	sec
	sbc e_x
	sta L_ai_balrog_shooting_010 + 8
	lda p_x+2
	sbc e_x+2
	sta L_ai_balrog_shooting_010 + 8+2
	lda e_xspeed
	sta L_ai_balrog_shooting_010 + 12
	bmi @b85
@b84:
	lda L_ai_balrog_shooting_010 + 8
	sec
	sbc L_ai_balrog_shooting_010 + 12
	sta L_ai_balrog_shooting_010 + 4
	lda L_ai_balrog_shooting_010 + 8+2
	sbc #0
	tay
	lda L_ai_balrog_shooting_010 + 4
	cmp #1
	tya
	sbc #0
	bpl @s7
	lda e_dir
	cmp #1
	bne @s8
@b100:
	lda e_xspeed
	bne @b101
@b102:
	jmp @leave
@s9:
	bra @b3
@s8:
	jmp @b96
@s7:
@s10:
	jmp @b89
@s6:
	jmp @b4
@s5:
	jmp @b66
@s4:
	jmp @b57
@s3:
	jmp @b56
@s1:
@s2:
	jmp @b45
@b85:
	lda L_ai_balrog_shooting_010 + 8
	sec
	sbc L_ai_balrog_shooting_010 + 12
	sta L_ai_balrog_shooting_010 + 4
	lda L_ai_balrog_shooting_010 + 8+2
	sbc #$FFFF
	tay
	lda L_ai_balrog_shooting_010 + 4
	cmp #1
	tya
	sbc #0
	bpl @s10
	lda e_dir
	cmp #1
	bne @s11
@b101:
	MOVE_X
	jmp @leave
@s11:
	bra @b121
@s12:
	jmp @b27
@b3:
						; if (++o->timer > TIME(16))
	unless_tick @b14
	lda e_timer
	inc a
	cmp #17
	bpl @s12
	sta e_timer
						; o->dir = (DX - o->xinertia > 0) ? RIGHT : LEFT; // he looks at the player from where he will be after this step
	lda p_x
	sec
	sbc e_x
	sta L_ai_balrog_shooting_010 + 8
	lda p_x+2
	sbc e_x+2
	sta L_ai_balrog_shooting_010 + 8+2
	lda e_xspeed
	sta L_ai_balrog_shooting_010 + 12
	bmi @b85
	jmp @b84
@b14:
	lda p_x
	sec
	sbc e_x
	sta L_ai_balrog_shooting_010 + 8
	lda p_x+2
	sbc e_x+2
	sta L_ai_balrog_shooting_010 + 8+2
	lda e_xspeed
	sta L_ai_balrog_shooting_010 + 12
	bmi @s13
	jmp @b84
@s13:
	jmp @b85
@b96:
	lda #1
	sta e_dir
	stz e_pic
	lda e_xspeed
	bne @moves_on_now
	jmp @b102
@moves_on_now:
	bra @b101
@s14:
	jmp @b6
@b4:
	cmp #1
	bne @s14
@b7:
						; if (++o->timer > TIME(12))
	unless_tick @b14
	lda e_timer
	inc a
	cmp #13
	bpl @s15
	sta e_timer
	bra @b14
@s15:
	jmp @b19
@b121:
	lda #1
	sta e_dir
	stz e_pic
	MOVE_X
@leave:
	FALL_HELD N010_ACCEL_20, N010_SPEED_5FF, hold_now_010
	NEXT_OBJECT
@s16:
	jmp @b10
@s17:
	jmp @b71
@s18:
	jmp @b109
@b6:
	cmp #3
	beq @b9
	cmp #5
	bne @s16
	lda e_xspeed
	bne @s17
@b73:
						; if (++o->timer > TIME(3))
	unless_tick @s18
	lda e_timer
	inc a
	cmp #4
	bpl @s19
	sta e_timer
						; o->dir = (DX - o->xinertia > 0) ? RIGHT : LEFT; // he looks at the player from where he will be after this step
	lda p_x
	sec
	sbc e_x
	sta L_ai_balrog_shooting_010 + 8
	lda p_x+2
	sbc e_x+2
	sta L_ai_balrog_shooting_010 + 8+2
	stz L_ai_balrog_shooting_010 + 12
	jmp @b84
@s19:
	jmp @b78
@b9:
						; if (++o->timer > TIME(3))
	unless_tick @s20
	lda e_timer
	inc a
	cmp #4
	bpl @s21
	sta e_timer
@s20:
	jmp @b14
@s21:
	jmp @b38
@b89:
	lda e_dir
	beq @s22
	stz e_dir
	stz e_pic
@s22:
	jmp @b100
@b56:
	lda #5
						; if (o->blockd)
	bit e_touch
	bmi @b66
	jmp @b107
@b66:
	ldx e_behind			; it is on the floor: HOLD_BY_SPEED, but no HOLD_DOWN for a speed down
	lda f:RECORDS + r_draw,x
	and #CHAIN_HANDLE
	ldy e_xspeed
	beq :+
	ora #CHAIN_CLOSER | HOLD_ACROSS
:	ldy e_yspeed
	bpl :+
	ora #CHAIN_CLOSER | HOLD_DOWN
:	sta f:RECORDS + r_draw,x
						; o->state = 5;
	lda #5
	sta e_state
						; o->timer = 0;
	stz e_timer
						; o->frame = 2;
	lda #2
	sta e_frame
	stz e_pic
						; quake(TIME(30)); // with its sound
	lda #30
	CALL_FAR camera_quake
	lda #SOUND_QUAKE
	jsr sound_new
						; o->damage = 0;
	stz e_damage
	jmp @b14
@b45:
	lda e_xspeed
	beq @b47
						; o->xinertia = 0;
	stz e_xspeed
	HOLD_BY_SPEED
@b47:
						; o->damage = (DY > POS(0x2000)) ? PLAIN(5) : 0;
	lda e_y+1
	sec
	sbc p_y+1
	cmp #$FFE0
	bmi @s23
	jmp @b55
@s23:
	jmp @b56
@b27:
						; o->timer2--;
	dec e_timer2
						; o->timer = 0;
	stz e_timer
						; uint8_t angle = GetAngle(PLACE_X, PLACE_Y + POS(0x800), player->x, player->y);
	lda e_y
	clc
	adc #$0800
	sta new_y
	lda e_y+2
	adc #0
	sta new_y+2
	lda e_x
	sta new_x
	lda e_x+2
	sta new_x+2
	jsr angle_to_player
	sta L_ai_balrog_shooting_010 + 0
						; angle += random(-PLAIN(16), PLAIN(16));
	lda #33
	jsr random_below
	clc
	adc #$FFF0
	clc
	adc L_ai_balrog_shooting_010 + 0
	and #255
	sta L_ai_balrog_shooting_010 + 0
						; Object *shot = CreateAt(PLACE_X, PLACE_Y + POS(0x800), OBJ_IGOR_SHOT);
	stz new_parent
	lda #1
	sta new_dir
	stz new_yspeed
	stz new_xspeed
	lda e_y
	clc
	adc #$0800
	lda e_y+2
	adc #0
	sta new_y+2
	ldy #256
	lda #TYPE_IGOR_SHOT
	jsr make_object
						; ThrowObjectAtAngle(shot, angle, SPEED(0x200));
	lda #512
	sta w_1
	lda L_ai_balrog_shooting_010 + 0
	jsr object_throw
						; SOUND(SND_EM_FIRE);
	lda #SOUND_ENERGY_SHOT
	jsr sound_new
						; if (o->timer2 == 0)
	lda e_timer2
	beq @shots_are_over
	jmp @b14
@shots_are_over:
						; o->state = 3;
	lda #3
	sta e_state
						; o->timer = 0;
	stz e_timer
	jmp @b14
@b71:
						; o->xinertia = 0;
	stz e_xspeed
	HOLD_BY_SPEED
	jmp @b73
@b10:
	tax
	beq @is_still_new
	jmp @b14
@is_still_new:
						; o->state = 1;
	inc a
	sta e_state
						; o->sprite = SPR_BALROG;
	lda #132
	pha
	THIS_HANDLE
	pla
	jsr object_sprite
	jmp @b7
@b57:
	sep #$20
	.a8
	lda e_y
	cmp p_y
	rep #$20
	.a16
	bcs @not_below_him
	jmp @b56
@not_below_him:
	jmp @b58
@b38:
						; o->state = 4;
	lda #4
	sta e_state
						; o->timer = 0;
	stz e_timer
						; o->xinertia = SPEED(DX / PLAIN(100));
	lda p_x
	sbc e_x
	sta L_ai_balrog_shooting_010 + 4
	lda p_x+2
	sbc e_x+2
	sta L_ai_balrog_shooting_010 + 4+2
	lda L_ai_balrog_shooting_010 + 4
	sta WIDE_RESULT_010
	lda L_ai_balrog_shooting_010 + 4+2
	sta WIDE_RESULT_010+2
	lda #100
	jsr wide_divide_010
	lda WIDE_RESULT_010
	sta e_xspeed
						; o->yinertia = -SPEED(0x600);
	lda #$FA00
	sta e_yspeed
	HOLD_BY_SPEED
						; o->frame = 3;
	lda #3
	sta e_frame
	stz e_pic
	jmp @b14
@b19:
						; o->state = 2;
	lda #2
	sta e_state
						; o->timer = 0;
	stz e_timer
						; o->timer2 = PLAIN(3); // shots
	inc a
	sta e_timer2
						; o->frame = 1;
	lda #1
	sta e_frame
	stz e_pic
	jmp @b14
@b78:
						; o->state = 1;
	lda #1
	sta e_state
						; o->timer = 0;
	stz e_timer
						; o->dir = (DX - o->xinertia > 0) ? RIGHT : LEFT; // he looks at the player from where he will be after this step
	lda p_x
	sbc e_x
	sta L_ai_balrog_shooting_010 + 8
	lda p_x+2
	sbc e_x+2
	sta L_ai_balrog_shooting_010 + 8+2
	stz L_ai_balrog_shooting_010 + 12
	jmp @b84
@b109:
	lda p_x
	sec
	sbc e_x
	sta L_ai_balrog_shooting_010 + 8
	lda p_x+2
	sbc e_x+2
	sta L_ai_balrog_shooting_010 + 8+2
	stz L_ai_balrog_shooting_010 + 12
	jmp @b84
.else

L_ai_balrog_shooting_010 = ENGINE_LOCALS_END + 0
	ROUTINE balrog_shooting
						; switch (o->state)
	lda e_state
	cmp #2
	beq @s9
	cmp #4
	bne @s6
						; if (o->blockl || o->blockr)
	bit e_touch
	bvs @s2
	lda e_touch
	and #1
	bne @s1
						; o->damage = (DY > POS(0x2000)) ? PLAIN(5) : 0;
	lda e_y+1
	sbc p_y+1
	cmp #$FFE0
	bmi @s3
@b55:
	beq @s4
@b58:
	lda #0
						; if (o->blockd)
	bit e_touch
	bmi @s5
@b107:
	sta e_damage
						; o->dir = (DX - o->xinertia > 0) ? RIGHT : LEFT; // he looks at the player from where he will be after this step
	lda p_x
	sec
	sbc e_x
	sta L_ai_balrog_shooting_010 + 8
	lda p_x+2
	sbc e_x+2
	sta L_ai_balrog_shooting_010 + 8+2
	lda e_xspeed
	sta L_ai_balrog_shooting_010 + 4
	bmi @b85
@b84:
	lda L_ai_balrog_shooting_010 + 8
	sec
	sbc L_ai_balrog_shooting_010 + 4
	sta L_ai_balrog_shooting_010 + 12
	lda L_ai_balrog_shooting_010 + 8+2
	sbc #0
	tay
	lda L_ai_balrog_shooting_010 + 12
	cmp #1
	tya
	sbc #0
	bpl @s7
	lda e_dir
	cmp #1
	bne @s8
@b100:
	lda e_xspeed
	bne @b101
@b102:
	jmp @leave
@s9:
	bra @b3
@s8:
	jmp @b96
@s7:
@s10:
	jmp @b89
@s6:
	jmp @b4
@s5:
	jmp @b66
@s4:
	jmp @b57
@s3:
	jmp @b56
@s1:
@s2:
	jmp @b45
@b85:
	lda L_ai_balrog_shooting_010 + 8
	sec
	sbc L_ai_balrog_shooting_010 + 4
	sta L_ai_balrog_shooting_010 + 12
	lda L_ai_balrog_shooting_010 + 8+2
	sbc #$FFFF
	tay
	lda L_ai_balrog_shooting_010 + 12
	cmp #1
	tya
	sbc #0
	bpl @s10
	lda e_dir
	cmp #1
	bne @s11
@b101:
	MOVE_X
	jmp @leave
@s11:
	bra @b121
@s12:
	jmp @b27
@b3:
						; if (++o->timer > TIME(16))
	unless_tick @b14
	lda e_timer
	inc a
	cmp #17
	bpl @s12
	sta e_timer
						; o->dir = (DX - o->xinertia > 0) ? RIGHT : LEFT; // he looks at the player from where he will be after this step
	lda p_x
	sec
	sbc e_x
	sta L_ai_balrog_shooting_010 + 8
	lda p_x+2
	sbc e_x+2
	sta L_ai_balrog_shooting_010 + 8+2
	lda e_xspeed
	sta L_ai_balrog_shooting_010 + 4
	bmi @b85
	jmp @b84
@b14:
	lda p_x
	sec
	sbc e_x
	sta L_ai_balrog_shooting_010 + 8
	lda p_x+2
	sbc e_x+2
	sta L_ai_balrog_shooting_010 + 8+2
	lda e_xspeed
	sta L_ai_balrog_shooting_010 + 4
	bmi @s13
	jmp @b84
@s13:
	jmp @b85
@b96:
	lda #1
	sta e_dir
	stz e_pic
	lda e_xspeed
	bne @moves_on_now
	jmp @b102
@moves_on_now:
	bra @b101
@s14:
	jmp @b6
@b4:
	cmp #1
	bne @s14
@b7:
						; if (++o->timer > TIME(12))
	unless_tick @b14
	lda e_timer
	inc a
	cmp #13
	bpl @s15
	sta e_timer
	bra @b14
@s15:
	jmp @b19
@b121:
	lda #1
	sta e_dir
	stz e_pic
	MOVE_X
@leave:
	FALL_HELD N010_ACCEL_20, N010_SPEED_5FF, hold_now_010
	NEXT_OBJECT
@s16:
	jmp @b10
@s17:
	jmp @b71
@s18:
	jmp @b109
@b6:
	cmp #3
	beq @b9
	cmp #5
	bne @s16
	lda e_xspeed
	bne @s17
@b73:
						; if (++o->timer > TIME(3))
	unless_tick @s18
	lda e_timer
	inc a
	cmp #4
	bpl @s19
	sta e_timer
						; o->dir = (DX - o->xinertia > 0) ? RIGHT : LEFT; // he looks at the player from where he will be after this step
	lda p_x
	sec
	sbc e_x
	sta L_ai_balrog_shooting_010 + 8
	lda p_x+2
	sbc e_x+2
	sta L_ai_balrog_shooting_010 + 8+2
	stz L_ai_balrog_shooting_010 + 4
	jmp @b84
@s19:
	jmp @b78
@b9:
						; if (++o->timer > TIME(3))
	unless_tick @s20
	lda e_timer
	inc a
	cmp #4
	bpl @s21
	sta e_timer
@s20:
	jmp @b14
@s21:
	jmp @b38
@b89:
	lda e_dir
	beq @s22
	stz e_dir
	stz e_pic
@s22:
	jmp @b100
@b56:
	lda #5
						; if (o->blockd)
	bit e_touch
	bmi @b66
	jmp @b107
@b66:
	ldx e_behind			; it is on the floor: HOLD_BY_SPEED, but no HOLD_DOWN for a speed down
	lda f:RECORDS + r_draw,x
	and #CHAIN_HANDLE
	ldy e_xspeed
	beq :+
	ora #CHAIN_CLOSER | HOLD_ACROSS
:	ldy e_yspeed
	bpl :+
	ora #CHAIN_CLOSER | HOLD_DOWN
:	sta f:RECORDS + r_draw,x
						; o->state = 5;
	lda #5
	sta e_state
						; o->timer = 0;
	stz e_timer
						; o->frame = 2;
	lda #2
	sta e_frame
	stz e_pic
						; quake(TIME(30)); // with its sound
	lda #30
	CALL_FAR camera_quake
	lda #SOUND_QUAKE
	jsr sound_new
						; o->damage = 0;
	stz e_damage
	jmp @b14
@b45:
	lda e_xspeed
	beq @b47
						; o->xinertia = 0;
	stz e_xspeed
	HOLD_BY_SPEED
@b47:
						; o->damage = (DY > POS(0x2000)) ? PLAIN(5) : 0;
	lda e_y+1
	sec
	sbc p_y+1
	cmp #$FFE0
	bmi @s23
	jmp @b55
@s23:
	jmp @b56
@b27:
						; o->timer2--;
	dec e_timer2
						; o->timer = 0;
	stz e_timer
						; uint8_t angle = GetAngle(PLACE_X, PLACE_Y + POS(0x800), player->x, player->y);
	lda e_y
	clc
	adc #$0800
	sta new_y
	lda e_y+2
	adc #0
	sta new_y+2
	lda e_x
	sta new_x
	lda e_x+2
	sta new_x+2
	jsr angle_to_player
	sta L_ai_balrog_shooting_010 + 0
						; angle += random(-PLAIN(16), PLAIN(16));
	lda #33
	jsr random_below
	clc
	adc #$FFF0
	clc
	adc L_ai_balrog_shooting_010 + 0
	and #255
	sta L_ai_balrog_shooting_010 + 0
						; Object *shot = CreateAt(PLACE_X, PLACE_Y + POS(0x800), OBJ_IGOR_SHOT);
	stz new_parent
	lda #1
	sta new_dir
	stz new_yspeed
	stz new_xspeed
	lda e_y
	clc
	adc #$0800
	lda e_y+2
	adc #0
	sta new_y+2
	ldy #256
	lda #TYPE_IGOR_SHOT
	jsr make_object
						; ThrowObjectAtAngle(shot, angle, SPEED(0x200));
	lda #427
	sta w_1
	lda L_ai_balrog_shooting_010 + 0
	jsr object_throw
						; SOUND(SND_EM_FIRE);
	lda #SOUND_ENERGY_SHOT
	jsr sound_new
						; if (o->timer2 == 0)
	lda e_timer2
	beq @shots_are_over
	jmp @b14
@shots_are_over:
						; o->state = 3;
	lda #3
	sta e_state
						; o->timer = 0;
	stz e_timer
	jmp @b14
@b71:
						; o->xinertia = 0;
	stz e_xspeed
	HOLD_BY_SPEED
	jmp @b73
@b10:
	tax
	beq @is_still_new
	jmp @b14
@is_still_new:
						; o->state = 1;
	inc a
	sta e_state
						; o->sprite = SPR_BALROG;
	lda #132
	pha
	THIS_HANDLE
	pla
	jsr object_sprite
	jmp @b7
@b57:
	sep #$20
	.a8
	lda e_y
	cmp p_y
	rep #$20
	.a16
	bcs @not_below_him
	jmp @b56
@not_below_him:
	jmp @b58
@b38:
						; o->state = 4;
	lda #4
	sta e_state
						; o->timer = 0;
	stz e_timer
						; o->xinertia = SPEED(DX / PLAIN(100));
	lda p_x
	sbc e_x
	sta L_ai_balrog_shooting_010 + 12
	lda p_x+2
	sbc e_x+2
	sta L_ai_balrog_shooting_010 + 12+2
	lda L_ai_balrog_shooting_010 + 12
	sta WIDE_RESULT_010
	lda L_ai_balrog_shooting_010 + 12+2
	sta WIDE_RESULT_010+2
	lda #100
	jsr wide_divide_010
	lda #5
	jsr wide_multiply_010
	lda #6
	jsr wide_divide_010
	lda WIDE_RESULT_010
	sta e_xspeed
						; o->yinertia = -SPEED(0x600);
	lda #$FB09
	sta e_yspeed
	HOLD_BY_SPEED
						; o->frame = 3;
	lda #3
	sta e_frame
	stz e_pic
	jmp @b14
@b19:
						; o->state = 2;
	lda #2
	sta e_state
						; o->timer = 0;
	stz e_timer
						; o->timer2 = PLAIN(3); // shots
	inc a
	sta e_timer2
						; o->frame = 1;
	lda #1
	sta e_frame
	stz e_pic
	jmp @b14
@b78:
						; o->state = 1;
	lda #1
	sta e_state
						; o->timer = 0;
	stz e_timer
						; o->dir = (DX - o->xinertia > 0) ? RIGHT : LEFT; // he looks at the player from where he will be after this step
	lda p_x
	sbc e_x
	sta L_ai_balrog_shooting_010 + 8
	lda p_x+2
	sbc e_x+2
	sta L_ai_balrog_shooting_010 + 8+2
	stz L_ai_balrog_shooting_010 + 4
	jmp @b84
@b109:
	lda p_x
	sec
	sbc e_x
	sta L_ai_balrog_shooting_010 + 8
	lda p_x+2
	sbc e_x+2
	sta L_ai_balrog_shooting_010 + 8+2
	stz L_ai_balrog_shooting_010 + 4
	jmp @b84
.endif
.assert ENGINE_LOCALS_END + 16 <= $33E0, error, "The variables of this routine"

; WIDE_RESULT_010 = WIDE_RESULT_010 / A, rounded towards 0. WIDE_RESULT_010 has 32 bits with a sign, A is 1 to $7FFF. Bit by bit: only for the few places that
; need it. Changes A, X, Y, WIDE_WORK_010.
wide_divide_010:
	sta WIDE_WORK_010
	ldy WIDE_RESULT_010+2
	bpl :+
	jsr negate_result_010
:	stz WIDE_WORK_010+2			; The remainder
	ldx #32
@bit:
	asl WIDE_RESULT_010
	rol WIDE_RESULT_010+2
	rol WIDE_WORK_010+2
	lda WIDE_WORK_010+2
	sec
	sbc WIDE_WORK_010
	bcc :+
	sta WIDE_WORK_010+2
	inc WIDE_RESULT_010
:	dex
	bne @bit
	tya
	bpl :+
	jsr negate_result_010
:	rts

; WIDE_RESULT_010 = -WIDE_RESULT_010, 32 bits. Changes A.
negate_result_010:
	lda #0
	sec
	sbc WIDE_RESULT_010
	sta WIDE_RESULT_010
	lda #0
	sbc WIDE_RESULT_010+2
	sta WIDE_RESULT_010+2
	rts

; WIDE_RESULT_010 = WIDE_RESULT_010 * A, the lower 32 bits of it. WIDE_RESULT_010 has 32 bits with a sign, A is 0 to $7FFF. Changes A, X, Y and the multiplier.
wide_multiply_010:
	sta FACTOR_1
	ldx WIDE_RESULT_010
	stx FACTOR_2
	tay
	lda WIDE_RESULT_010+2
	pha
	lda PRODUCT
	sta WIDE_RESULT_010
	lda PRODUCT+2
	cpx #0				; The unit took the low half as negative: add A once more
	bpl :+
	sty WIDE_RESULT_010+2
	clc
	adc WIDE_RESULT_010+2
:	sta WIDE_RESULT_010+2
	sty FACTOR_1
	pla
	sta FACTOR_2
	nop
	lda PRODUCT
	clc
	adc WIDE_RESULT_010+2
	sta WIDE_RESULT_010+2
	rts

; HOLD by the speeds, for the few steps in which the object begins to fall or has landed (FALL_HELD). Changes A, X, Y.
hold_now_010:
	HOLD_BY_SPEED
	rts
WIDE_WORK_010 = $33E0
WIDE_RESULT_010 = $33E8
