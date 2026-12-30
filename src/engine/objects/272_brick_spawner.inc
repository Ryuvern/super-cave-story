; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 272
; NAME brick_spawner
; BANK 5
; Who sends the blocks of the Ironhead's stream (type 272): two of them stand in Main Artery (room 31) and send blocks (271) to the left,
; each one every 0 to 200 steps, up to 32 pixels above or below its place. The boss ends them when it is beaten (src/bosses/5_ironhead.inc).
; It has no picture. States: 0 a new count begins, 1 it waits. e_timer = steps until the next block. The original's 0x45C500.
BRICKS_WAIT	= TIME(200)
BRICKS_BESIDE	= 32			; pixels up or down

	ROUTINE brick_spawner
	unless_tick @end		; all of it is a count: nothing to do in the other frames
	lda e_state
	beq @first
	lda e_timer
	beq @sends
@waits:	dec e_timer
@end:	NEXT_OBJECT
@sends:	stz e_state			; a new count from the next step on
	lda #2 * BRICKS_BESIDE + 1
	jsr random_below
	sec
	sbc #BRICKS_BESIDE
	asl a				; pixels: x and y from their second byte on
	clc
	adc e_y + 1
	stz new_y + 2
	bpl :+
	dec new_y + 2
:	sta new_y + 1
	lda e_y
	sep #$20			; the lowest byte is its own
	.a8
	sta new_y
	rep #$20
	.a16
	lda e_x
	sta new_x
	lda e_x + 2
	sta new_x + 2
	stz new_xspeed
	stz new_yspeed
	stz new_parent
	lda e_dir
	sta new_dir
	MAKE TYPE_IRONHEAD_BRICK
	NEXT_OBJECT
; State 0: how long until the next one. Not at all: it is sent at once
@first:	inc e_state
	lda #BRICKS_WAIT + 1
	jsr random_below
	sta e_timer
	tax
	bne @waits
	bra @sends
