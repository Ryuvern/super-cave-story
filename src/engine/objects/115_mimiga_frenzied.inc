; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 115
; NAME mimiga_frenzied
; BANK 7
; BETWEEN x=frenzy_rest_x y=frenzy_rest_y
; Frenzied Mimiga (type 115): it waits until Quote is near or shoots it, then hops at him twice and leaps with its teeth. The original's 0x43DAE0.
; Where: the Balcony, three of them, and out of the fireplace of the hut in Grasstown.
; States: 0 new, 1 waits, 10 has seen him, 20 about to hop, 21 in the air, 30 comes out of the fireplace, 50 beaten, 51 falls, 52 lies. e_timer =
; steps since it saw him, e_timer2 = how many hops.
; Sounds: 30 hop, 102 leap, 23 landing, 51 beaten.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_people.inc"
.include "shared_between.inc"
OWN_FIELDS
OWN "frenzy_rest_x", 2
OWN "frenzy_rest_y", 2
.include "shared_draw.inc"
.if .not .definedmacro(jeq)
.macpack longbranch
.endif
FRENZY_FALL	= POS($40)
FRENZY_FALL_BEATEN = POS($20)
FRENZY_FASTEST	= POS($5FF)
FRENZY_HOPS	= POS($200)
FRENZY_LEAPS	= POS($400)
FRENZY_SEES	= POS($C000)
FRENZY_SEES_DOWN = POS($4000)
FRENZY_LOSES	= POS($12001)		; further than that it gives up
FRENZY_LOSES_DOWN = POS($6001)
FRENZY_WAITS	= TIME(20)
FRENZY_PICTURE	= TIME(2)

	ROUTINE mimiga_frenzied
	FLIES_BEGINS e_frenzy_rest_x, e_frenzy_rest_y
	lda e_state
	dec a
	jne	@other
@waits:	lda e_shaking
	jne	@sees
	WITHIN e_x, p_x, FRENZY_SEES, @stays
	lda e_y + 1
	sec
	sbc p_y + 1
	WITHIN_2 e_y, p_y, FRENZY_SEES_DOWN, FRENZY_SEES, @stays
	jmp @sees
@stays:	IF_RESTS @sinks
	jmp @finish
@sinks:	FALL_AND_HOLD FRENZY_FALL, FRENZY_FASTEST		; it waits without a speed across
	jmp @finish
@sees:	lda #10
	sta e_state
@falls:	FALLS_ON FRENZY_FALL, FRENZY_FASTEST, @finish
; Here A = the state less 1
@other:	bpl @busy
	stz e_xspeed
	HOLD 0
	inc e_state
	stz e_timer
	stz e_timer2
	jmp @waits
@busy:	cmp #21 - 1
	jne @ground
	lda e_touch			; in the air
	jpl	@falls
	stz e_animtimer
	stz e_damage
	lda #1
	sta e_frame
	PICTURE_CHANGED
	SOUND SOUND_LANDS
	WITHIN_ANY e_x, p_x, FRENZY_LOSES, FRENZY_LOSES, @loses
	WITHIN_ANY e_y, p_y, FRENZY_LOSES_DOWN, FRENZY_LOSES, @loses
	lda #20
	sta e_state
	jmp @falls
@loses:	stz e_state
@to_fall:
	jmp @falls
; State 20: it bends down for the next hop
@ground:
	cmp #20 - 1
	jne	@watches
	stz e_damage			; about to hop
	lda e_xspeed
	beq @bends
	stz e_xspeed			; it has just landed
	HOLD 0
@bends:
	lda e_animtimer
	inc a
	sta e_animtimer
	cmp #FRENZY_PICTURE + 1
	bcc @to_fall
	stz e_animtimer
	lda e_frame
	inc a
	sta e_frame
	PICTURE_CHANGED
	cmp #3
	bcc @to_fall
	FACE_PLAYER
	inc e_state
	lda #.loword(-POS($400))
	sta e_yspeed
	HOLD HOLD_ACROSS | HOLD_DOWN
	lda e_timer2
	inc a
	sta e_timer2
	cmp #3
	bcs @leaps
	AHEAD FRENZY_HOPS		; two hops, then the leap
	sta e_xspeed
	SOUND SOUND_ENEMY_JUMPS
	jmp @falls
@leaps:	stz e_timer2
	lda #4
	sta e_frame
	inc a
	sta e_damage
	AHEAD FRENZY_LEAPS
	sta e_xspeed
	SOUND SOUND_JAWS
	jmp @falls
; State 10: it looks at him for a while
@watches:
	cmp #10 - 1
	bne @beaten
	FACE_PLAYER			; it has seen him
	SHOWS_PICTURE 1
	lda e_timer
	inc a
	sta e_timer
	cmp #FRENZY_WAITS + 1
	bcc @to_fall_2
	stz e_timer
	lda #20
	sta e_state
@to_fall_2:
	jmp @falls
; Beaten: it falls and lies there. Any state without a line of its own only falls
@beaten:
	cmp #51 - 1
	beq @drops
	bcs @lies
	cmp #30 - 1
	jeq	@appears
	cmp #50 - 1
	bne @to_fall_2
	inc e_state
	lda #4
	sta e_frame
	PICTURE_CHANGED
	stz e_damage
	lda #.loword(-POS($200))
	sta e_yspeed
	BITS_OFF BIT_SHOOTABLE | BIT_SOFT
	HOLD_BY_SPEED
	SOUND SOUND_ENEMY_HURT
@drops:	lda e_touch
	bpl @lies
	inc e_state
	lda #5
	sta e_frame
	PICTURE_CHANGED
	stz e_xspeed
	SOUND SOUND_LANDS
@lies:	FALLS_ON FRENZY_FALL_BEATEN, FRENZY_FASTEST, @finish
@appears:
	NEW_HERE
	lda #12
	ldy #12
	ldx #8
	jsr smoke_thrown
	stz e_frame
	PICTURE_CHANGED
	stz e_state
	jmp @falls
@finish:	FLIES_ENDS e_frenzy_rest_x, e_frenzy_rest_y
