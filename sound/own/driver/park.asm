; Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
;
; Our sound driver, a guest: no part of the driver. A jingle brings these bytes along with its sounds (../convert/samples.py), and the message PARK (tables.asm, `guest`) calls them.
; They put away what the driver knows of the song that stands (PAUSE), and later bring it back, as if no jingle had been. So a jingle is a song like any other, and the driver needs no code for it.
;
; Port 0 = which part: 0x70 and 0x30: the records of four voices, 0x80: the rest; so none of them takes a third of a step. Port 1 = 0: put it away, 1: bring it back.
; The song's strokes in the ring and the samples that a jingle writes over come again from the main processor (src/sound/own/jingles.s).

		org GUEST
; In: word = port 0, word+1 = port 1. The song stands, so nothing of this changes meanwhile
park:		mov x, word
		bpl voices
		jmp !others
voices:		mov y, #4
		mov a, word+1
		bne back1
away1:		mov a, V+0+x		; the registers that the song wants
		mov !aside+0+x, a
		mov a, V+1+x
		mov !aside+1+x, a
		mov a, V+2+x
		mov !aside+2+x, a
		mov a, V+3+x
		mov !aside+3+x, a
		mov a, V+4+x
		mov !aside+4+x, a
		mov a, V+5+x
		mov !aside+5+x, a
		mov a, V+6+x
		mov !aside+6+x, a
		mov a, V+7+x
		mov !aside+7+x, a
		mov a, H_LEVEL+x	; how far its note has fallen. (Between the two stand variables of the effects, and LENT is 0x80 for all while the song stands)
		mov !aside+12+x, a
		mov a, H_PART+x
		mov !aside+13+x, a
		mov a, H_AGE+x
		mov !aside+14+x, a
		mov a, x
		setc
		sbc a, #0x10
		mov x, a
		dbnz y, away1
		jmp !look
back1:		mov a, !aside+0+x
		mov V+0+x, a
		mov a, !aside+1+x
		mov V+1+x, a
		mov a, !aside+2+x
		mov V+2+x, a
		mov a, !aside+3+x
		mov V+3+x, a
		mov a, !aside+4+x
		mov V+4+x, a
		mov a, !aside+5+x
		mov V+5+x, a
		mov a, !aside+6+x
		mov V+6+x, a
		mov a, !aside+7+x
		mov V+7+x, a
		mov a, !aside+12+x
		mov H_LEVEL+x, a
		mov a, !aside+13+x
		mov H_PART+x, a
		mov a, !aside+14+x
		mov H_AGE+x, a
		mov a, x
		setc
		sbc a, #0x10
		mov x, a
		dbnz y, back1
		jmp !look

; The rest: the variables `known`, the echo's registers, and where the ring was read
others:		mov y, #registers - known - 1
		mov a, word+1
		bne back2
away2:		mov a, !known+y
		mov x, a
		mov a, (x)
		mov !known_was+y, a
		dec y
		bpl away2
		mov y, #known_was - registers - 1
away3:		mov a, !registers+y
		mov 0xf2, a
		mov a, 0xf3
		mov !registers_were+y, a
		dec y
		bpl away3
		mov x, sp
		mov !read_was, x
		jmp !look
back2:		mov a, !known+y
		mov x, a
		mov a, !known_was+y
		mov (x), a
		dec y
		bpl back2
		mov y, #known_was - registers - 1
back3:		mov a, !registers+y
		mov 0xf2, a
		mov a, !registers_were+y
		mov 0xf3, a
		dec y
		bpl back3
		mov x, !read_was
		mov sp, x
		mov 0xf6, x
		jmp !to_lend

known:		db rest, full, mode, held, eon, loud, round, drums
registers:	db 0x0d, 0x2c, 0x3c, 0x0f, 0x1f, 0x2f, 0x3f, 0x4f, 0x5f, 0x6f, 0x7f	; the echo's: the unit itself goes on, with the song's memory and length
known_was:	ds registers - known
registers_were:	ds known_was - registers
read_was:	ds 1
aside:		ds 128		; what `away1` has taken out of the eight records, a byte of voice x 16 + n at the same place here
guest_end:
