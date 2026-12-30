; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 343
; NAME ballos_body
; BANK 7
; SPRITES 462
; REST off
; The body with shut eyes that covers Ballos for 100 steps (type 343; the boss's part 0 is its parent) while his eyes or platforms come out. The original's
; 0x46BD80. Only the build with the original's 50 steps makes it: the drawing shows the same picture on the boss himself (src/bosses/9_ballos.inc).
; It has no states. e_timer = steps that it covers him.
BODY_COVERS	= TIME(100)

	ROUTINE ballos_body
	unless_tick @there
	lda e_timer
	inc a
	sta e_timer
	cmp #BODY_COVERS + 1
	bcs @gone
@there:	ldx e_parent
	lda f:RECORDS + r_x,x
	sta e_x
	lda f:RECORDS + r_x + 2,x
	sta e_x + 2
	lda f:RECORDS + r_y,x
	sta e_y
	lda f:RECORDS + r_y + 2,x
	sta e_y + 2
	NEXT_OBJECT
@gone:	OBJECT_ENDS
