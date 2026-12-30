; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Misery's words, for her two types of scenes: 67 floats, 82 stands. The original's pictures 5 to 7 of the great spell are 5, 6 and 4 here. The
; labels that a macro makes for its caller are named in its arguments.
.include "shared_chance.inc"
.include "shared_far.inc"
.if .not .definedmacro(MISERY_BLINKS)
MISERY_SHUT	= TIME(30)		; so long her eyes are shut
MISERY_FASTER	= ACCEL($20)		; flying away
MISERY_GONE	= POS($1000)		; so far above the room
MISERY_BUBBLE	= TIME(30)
MISERY_THUNDER	= TIME(30)
MISERY_CALM	= TIME(50)

; MISERY_SHOWS: another picture, if it is not that one already
; Changes: A.
.macro MISERY_SHOWS picture
	.local @same
	lda e_frame
	.if picture
	cmp #picture
	.endif
	beq @same
	lda #picture
	sta e_frame
	PICTURE_CHANGED
@same:
.endmacro

; MISERY_BLINKS: in each step: her eyes are shut for 30 steps, now and then; the pictures of open and shut eyes. Then the next object, or to `ends`
; Changes: A, X, Y, t_1.
.macro MISERY_BLINKS open, shut, ends
	.local @shut, @begins, @open, @out
	unless_tick @out
	lda e_animtimer
	bne @shut
	RANDOM_IS 101, 1, @begins
@open:	MISERY_SHOWS open
@out:
	.ifnblank ends
	jmp ends
	.else
	NEXT_OBJECT
	.endif
@begins:
	lda #MISERY_SHUT
	sta e_animtimer
	bra @open
@shut:	dec a
	sta e_animtimer
	MISERY_SHOWS shut
	bra @out
.endmacro

; MISERY_MAKES_BUBBLE: states 15 (`begins`) and 16 (`goes`): the bubble that fetches Toroko; then state 14. not_yet: where the step ends; stands:
; the step of state 14.
; Changes: A, X, Y, t_*, new_*.
.macro MISERY_MAKES_BUBBLE begins, goes, not_yet, stands
	.local @bubble, @wait
begins:	inc e_state
	stz e_timer
	lda #4
	sta e_frame
	PICTURE_CHANGED
goes:	unless_tick @wait
	lda e_timer
	inc a
	sta e_timer
	cmp #MISERY_BUBBLE
	beq @bubble
	cmp #MISERY_CALM
	bne @wait
	lda #14
	sta e_state
	jmp stands
@wait:	jmp not_yet
@bubble:
	SOUND SOUND_BUBBLING
	NEW_BESIDE 0, -16 * PIXEL
	NEW_PLAIN
	MAKE TYPE_MISERYS_BUBBLE, 0
	bra @wait
.endmacro

; MISERY_LEAVES: states 20 (`begins`) and 21 (`goes`): she flies away through the ceiling, by `pull` more in each step, or MISERY_FASTER; far above
; the room she is gone. moves: where the step ends.
; Changes: A, X.
.macro MISERY_LEAVES begins, goes, moves, pull
begins:	inc e_state
	stz e_frame
	PICTURE_CHANGED
	stz e_yspeed
	BITS_ON BIT_NO_WALLS
	HOLD HOLD_DOWN
goes:	lda e_yspeed
	sec
	.ifnblank pull
	sbc #pull
	.else
	sbc #MISERY_FASTER
	.endif
	sta e_yspeed
	lda e_y + 1
	jpl moves
	cmp #.loword(-MISERY_GONE / 256)
	jcs moves
	OBJECT_ENDS
.endmacro

; MISERY_CASTS: states 25 (`begins`), 26 (`goes`) and 27 (`waits`): the great spell. She flashes, then thunder and a white screen, then calm.
; not_yet: where the step ends; calm: where it goes on behind the last one.
; Changes: A, X, Y, t_*.
.macro MISERY_CASTS begins, goes, waits, not_yet, calm
	.local @picture, @thunder, @wait
begins:	inc e_state
	stz e_timer
	stz e_animtimer
	lda #5
	sta e_frame
	PICTURE_CHANGED
goes:	unless_tick @wait
	lda e_timer
	inc a
	sta e_timer
	cmp #MISERY_THUNDER
	beq @thunder
	lda e_frame
	inc a
	cmp #6 + 1
	bcc @picture
	lda #4
@picture:
	sta e_frame
	PICTURE_CHANGED
	jmp not_yet
@thunder:
	SOUND SOUND_LIGHTNING
	CALL_FAR screen_flash
	inc e_state
	lda #4
	sta e_frame
	PICTURE_CHANGED
	bra not_yet
waits:	unless_tick @wait
	lda e_timer
	inc a
	sta e_timer
	cmp #MISERY_CALM
	bne @wait
	jmp calm
@wait:	jmp not_yet
.endmacro
.endif
