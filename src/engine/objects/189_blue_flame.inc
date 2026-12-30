; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 189
; NAME blue_flame
; BANK 1
; 189 (NXEngine has no name for it): a small blue flame that stands for 256 steps and then flies at the player. Nothing in the game makes
; it; the original has this type, so it has a routine here too.
N189_ACCEL_8 = ACCEL($8)
N189_SPEED_400 = SPEED($400)
N189_SPEED_40 = SPEED($40)

; The original's 0x44D3A0. States: 0 its first step, 1 it stands for 256 steps, 10 it flies, pulled towards the player across and up or down.
; In state 1 it has a speed already, and stands because each step first takes from its x what that speed then adds. The indented comments in the
; form of a program in C say what the stretch below each of them does.
; L_ai_flame_189 = its variables for this step: + 0 its speed across, + 4 how far the player is, + 8 the speed again.
L_ai_flame_189 = ENGINE_LOCALS_END + 0
	ROUTINE blue_flame
						; switch (o->state)
	lda e_state
	cmp #1
	beq :+
	jmp @b2
:
						; o->x -= o->xinertia;
	lda e_xspeed
	tay
	sta L_ai_flame_189 + 0
	bmi :+
	jmp @b16
:
	lda e_x
	sbc L_ai_flame_189 + 0
	sta e_x
	lda e_x+2
	sbc #$FFFF
	sta e_x+2
						; if (++o->timer > TIME(256))
.if STEPS <> 50
	lda step50
	bne :+
	jmp @b153
:
.endif
	lda e_timer
	inc a
	sta e_timer
	cmp #257
	bpl @s6
						; o->dir = (DX - o->xinertia < 0) ? LEFT : RIGHT; // it looks at the player from where it will be after this step
	lda p_x
	sec
	sbc e_x
	sta L_ai_flame_189 + 4
	lda p_x+2
	sbc e_x+2
	sta L_ai_flame_189 + 4+2
	tya
	sta L_ai_flame_189 + 8
@b96:
	lda L_ai_flame_189 + 4
	sec
	sbc L_ai_flame_189 + 8
	lda L_ai_flame_189 + 4+2
	sbc #$FFFF
	sec
	sbc #0
	bmi @s1
@b101:
	lda e_dir
	bne @s2
@b105:
						; if (++o->animtimer > TIME(2))
	unless_tick @s3
	lda e_animtimer
	inc a
	cmp #3
	bpl @s4
@b127:
	sta e_animtimer
						; if (o->frame > 2)
	lda e_frame
	cmp #3
	bpl @s5
@b123:
	MOVE_X
	lda e_yspeed
	bne @s7
	NEXT_OBJECT
@s7:
	jmp @b124
@s6:
@s9:
	jmp @b23
@s5:
	jmp @b119
@s4:
	jmp @b113
@s3:
@s11:
	jmp @b112
@s2:
	bra @b107
@s1:
	bra @b100
@s8:
	jmp @b152
@b16:
	lda e_x
	sbc L_ai_flame_189 + 0
	sta e_x
	lda e_x+2
	sbc #0
	sta e_x+2
						; if (++o->timer > TIME(256))
	unless_tick @s8
	lda e_timer
	inc a
	sta e_timer
	cmp #257
	bpl @s9
						; o->dir = (DX - o->xinertia < 0) ? LEFT : RIGHT; // it looks at the player from where it will be after this step
	lda p_x
	sec
	sbc e_x
	sta L_ai_flame_189 + 4
	lda p_x+2
	sbc e_x+2
	sta L_ai_flame_189 + 4+2
	tya
	sta L_ai_flame_189 + 8
@b95:
	lda L_ai_flame_189 + 4
	sec
	sbc L_ai_flame_189 + 8
	lda L_ai_flame_189 + 4+2
	sbc #0
	sec
	sbc #0
	bmi :+
	jmp @b101
:
@b100:
	lda e_dir
	cmp #1
	beq @s10
	lda #1
	sta e_dir
	stz e_pic
@s10:
	jmp @b105
@b107:
	stz e_dir
	stz e_pic
						; if (++o->animtimer > TIME(2))
	unless_tick @s11
	lda e_animtimer
	inc a
	cmp #3
	bpl :+
	jmp @b127
:
						; o->animtimer = 0;
	stz e_animtimer
						; o->frame++;
	lda e_frame
	inc a
						; if (o->frame > 2)
	cmp #3
	bpl @s12
	sta e_frame
	jmp @b123
@s12:
	jmp @b119
@b124:
	MOVE_Y
	NEXT_OBJECT
@s13:
	jmp @b4
@s14:
@s15:
	jmp @b30
; Not state 1: here 10, at @b4 the others
@b2:
	cmp #10
	bne @s13
	lda e_xspeed
	beq @s14
	lda e_yspeed
	beq @s15
						; o->xinertia += (DX < 0) ? -ACCEL(8) : ACCEL(8);
	lda p_x+1
	cmp e_x+1
	bpl @b58
@b59:
	lda #.loword(-N189_ACCEL_8)
@b66:
	clc
	adc e_xspeed
	tay
	sta e_xspeed
						; o->yinertia += (DY < 0) ? -ACCEL(8) : ACCEL(8);
	lda p_y+1
	cmp e_y+1
	bpl @b69
@b70:
	lda #.loword(-N189_ACCEL_8)
	clc
	adc e_yspeed
	sta e_yspeed
@b135:
						; LIMITX(SPEED(0x400));
	tya
	cmp #N189_SPEED_400 + 1
	bpl @s16
@b82:
	cmp #.loword(-N189_SPEED_400)
	bmi @s17
@b85:
						; LIMITY(SPEED(0x400));
	lda e_yspeed
	cmp #N189_SPEED_400 + 1
	bpl @s18
	cmp #.loword(-N189_SPEED_400)
	bmi @s19
@b8:
						; o->dir = (DX - o->xinertia < 0) ? LEFT : RIGHT; // it looks at the player from where it will be after this step
	lda p_x
	sec
	sbc e_x
	sta L_ai_flame_189 + 4
	lda p_x+2
	sbc e_x+2
	sta L_ai_flame_189 + 4+2
	lda e_xspeed
	sta L_ai_flame_189 + 8
	bpl :+
	jmp @b96
:
	jmp @b95
@s19:
	jmp @b90
@s18:
	jmp @b87
@s17:
	jmp @b84
@s16:
	jmp @b81
@b119:
	stz e_frame
	stz e_pic
	jmp @b123
@s20:
	jmp @b60
@b58:
	beq @s20
@b61:
	lda #N189_ACCEL_8
	bra @b66
@s21:
	jmp @b71
@b69:
	beq @s21
@b72:
	lda #N189_ACCEL_8
	clc
	adc e_yspeed
	sta e_yspeed
	bra @b135
@b113:
						; o->animtimer = 0;
	stz e_animtimer
						; o->frame++;
	lda e_frame
	inc a
						; if (o->frame > 2)
	cmp #3
	bpl @b119
	sta e_frame
	stz e_pic
	jmp @b123
@b112:
	lda e_frame
	cmp #3
	bpl :+
	jmp @b123
:
	bra @b119
@b153:
						; o->dir = (DX - o->xinertia < 0) ? LEFT : RIGHT; // it looks at the player from where it will be after this step
	lda p_x
	sec
	sbc e_x
	sta L_ai_flame_189 + 4
	lda p_x+2
	sbc e_x+2
	sta L_ai_flame_189 + 4+2
	tya
	sta L_ai_flame_189 + 8
	jmp @b96
@b152:
	lda p_x
	sec
	sbc e_x
	sta L_ai_flame_189 + 4
	lda p_x+2
	sbc e_x+2
	sta L_ai_flame_189 + 4+2
	tya
	sta L_ai_flame_189 + 8
	jmp @b95
@s22:
	jmp @b11
; State 0, or none that it knows
@b4:
	tax
	beq :+
	jmp @b8
:
						; o->state = 1;
	inc a
	sta e_state
	lda e_xspeed
	bne @s22
						; o->xinertia = -SPEED(0x40);
	lda #.loword(-N189_SPEED_40)
	sta e_xspeed
	HOLD_BY_SPEED
						; o->x -= o->xinertia;
@b17:
	lda e_x
	sec
	sbc #.loword(-N189_SPEED_40)
	sta e_x
	lda e_x+2
	sbc #$FFFF
	sta e_x+2
						; if (++o->timer > TIME(256))
	unless_tick @s23
	lda e_timer
	inc a
	sta e_timer
	cmp #257
	bpl @s24
						; o->dir = (DX - o->xinertia < 0) ? LEFT : RIGHT; // it looks at the player from where it will be after this step
	lda p_x
	sec
	sbc e_x
	sta L_ai_flame_189 + 4
	lda p_x+2
	sbc e_x+2
	sta L_ai_flame_189 + 4+2
	lda #.loword(-N189_SPEED_40)
	sta L_ai_flame_189 + 8
	jmp @b96
@s24:
	bra @b23
@s23:
	jmp @b150
@s25:
	jmp @b36
@b30:
						; o->xinertia += (DX < 0) ? -ACCEL(8) : ACCEL(8);
	lda p_x+1
	cmp e_x+1
	bmi @b35
	beq @s25
@b37:
	lda #N189_ACCEL_8
@b42:
	clc
	adc e_xspeed
	sta e_xspeed
						; o->yinertia += (DY < 0) ? -ACCEL(8) : ACCEL(8);
	lda p_y+1
	cmp e_y+1
	bpl @b45
@b46:
	lda #.loword(-N189_ACCEL_8)
@b53:
	clc
	adc e_yspeed
	sta e_yspeed
	HOLD_BY_SPEED
						; LIMITX(SPEED(0x400));
	lda e_xspeed
	cmp #N189_SPEED_400 + 1
	bpl :+
	jmp @b82
:
@b81:
	lda #N189_SPEED_400
	sta e_xspeed
	jmp @b85
@b84:
	lda #.loword(-N189_SPEED_400)
	sta e_xspeed
	jmp @b85
@b23:
						; o->state = 10;
	lda #10
	sta e_state
	jmp @b8
@b87:
						; LIMITY(SPEED(0x400));
	lda #N189_SPEED_400
	sta e_yspeed
	jmp @b8
@b45:
	beq @b47
@b48:
	lda #N189_ACCEL_8
	bra @b53
@b35:
	lda #.loword(-N189_ACCEL_8)
	bra @b42
@b60:
	sep #$20
	.a8
	lda p_x
	cmp e_x
	rep #$20
	.a16
	bcs :+
	jmp @b59
:
	jmp @b61
@b71:
	sep #$20
	.a8
	lda p_y
	cmp e_y
	rep #$20
	.a16
	bcs :+
	jmp @b70
:
	jmp @b72
@b90:
	lda #.loword(-N189_SPEED_400)
	sta e_yspeed
	jmp @b8
@b11:
						; o->xinertia = -SPEED(0x40);
	lda #.loword(-N189_SPEED_40)
	sta e_xspeed
						; o->x -= o->xinertia;
	jmp @b17
@b36:
	sep #$20
	.a8
	lda p_x
	cmp e_x
	rep #$20
	.a16
	bcc @b35
	jmp @b37
@b150:
						; o->dir = (DX - o->xinertia < 0) ? LEFT : RIGHT; // it looks at the player from where it will be after this step
	lda p_x
	sec
	sbc e_x
	sta L_ai_flame_189 + 4
	lda p_x+2
	sbc e_x+2
	sta L_ai_flame_189 + 4+2
	lda #.loword(-N189_SPEED_40)
	sta L_ai_flame_189 + 8
	jmp @b96
@b47:
	sep #$20
	.a8
	lda p_y
	cmp e_y
	rep #$20
	.a16
	bcs :+
	jmp @b46
:
	bra @b48
.assert ENGINE_LOCALS_END + 12 <= $33E0, error, "The variables of the blue flame's step do not fit"
