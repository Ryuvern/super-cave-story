; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Words of Igor in his forms (83 in scenes, 88 the fight, 89 beaten, 268 on the balcony); the red demon (276) uses some of them, too. He spits
; type 11.
.include "shared_walk.inc"
.if .not .definedmacro(IGOR_SPITS)
.if .not .definedmacro(jeq)
.macpack longbranch
.endif

; PICTURES: pictures of a walk: the next one every wait + 1 steps, from first to last. Behind unless_tick; goes on behind itself. Changes A, X
.macro PICTURES wait, first, last
	.local @next, @on
	lda e_animtimer
	inc a
	cmp #TIME(wait) + 1
	bcs @next
	sta e_animtimer
	bra @on
@next:	stz e_animtimer
	lda e_frame
	inc a
	cmp #(last) + 1
	bcc :+
	lda #first
:	sta e_frame
	PICTURE_IS_A
@on:
.endmacro

; PICTURE: he shows this one from now on
; Changes: A.
.macro PICTURE number
	lda #number
	sta e_frame
	PICTURE_CHANGED
.endmacro

; AHEAD_AT: his speed across, to the side that he looks to. Changes A
.macro AHEAD_AT speed
	.local @left, @set
	lda e_dir
	cmp #DIR_LEFT
	beq @left
	lda #speed
	bra @set
@left:	lda #.loword(-(speed))
@set:	sta e_xspeed
.endmacro

; GOES_LEFT, GOES_RIGHT: the two sides of a step ahead with that speed, which a wall may have taken away: for the left and for the right one
; Changes: A.
.macro GOES_LEFT speed
	.local @done
	lda #.loword(-(speed))
	sta e_xspeed
	clc
	adc e_x
	sta e_x
	bcs @done
	dec e_x + 2
@done:
.endmacro
.macro GOES_RIGHT speed
	.local @done
	lda #speed
	sta e_xspeed
	clc
	adc e_x
	sta e_x
	bcc @done
	inc e_x + 2
@done:
.endmacro

; TURNS_TO_PLAYER: he turns to Quote, or away from him: `left` = the direction when Quote is on his left, `right` = the other one
; Changes: A.
.macro TURNS_TO_PLAYER left, right
	.local @left, @set
	lda p_x
	cmp e_x
	lda p_x + 2
	sbc e_x + 2
	bmi @left
	lda #right
	bra @set
@left:	lda #left
@set:	sta e_dir
	PICTURE_CHANGED
.endmacro

; IS_BELOW: goes on only while a - b < distance (a multiple of 256), both places; otherwise to `no`. 15 cycles
; Changes: A.
.macro IS_BELOW a_place, b_place, distance, no
	.local @yes
	lda a_place + 1
	sec
	sbc b_place + 1
	cmp #(distance) / 256
	bmi @yes
	bne no
	sep #$20
	.a8
	lda a_place
	cmp b_place
	rep #$20
	.a16
	bcs no
@yes:
.endmacro

; IGOR_SPITS: he spits: ahead and a little up, up to 16 parts of 256 to either side
; In:      speed = of his shot (11), the original's number.
; Changes: A, X, Y, t_*, new_*, o_1, w_1.
.macro IGOR_SPITS speed
	ldx #.loword(-16)
	ldy #16
	jsr random_between
	sta o_1
	lda #136
	ldx e_dir
	cpx #DIR_LEFT
	beq :+
	lda #248
:	clc
	adc o_1
	sta o_1
	NEW_BESIDE 0, POS($800)
	NEW_PLAIN
	MAKE TYPE_IGOR_SHOT
	bcs :+
	lda #SPEED(speed)
	sta w_1
	lda o_1
	jsr object_throw
:	SOUND SOUND_BREAK
.endmacro
.endif
