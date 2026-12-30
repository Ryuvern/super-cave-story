; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 339
; NAME devil_spawner
; BANK 7
; SPRITES 0
; What makes the green devils (type 339): a new one (338) after 0 to 40 steps, again and again, up to 16 pixels above or below, which
; flies the way that this one looks. Made by the script of the Seal Chamber (room 87) and by the boss Ballos (src/bosses/9_ballos.inc). It has no picture.
; The original's 0x469AA0. States: 0 draws how long it waits, 1 waits. e_timer = steps left.

	ROUTINE devil_spawner
	lda e_state
	beq @first
	dec a
	bne @end
@waits:	unless_tick @end
	lda e_timer
	beq @makes
	dec a
	sta e_timer
@end:	NEXT_OBJECT
@first:	inc e_state
	lda #TIME(41)
	jsr random_below
	sta e_timer
	bra @waits
; It makes one, and draws anew in the next step
@makes:	stz e_state
	NEW_HERE
	ldx #.loword(-16)
	ldy #16
	jsr random_between
	xba				; pixels: * 512
	and #$FF00
	asl a
	bmi @further_up
	clc
	adc new_y
	sta new_y
	bcc @here
	inc new_y + 2
	bra @here
@further_up:
	clc
	adc new_y
	sta new_y
	bcs @here
	dec new_y + 2
@here:	stz new_xspeed
	stz new_yspeed
	stz new_parent
	lda e_dir
	sta new_dir
	MAKE TYPE_GREEN_DEVIL
	NEXT_OBJECT
