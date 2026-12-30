; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 243
; NAME bat_spawner
; BANK 1
; SPRITES 0
; The spawner of the red bats (type 243, rooms 63 and 67), which nobody sees: every 0 to 500 steps one of them (242), up to 32 pixels above or below
; its place. The original's 0x455A10. States: 0 draws the next wait, 1 waits. e_timer = steps until the next one.
SPAWNER_WAITS	= TIME(500)
SPAWNER_HIGH	= 32			; pixels

	ROUTINE bat_spawner
	lda e_state
	beq @draws
@waits:	unless_tick @end
	lda e_timer
	beq @makes
	dec a
	sta e_timer
@end:	NEXT_OBJECT
@draws:	inc e_state
	lda #SPAWNER_WAITS + 1
	jsr random_below
	sta e_timer
	bra @waits
@makes:	stz e_state
	ldx #.loword(-SPAWNER_HIGH)
	ldy #SPAWNER_HIGH
	jsr random_between
	asl a				; pixels * 512, 4 bytes
	pha
	xba
	and #$FF00
	clc
	adc e_y
	sta new_y
	pla
	and #$FF00			; its sign
	beq :+
	lda #$FFFF
:	adc e_y + 2
	sta new_y + 2
	lda e_x
	sta new_x
	lda e_x + 2
	sta new_x + 2
	stz new_xspeed
	stz new_yspeed
	stz new_parent
	lda e_dir
	sta new_dir
	MAKE TYPE_BAT_RED
	NEXT_OBJECT
