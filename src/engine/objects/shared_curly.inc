; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; What tells Curly at Quote's side (180, the Labyrinth and later) where an enemy is, and the word by which she tells her gun to shoot. Her file
; keeps the variables; a file names them where it uses the word, so that a build with this file alone knows that they are needed.
.ifndef CURLY_WORDS
CURLY_WORDS	= 1

; CURLY_AIMS_HERE: she looks at this object for random(80, 100) steps, as the original's 0x4BBA20, 0x4BBA24 and 0x4BBA2C say it.
; In:      time, at_x, at_y = her variables for the steps and for the place (4 bytes each).
; Changes: A, X, Y, t_1, t_3.
.macro CURLY_AIMS_HERE time, at_x, at_y
	lda #21
	jsr random_below
	clc
	adc #TIME(80)
	sta time
	lda e_x
	sta at_x
	lda e_x + 2
	sta at_x + 2
	lda e_y
	sta at_y
	lda e_y + 2
	sta at_y + 2
.endmacro
CURLY_ORDER	= r_own			; in Curly's record (180, the first of her own bytes): 10 = her gun (181, 182) begins to shoot
.endif
