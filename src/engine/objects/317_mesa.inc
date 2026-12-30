; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 317
; NAME mesa
; BANK 7
; SPRITES 443
; Mesa (type 317), a stone thrower in Sacred Ground B3 (room 82): it stands, takes a block (319) when Quote has been near for a second, and throws it. The
; original's 0x466790.
; States: 0 new, 1 and 2 stands, 10 and 11 holds a block, 12 has thrown it. e_timer = steps in 11 and 12, e_animtimer = steps with this picture.
; Hit for 64 it is a beaten mesa (318) from the next step on. e_timer2 = steps with him near, also when he goes away in between.
MESA_FALL	= ACCEL($55)
MESA_FASTEST	= SPEED($5FF)
MESA_HIGHER	= POS($1000)		; the map holds it 8 pixels too low
MESA_BREATHES	= TIME(40)
MESA_WAITS	= TIME(50)		; also: so long it holds the block
MESA_RESTS	= TIME(20)
MESA_SEES_X	= POS($28000)
MESA_SEES_Y	= POS($14000)
MESA_BEATEN	= 936

.include "shared_turns.inc"

	ROUTINE mesa
	lda e_state
	cmp #2
	beq @on_30
	jmp @to_busy
@to_ends_1:
	jmp @ends
@on_30:
@waits:	FACE_PLAYER
	unless_tick @to_ends_1		; all else here counts
	lda e_animtimer			; two pictures, 41 steps each
	inc a
	cmp #MESA_BREATHES + 1
	bcc @breath_shown
	lda e_frame
	eor #1
	sta e_frame
	PICTURE_CHANGED
	lda #0
@breath_shown:
	sta e_animtimer
	WITHIN e_x, p_x, MESA_SEES_X, @ends
	WITHIN e_y, p_y, MESA_SEES_Y, @ends
	lda e_timer2
	inc a
	sta e_timer2
	cmp #MESA_WAITS + 1
	bcc @ends
	lda #10
	sta e_state
; The end of every step: is it beaten? It falls, unless it rests on its floor
@ends:	lda e_hp
	cmp #MESA_BEATEN + 1
	bmi @to_beaten_1
	IF_RESTS @to_moves
	NEXT_OBJECT
@to_beaten_1:
	jmp @beaten
@to_moves:
	jmp @moves
@to_busy:
	jmp @busy
@moves:	FALL MESA_FALL, MESA_FASTEST
	lda e_xspeed
	beq :+
	MOVE_BY_A e_x
:	NEXT_OBJECT
@beaten:
	TURNS_INTO TYPE_BEATEN_MESA
	stz e_state
	jmp @moves

; Not state 2, and the comparison's flags: carry set for all above 2
@busy:	bcs @throws
	dec a
	beq @stands
	lda e_y				; its first step
	sec
	sbc #MESA_HIGHER
	sta e_y
	bcs @stands
	dec e_y + 2
@stands:
	stz e_xspeed
	stz e_timer2
	lda #2
	sta e_state
	lda e_frame
	beq @to_waits
	stz e_frame
	PICTURE_CHANGED
	jmp @waits
@to_waits:
	jmp @waits
@to_ends:
	jmp @ends

; 10: it takes a block into its hand
@throws:
	cmp #11
	beq @holds
	bcs @has_thrown
	cmp #10
	bne @to_ends
	inc a
	sta e_state
	stz e_timer
	lda #2
	sta e_frame
	PICTURE_CHANGED
	NEW_HERE
	stz new_xspeed
	stz new_yspeed
	lda #DIR_LEFT
	sta new_dir
	THIS_HANDLE
	stx new_parent
	MAKE TYPE_MESA_BLOCK
@holds:	unless_tick @on
	lda e_timer
	inc a
	sta e_timer
	cmp #MESA_WAITS + 1
	bcc @on
	stz e_timer
	lda #12
	sta e_state
	lda #3				; the block sees it and flies off
	sta e_frame
	PICTURE_CHANGED
	SOUND SOUND_ENERGY_SHOT
	bra @on
@has_thrown:
	cmp #12
	bne @on
	unless_tick @on
	lda e_timer
	inc a
	sta e_timer
	cmp #MESA_RESTS + 1
	bcc @on
	lda #1
	sta e_state
@on:	jmp @ends
