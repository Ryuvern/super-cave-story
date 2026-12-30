; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; What Black Pooh (160, the fight in the Clinic Ruins) and his end (162) do with his bubbles (161). bubble_x, bubble_y = where all of them fly to.
.include "shared_moves.inc"
.include "shared_draw.inc"
.if .not .definedmacro(POOH_BUBBLES_VANISH)
POOH_PUFF	= 8			; the clouds of one bubble: up to so many pixels beside it
.if STEPS = 50
POOH_CLOUDS	= 4
.else
POOH_CLOUDS	= 2			; 31 bubbles go at once: the original's 4 clouds each are as many as the pool holds, and more than a screen can show
.endif
POOH_BESIDE	= 12			; bubbles and clouds begin up to so many pixels beside his middle

; POOH_BUBBLES_VANISH: the routine `name`: all bubbles go up in smoke, without a sound
; Changes: everything, o_1 too.
.macro POOH_BUBBLES_VANISH name
	.local @one, @done
name:	lda #TYPE_POOH_BUBBLE
	jsr type_first
	bcs @done
@one:	stx o_1
	jsr object_delete		; first, as in the original: its first cloud takes its place in the list
	lda f:RECORDS + r_x,x
	sta new_x
	lda f:RECORDS + r_x + 2,x
	sta new_x + 2
	lda f:RECORDS + r_y,x
	sta new_y
	lda f:RECORDS + r_y + 2,x
	sta new_y + 2
	lda #POOH_PUFF
	ldx #POOH_CLOUDS
	CALL_NEAR smoke_right
	ldx o_1
	lda #TYPE_POOH_BUBBLE
	jsr type_next
	bcc @one
@done:	lda #TYPE_POOH_BUBBLE		; the others
	jmp type_delete
.endmacro

; POOH_THROWS: the routine `name`: new_* for something that flies away from him, a speed up to $600 up or down and to the sides
; Out:     new_x, new_y, new_xspeed, new_yspeed, new_dir, new_parent.
; Changes: A, X, Y, t_1 to t_3.
.macro POOH_THROWS name
	.local @speed
name:	jsr @speed
	sta new_yspeed
	jsr @speed
	sta new_xspeed
	NEW_SPREAD new_y, e_y, POOH_BESIDE
	NEW_SPREAD new_x, e_x, POOH_BESIDE
	stz new_parent
	lda #DIR_LEFT
	sta new_dir
	rts
@speed:	ldx #.loword(-$600)
	ldy #$600
	jsr random_between		; the bubble keeps the original's own steps
	rts
.endmacro
.endif
