; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 192
; NAME motorbike
; BANK 7
; SPRITES 184 185
; Motorbike in Grasstown (type 192, room 6): it stands there; Kazuma and Booster get on, start it, roll back, race off to the right and fly by to
; the left. The original's 0x44DA00. States, some of them given by the script: 0 and 1 it stands, 10 both sit down on it, 20 and 21 it trembles, 30
; and 31 it rolls back and races, 40 and 41 it flies by. e_xmark, e_ymark = where it stood; e_timer = steps in the states 21 and 31, and two for each
; step in 41.
; Sounds: 44 off it goes, 34 engine.
.if .not .definedmacro(jeq)
.macpack longbranch
.endif
MOTORBIKE_MOUNTED = 185			; sprite
BIKE_BACK	= LAUNCH_800_20		; how far it rolls back hangs on both
BIKE_PULL	= ACCEL($20)
BIKE_FLIES	= SPEED($1000)
BIKE_TREMBLES	= TIME(30)
BIKE_TURNS	= TIME(10)
BIKE_RACES	= TIME(200)
BIKE_PASSES	= TIME(1200)
BIKE_PUFF	= POS($1400)

	ROUTINE motorbike
	lda e_state
	cmp #20
	bcs @runs
	cmp #1
	beq @end			; it stands there
	cmp #0
	bne @mounts
	inc e_state
@end:	NEXT_OBJECT
@mounts:
	cmp #10
	bne @end
	inc e_state
	lda e_y				; its picture is higher
	sec
	sbc #POS($A00)
	sta e_y
	bcs :+
	dec e_y + 2
:	SPRITE MOTORBIKE_MOUNTED
	NEXT_OBJECT
@runs:	bne @trembles
	inc e_state
	lda #1
	sta e_timer
	lda e_x
	sta e_xmark
	lda e_x + 2
	sta e_xmark + 2
	lda e_y
	sta e_ymark
	lda e_y + 2
	sta e_ymark + 2
	bra @shakes
; State 21: it trembles around its place, until it leaves by itself
@trembles:
	cmp #21
	bne @leaves
@shakes:
	unless_tick @end
	jsr @beside
	clc
	adc e_xmark
	sta e_x
	txa
	adc e_xmark + 2
	sta e_x + 2
	jsr @shakes_y
	inc e_timer
	lda e_timer
	cmp #BIKE_TREMBLES + 1
	bcc :+
	lda #30
	sta e_state
:	jmp @puffs
; State 30 and 31: first back to the left, slower and slower, then to the right
@leaves:
	cmp #31
	beq @rolls
	cmp #30
	jne	@passes
	inc e_state
	lda #1
	sta e_timer
	lda #.loword(-BIKE_BACK)
	sta e_xspeed
	lda e_xmark
	sta e_x
	lda e_xmark + 2
	sta e_x + 2
	lda e_ymark
	sta e_y
	lda e_ymark + 2
	sta e_y + 2
	HOLD HOLD_ACROSS
	SOUND SOUND_BLAST
@rolls:	lda e_xspeed
	clc
	adc #BIKE_PULL
	sta e_xspeed
	MOVE_BY_A e_x
	unless_tick @gone
	jsr @shakes_y
	inc e_timer
	lda e_timer
	cmp #BIKE_TURNS + 1
	jcc	@puffs
	ldx e_dir
	beq :+
	stz e_dir			; DIR_RIGHT
	PICTURE_CHANGED
:	cmp #BIKE_RACES + 1
	jcc	@puffs
	lda #40
	sta e_state
	jmp	@puffs
@gone:	NEXT_OBJECT
; State 40 and 41: higher up, to the left, until it is gone
@passes:
	cmp #41
	beq @flies
	bcs @puffs_at_tick		; no state of its own
	cmp #40
	bne @puffs_at_tick
	inc e_state
	lda #2
	sta e_timer
	dec a
	sta e_dir			; DIR_LEFT
	PICTURE_CHANGED
	lda e_y
	sec
	sbc #POS($6000)
	sta e_y
	bcs :+
	dec e_y + 2
:	lda #.loword(-BIKE_FLIES)
	sta e_xspeed
	HOLD HOLD_ACROSS
@flies:	MOVE_X
	unless_tick @gone
	lda e_timer
	inc a
	inc a
	sta e_timer
	cmp #BIKE_PASSES + 1
	bcc @puffs
	OBJECT_ENDS
@puffs_at_tick:
	unless_tick @still
; The engine: a sound and a puff behind it
@puffs:	lda e_timer			; every fourth count
	and #3
	jne	@gone
	SOUND SOUND_FIREBALL
	lda e_dir
	dec a
	bne @to_right
	NEW_BESIDE BIKE_PUFF, BIKE_PUFF
	ldx #2
	bra @puff
@still:	NEXT_OBJECT
@to_right:
	NEW_BESIDE -BIKE_PUFF, BIKE_PUFF
	ldx #0
@puff:	lda #EFFECT_SMOKE
	CALL_NEAR effect_new
	NEXT_OBJECT
; @shakes_y: e_y is up to a pixel above or below where it stood. Changes A, X, Y, t_1, t_3
@shakes_y:
	jsr @beside
	clc
	adc e_ymark
	sta e_y
	txa
	adc e_ymark + 2
	sta e_y + 2
	rts
; @beside: X:A = random(-1, 1) pixel, as a distance of 4 bytes. Changes Y, t_1, t_3
@beside:
	lda #3
	jsr random_below
	ldx #0
	dec a
	bpl :+
	dex
:	xba
	and #$FF00
	asl a
	rts
