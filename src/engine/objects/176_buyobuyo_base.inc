; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 176
; NAME buyobuyo_base
; BANK 3
; SPRITES 302 303
; Base of the Buyobuyos (type 176), on the floor or, when it looks right, on the ceiling: when Quote has been near on its open side for 11 steps it
; spits a jelly (177), three times, and then rests for 90 steps. The original's 0x44A7D0. Where: Labyrinth M.
; States: 0 new, and behind each jelly, 1 watches, 2 spits, 10 is beaten. It begins with 1000 life; below 940 it is beaten and stays there, flat and
; harmless. e_timer = steps before the jelly comes, e_timer2 = steps in which he was near, below 0: it rests.
.include "shared_curly.inc"
OWN_FIELDS
OWN "buyo_base_spat", 2			; jellies since the last rest
BUYO_BASE_LIFE	= 940
BUYO_BASE_SEES_X = POS($14000)
BUYO_BASE_OPEN	= POS($14000)		; how far it sees on its open side, and on the other one
BUYO_BASE_BEHIND = POS($2000)
BUYO_BASE_WAITS	= TIME(10)
BUYO_BASE_PICTURE = TIME(4)
BUYO_BASE_JELLIES = 3
BUYO_BASE_RESTS	= TIME(90)
BUYO_BASE_MOUTH	= POS($1000)
BUYO_BASE_EXP	= 9

	ROUTINE buyobuyo_base
	lda e_state
	dec a
	bne @to_busy
	lda e_hp
	cmp #BUYO_BASE_LIFE
	bmi @to_flat
@watches:
	unless_tick @far
	WITHIN e_x, p_x, BUYO_BASE_SEES_X, @far
	lda e_dir
	cmp #DIR_LEFT
	bne @hangs
	lda e_y + 1
	sec
	sbc p_y + 1
	WITHIN_2 e_y, p_y, BUYO_BASE_BEHIND, BUYO_BASE_OPEN, @far
	bra @counts
@far:	NEXT_OBJECT
@to_busy:
	jmp @busy
@to_flat:
	jmp @flat
@hangs:	lda e_y + 1
	sec
	sbc p_y + 1
	WITHIN_2 e_y, p_y, BUYO_BASE_OPEN, BUYO_BASE_BEHIND, @end
@counts:
	lda e_timer2
	inc a
	sta e_timer2
	bmi @end
	cmp #BUYO_BASE_WAITS + 1
	bcc @end
	inc e_state
	stz e_timer
@end:	NEXT_OBJECT

; Here A = the state less 1
@busy:	cmp #2				; state 3 and above: beaten
	bcc :+
	inc a
	bne @end
:	tax
	lda e_hp
	cmp #BUYO_BASE_LIFE
	bmi @beaten
	txa
	bne @spits
	inc e_state			; state 0, also after each jelly. A flat one never comes back here
	stz e_animtimer
	lda e_dir
	cmp #DIR_LEFT
	beq :+
	SPRITE 303
:	jmp @watches
@beaten:
	jmp @flat
@spits:	unless_tick @done
	lda e_animtimer
	inc a
	cmp #BUYO_BASE_PICTURE
	bcc :+
	lda e_frame
	eor #1
	sta e_frame
	PICTURE_CHANGED
	lda #0
:	sta e_animtimer
	lda e_timer
	inc a
	sta e_timer
	cmp #BUYO_BASE_WAITS + 1
	bcs @jelly
@done:	NEXT_OBJECT
@jelly:	ldx #.loword(-BUYO_BASE_WAITS)
	lda e_buyo_base_spat
	inc a
	cmp #BUYO_BASE_JELLIES
	bcc :+
	ldx #.loword(-BUYO_BASE_RESTS)
	lda #0
:	sta e_buyo_base_spat
	stx e_timer2
	NEW_PLAIN
	lda e_dir
	cmp #DIR_LEFT
	bne :+
	NEW_BESIDE 0, -BUYO_BASE_MOUTH
	bra @makes
:	stz new_dir			; DIR_RIGHT: down from the ceiling
	NEW_BESIDE 0, BUYO_BASE_MOUTH
@makes:	MAKE TYPE_BUYOBUYO
	SOUND SOUND_ENERGY_SHOT
	stz e_state
	lda e_frame
	beq :+
	stz e_frame
	PICTURE_CHANGED
:	CURLY_AIMS_HERE curly_time, curly_x, curly_y
	NEXT_OBJECT

@flat:	SOUND SOUND_BIG_CRASH		; as object_dies, but it stays
	NEW_HERE
	lda #16
	ldx #12
	CALL_NEAR smoke_right
	NEW_HERE
	lda #BUYO_BASE_EXP
	CALL_NEAR drop_reward
	lda e_flag
	FLAG_SET_A
	lda e_damage_shown		; the damage rises at once, and once more behind the shaking, as in the original
	beq :+
	pha
	THIS_HANDLE
	pla
	CALL_NEAR number_new
:	lda #10
	sta e_state
	lda #2
	sta e_frame
	PICTURE_CHANGED
	BITS_OFF BIT_SHOOTABLE
	stz e_damage
	NEXT_OBJECT
