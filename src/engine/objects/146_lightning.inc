; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 146
; NAME lightning
; BANK 4
; SPRITES 0 72
; Lightning (type 146): it strikes after 11 steps, with a flash of the whole room when it looks to the right, and burns down to smoke. The
; original's 0x444780. The script of the Sand Zone Storehouse makes it.
; States: 0 new, 1 waits, 2 strikes. Pictures: -1 = none, as long as it waits; 0 to 3 are the original's 1 to 4.
.include "shared_far.inc"
LIGHTNING_WAITS	= TIME(10)
LIGHTNING_SPRITE = 72

	ROUTINE lightning
	lda e_state
	cmp #2
	FAR_BNE @waits
	unless_tick @end
	lda e_animtimer
	inc a
	cmp #TIME(2) + 1
	bcs @next
	sta e_animtimer
@end:	NEXT_OBJECT
@next:	stz e_animtimer
	inc e_frame
	beq @strikes
	lda e_frame
	cmp #4
	bcs @ends
	PICTURE_IS_A
	lda e_frame			; from its second picture on it hurts
	dec a
	bne @end
	lda #10
	sta e_damage
	bra @end
@strikes:
	SPRITE LIGHTNING_SPRITE
	NEXT_OBJECT
@ends:	NEW_HERE
	lda #8
	tax
	CALL_NEAR smoke_right
	OBJECT_ENDS

@waits:	dec a
	bpl @counts
	lda #1
	sta e_state
	lda #$FFFF
	sta e_frame
	lda e_dir
	bne @counts
	CALL_FAR screen_flash
@counts:
	unless_tick @stays
	lda e_timer
	inc a
	sta e_timer
	cmp #LIGHTNING_WAITS + 1
	bcc @stays
	lda #2
	sta e_state
	SOUND SOUND_LIGHTNING
@stays:	NEXT_OBJECT
