; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 162
; NAME pooh_dying
; BANK 3
; Black Pooh is beaten (type 162): bubbles (161) rise from him, then he dissolves from the ears down to the feet, a row of pixels in every eight
; steps, and trembles. A script makes him of the 160. The original's 0x447E90. All bubbles fly up, far above the room.
; States: 0 new, 1 the bubbles rise, 2 he dissolves, 3 only the bubbles are left. e_timer = steps in this state, e_ymark = his height when he began
; to dissolve.
; e_own_10 = how much of his picture is seen, for the drawing (src/sprites/cuts.s): $400 + the rows that are missing above; what is left begins at
; the top of the picture's place, because he moves down with them. $100 = one pixel further RIGHT: the original takes one column more on the left.
.include "shared_pooh.inc"
DYING_CLOUDS	= 10
DYING_RISES	= TIME(160)
DYING_GOES	= TIME(240)
DYING_AFTER	= TIME(60)
DYING_ABOVE	= POS($1800)
DYING_HEIGHT	= .loword(-POS($7D000))
DYING_ROWS	= 24			; his picture has so many
CUT_ABOVE	= $0400
CUT_RIGHT_PIXEL	= $0100
DYING_SEEN	= $1000			; so far above the room a bubble is seen no more

	POOH_BUBBLES_VANISH dying_vanish
	POOH_THROWS dying_throws

dying_first:
	inc e_state
	jsr dying_vanish
	SOUND SOUND_BIG_CRASH
	lda #DYING_CLOUDS
	sta o_1
@cloud:	jsr dying_throws
	MAKE TYPE_CLOUD
	dec o_1
	bne @cloud
	stz e_timer
	FACE_QUOTE DIR_RIGHT
	lda #1
	sta e_frame
	PICTURE_CHANGED
	bra dying_rises

	ROUTINE pooh_dying
	lda e_x
	sta bubble_x
	lda e_x + 2
	sta bubble_x + 2
	lda #DYING_HEIGHT
	sta bubble_y
	lda #.hiword(-POS($7D000))
	sta bubble_y + 2
	lda e_state
	beq dying_first
	UNLESS_TICK_FAR dying_end
	.if STEPS <> 50
	jsr dying_above
	.endif
	lda e_state
	dec a
	jne dying_later
dying_rises:
	lda e_timer
	inc a
	sta e_timer
	cmp #DYING_RISES + 1
	jcs dying_dissolves
	and #3
	jne dying_end
	NEW_PLAIN
	NEW_SPREAD new_y, e_y, POOH_BESIDE
	NEW_SPREAD new_x, e_x, POOH_BESIDE
	MAKE TYPE_POOH_BUBBLE
dying_end:
	NEXT_OBJECT
dying_dissolves:
	stz e_timer
	inc e_state
	lda e_y
	sta e_ymark
	lda e_y + 2
	sta e_ymark + 2
	NEXT_OBJECT

dying_later:
	dec a
	jne dying_after
	QUAKE TIME(2)
	lda e_timer
	inc a
	sta e_timer
	cmp #DYING_GOES + 1
	jcs @gone
	tay
	lsr a
	lsr a
	lsr a
	tax				; rows
	xba				; * 512, one row
	asl a
	clc
	adc e_ymark
	sta e_y
	lda e_ymark + 2
	adc #0
	sta e_y + 2
	txa
	cmp #DYING_ROWS
	bcs @seen_no_more
	ora #CUT_ABOVE
	sta e_own_10
	tya
	and #2
	beq :+
	lda #CUT_RIGHT_PIXEL
	tsb e_own_10
:	PICTURE_CHANGED
	THIS_HANDLE
	jsr object_cut
	bra @trembles
@seen_no_more:
	phy
	jsr dying_hides
	ply
@trembles:
	tya				; a multiple of 3 behind 2: then a third of it is a small number (1 / 3 modulo 65536 = $AAAB)
	dec a
	dec a
	sta FACTOR_1
	lda #$AAAB
	sta FACTOR_2
	nop
	lda #DYING_GOES / 3
	cmp PRODUCT
	bcc @sounds
	NEW_PLAIN
	ldx #.loword(-$200)
	ldy #$200
	jsr random_between
	sta new_xspeed
	NEW_SPREAD new_x, e_x, POOH_BESIDE
	lda e_y
	sec
	sbc #DYING_ABOVE
	sta new_y
	lda e_y + 2
	sbc #0
	sta new_y + 2
	lda #POS($100)
	sta new_yspeed
	MAKE TYPE_POOH_BUBBLE
@sounds:
	lda e_timer
	and #3
	cmp #2
	bne @end
	SOUND SOUND_BUBBLING
@end:	NEXT_OBJECT
@gone:	stz e_timer
	inc e_state
	jsr dying_hides
	NEXT_OBJECT
; dying_hides: he is seen no more. Changes A, X, Y, t_1
dying_hides:
	lda e_behind
	cmp #NOT_DRAWN
	beq :+
	HIDE
:	rts

; dying_above, at 60 steps only: a bubble that has left the room above never comes back: its place is a thousand pixels higher, and it
; turns 320 pixels around that. The original keeps all 120 until he is gone. That costs a quarter of each frame, and a late one at the end; here one
; is taken away in each step
; Changes: A, X, Y, t_*.
	.if STEPS <> 50
dying_above:
	lda #TYPE_POOH_BUBBLE
	jsr type_first
	bcs @none
@one:	lda f:RECORDS + r_y + 1,x
	bpl @next
	cmp #.loword(-(DYING_SEEN / 256))
	bcc @leaves
@next:	lda #TYPE_POOH_BUBBLE
	jsr type_next
	bcc @one
@none:	rts
@leaves:
	jmp object_delete
	.endif

dying_after:				; only the bubbles are left
	lda e_timer
	inc a
	sta e_timer
	cmp #DYING_AFTER
	bcc :+
	jsr dying_vanish
	OBJECT_ENDS
:	NEXT_OBJECT
