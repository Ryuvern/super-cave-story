; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 283
; NAME misery_frenzied
; BANK 4
; SHARED sue_hurt 4
; Misery beside the Undead Core (type 283), made by the script of the Black Space (room 68): she flies around him and makes critters (289), bats (290)
; and, once Sue (284) is beaten, missiles (301). The original's 0x45E950. States: 0 and 1 she changes, 10 and 11 she has changed, 20 and 21 she comes to
; rest, 30 and 31 she flies around, 40 and 41 she makes creatures, 42 she rests, 50 and 51 she throws missiles, 99 the script holds her, 100 to 102 she is
; beaten, falls and lies. With less than MISERY_LEAST of her life left, or when the Core is gone, she is beaten. e_timer = steps in this state.
; sue_hurt: Sue (284) has lost 50 of her life, and Misery answers with creatures. e_misery_count: her life when she set out (state 31), and
; which creature she makes (state 41). What she and Sue share, also their fall: shared_last_fight.inc.
MISERY_LEAST	= 400			; with less life than this she is beaten
MISERY_FASTEST	= SPEED($200)
MISERY_BOOSTER	= $20			; Quote has the Booster 2.0
MISERY_EDGE	= $4000 / 256		; 32 pixels: creatures come so far from the room's edge
OWN_FIELDS
OWN "misery_count", 2
	.include "shared_moves.inc"
	.include "shared_last_fight.inc"

; A new creature's place, new_x or new_y: up to `far` pixels from her, but 32 pixels or more from the edges of the room, whose size is `size`. The place's
; upper three bytes count, in half pixels. Changes A, X, Y, w_2, t_*
.macro MISERY_BESIDE pos, new, size, far
	.local @low, @high, @set
	ldx #.loword(-(far))
	ldy #far
	jsr random_between
	asl a
	clc
	adc pos + 1
	sta w_2
	lda pos
	and #$00FF
	sta new
	stz new + 2
	lda w_2
	bmi @low
	cmp #MISERY_EDGE
	bcc @low
	lda size
	sec
	sbc #MISERY_EDGE
	cmp w_2
	beq @high
	bcc @high
	lda w_2
	bra @set
@low:	lda #MISERY_EDGE
@high:	stz new
@set:	sta new + 1
.endmacro

	ROUTINE misery_frenzied
	lda e_state
	cmp #100
	jcs @over
	lda e_hp
	cmp #MISERY_LEAST
	jcc @beaten
	lda f:CORE_RECORD + r_type
	jeq @beaten
	lda e_state
	cmp #52
	bcs @held
	asl a
	tax
	jmp (.loword(@states),x)
@held:	cmp #99
	bne @flies
	; 99: the script holds her still
	stz e_xspeed
	stz e_yspeed
	SHOWS 9
	BITS_OFF BIT_SHOOTABLE
@flies:	FIGHT_MOVES

	; 10: she stays as she is now until the script goes on
@changed:
	lda #11
	sta e_state
	SHOWS 9
	jmp @flies

	; 0, 1: changing, until the script goes on
@first:	inc e_state
	lda e_y
	sec
	sbc #$1000
	sta e_y
	bcs :+
	dec e_y + 2
:	SOUND SOUND_TELEPORT
@changes:
	UNLESS_TICK_FAR @flies
	inc e_timer
	SHOWS_IN_TURN 9, 0
	jmp @flies

	; 20, 21: coming to rest
@rest_begins:
	lda #0
	sta sue_hurt
	sta sue_hurt + 2
	inc e_state
	stz e_timer
	stz e_animtimer
	SHOWS 0
@rests:	SLOWS e_xspeed
	SLOWS e_yspeed
	FACE_QUOTE DIR_LEFT
	UNLESS_TICK_FAR @flies
	SHOWS_ROUND TIME(20), 0, 1
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(100) + 1
	jcc @flies
	lda #30
	sta e_state
	jmp @flies

	; 30, 31: flying around the Core
@sets_out:
	inc e_state
	stz e_timer
	SHOWS 2
	lda e_hp
	sta e_misery_count
@circles:
	lda e_touch
	bpl :+
	lda #.loword(-MISERY_FASTEST)
	sta e_yspeed
:	lda f:CORE_RECORD + r_x
	cmp e_x
	lda f:CORE_RECORD + r_x + 2
	sbc e_x + 2
	bmi @to_left
	PUSH e_xspeed, ACCEL($20), MISERY_FASTEST
	bra @its_height
@to_left:
	PUSH e_xspeed, -ACCEL($20), MISERY_FASTEST
@its_height:
	lda p_y
	cmp e_y
	lda p_y + 2
	sbc e_y + 2
	bmi @rises
	PUSH e_yspeed, ACCEL($10), MISERY_FASTEST
	bra @turns_now
@rises:	PUSH e_yspeed, -ACCEL($10), MISERY_FASTEST
@turns_now:
	FACE_PLAYER
	UNLESS_TICK_FAR @flies
	SHOWS_ROUND TIME(1), 2, 3
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(150) + 1
	jcc @flies
	lda sue_hurt			; one of the two was hit
	bne @answers
	lda e_misery_count
	sec
	sbc #20
	cmp e_hp
	bmi @calm
	beq @calm
@answers:
	lda #0
	sta sue_hurt
	lda #40
	sta e_state
@calm:	lda e_timer
	cmp #TIME(250) + 1
	jcc @flies
	lda f:CORE_RECORD + r_frame	; Sue is beaten
	jeq @flies
	lda #50
	sta e_state
	jmp @flies

	; 40, 41: bats when he is high up, else critters
@loads:	lda p_y
	cmp #.loword($14000)
	lda p_y + 2
	sbc #.hiword($14000)
	bmi @bats_now
	lda #TYPE_MISERY_CRITTER
	bra @which_one
@bats_now:
	lda #TYPE_MISERY_BAT
@which_one:
	sta e_misery_count
	jsr @stops
@makes:	UNLESS_TICK_FAR @flies
	inc e_timer
	SHOWS_IN_TURN 4, 5
	lda e_timer
	ldx #6
	jsr divide
	dey
	jne @spent
	lda e_misery_count
	cmp #TYPE_MISERY_BAT
	jeq @bats
	MISERY_BESIDE e_x, new_x, map_right, 64
	MISERY_BESIDE e_y, new_y, map_bottom, 32
	jmp @sends
@bats:	MISERY_BESIDE e_x, new_x, map_right, 32
	MISERY_BESIDE e_y, new_y, map_bottom, 64
@sends:	NEW_PLAIN
	lda e_misery_count
	ldy #LATE_PLACES
	jsr create_object
	SOUND SOUND_ENERGY_SHOT
@spent:	lda e_timer
	cmp #TIME(50) + 1
	jcc @flies
	lda #42
	sta e_state
	stz e_timer
	FACE_PLAYER
	jmp @flies
	; @stops: she stands still, looks at him and loads, in the next state (41 or 51). Changes A, X, Y, t_*, e_timer
@stops:	inc e_state
	stz e_timer
	stz e_xspeed
	stz e_yspeed
	FACE_PLAYER
	SOUND SOUND_GUN_CHARGES
	rts

	; 42: a rest, then off again, backwards
@breathes:
	SHOWS 6
	UNLESS_TICK_FAR @flies
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(50) + 1
	jcc @flies
	lda #30
	sta e_state
	lda #.loword(-MISERY_FASTEST)
	sta e_yspeed
	ldx e_dir
	cpx #DIR_LEFT
	bne :+
	lda #MISERY_FASTEST
:	sta e_xspeed
	jmp @flies

	; 50, 51: missiles, six against a player with the Booster 2.0, else three
@aims:	jsr @stops
@fires:	UNLESS_TICK_FAR @flies
	inc e_timer
	SHOWS_IN_TURN 4, 5
	ldx #24
	lda p_equipment
	and #MISERY_BOOSTER
	beq :+
	ldx #10
:	lda e_timer
	jsr divide
	dey
	jne @spent
	NEW_HERE
	NEW_PLAIN
	lda e_timer
	ldx #6
	jsr divide
	and #3
	asl a
	tax
	lda e_dir
	cmp #DIR_LEFT
	bne @behind_left
	lda f:@to_left_ways,x
	sta new_dir
	lda e_x
	clc
	adc #$1400
	sta new_x
	bcc @missile
	inc new_x + 2
	bra @missile
@behind_left:
	lda f:@to_right_ways,x
	sta new_dir
	lda e_x
	sec
	sbc #$1400
	sta new_x
	bcs @missile
	dec new_x + 2
@missile:
	MAKE TYPE_MISERY_MISSILE
	SOUND SOUND_ENERGY_SHOT
	jmp @spent

	; 100 and more: beaten
@over:	beq @beaten
	cmp #101
	beq @falls
@lies:	jmp @flies
@beaten:
	FIGHT_BEATEN
	lda #8
	sta t_1
	sta t_3
	lda #12
	sta t_2
	sta t_4
	THIS_HANDLE
	jsr object_hit_box
@falls:	FIGHT_FALLS 12, @flies

@to_left_ways:				; angles, 256 = once around. They leave behind her back
	.word 216, 236, 20, 40
@to_right_ways:
	.word 88, 108, 148, 168
; The way of each state from 0 to 51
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
	.word .loword(@sets_out), .loword(@circles)
	.repeat 8
	.word .loword(@flies)
	.endrepeat
	.word .loword(@loads), .loword(@makes), .loword(@breathes)
	.repeat 7
	.word .loword(@flies)
	.endrepeat
	.word .loword(@aims), .loword(@fires)
