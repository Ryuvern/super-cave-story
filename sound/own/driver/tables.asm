; Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
;
; Our sound driver, part 4 of 4: tables, the two fixed scores, silence.

; Which message leads where, by its kind (feed.s has the same numbers); which order of a score leads where, by its upper three bits
kinds:		dw k_memory, k_song, k_take, k_give, k_loud, k_chip, k_start, rest_all, wake_all
orders:		dw o_wait, o_level, o_slope, o_pitch, o_bend, o_sample, o_begin, o_both
bits:		db 1, 2, 4, 8, 16, 32, 64, 128
speed:		db 0, 2, 3, 3, 4, 5, 6, 8, 11, 13, 16, 21, 26, 32, 43, 51, 64, 85, 102, 128, 171, 205	; round(4096 / samples between two losses at this rate)
quick:		db 240, 235, 232, 226, 217, 210, 199, 183, 155, 94	; rates 22 to 31: 256 x (255/256) to the power of (256 / samples between two losses)

score_ring:	db 0xa0, 1, 0xe0, 127, low(2728), high(2728), 0xde	; a recording: ring E, full level, 21,312.5 Hz, begin, and go on into the next line
score_hush:	db 0x1e, 0x1f, 1, 0	; nothing changes any more until GIVE or another TAKE comes. By itself: a silent slot
silence:	db 3, 0, 0, 0, 0, 0, 0, 0, 0	; sample 0: goes round for ever

; Which order of a stroke leads where: runs of 1 to 8 registers, WAIT, OFF, ON, EON, ROOM (one register of the echo unit)
		org here + (here & 255) / 205 * (256 - (here & 255))	; both tables in one page: changing from one to the other is one byte
free:		dw r1, r2, r3, r4, r5, r6, r7, r8, t_wait_, t_off, t_on, t_eon, r1
careful:	dw c_run, c_run, c_run, c_run, c_run, c_run, c_run, c_run, t_wait_, c_off, c_on, c_eon, r1
guest:		dw GUEST		; a message of the kind guest - kinds: whoever is sent there brings his bytes along (park.asm)
GUEST	= 0x0bd0		; behind the longest list of samples that a jingle has
behind:

; ---- Power-on. This part lies where the list of samples comes: the main processor writes over it as soon as the driver has said that it is ready
		org DIRECTORY * 256
start:		clrp
		mov x, #0xff
		mov sp, x
		mov 0xf2, #0x6c		; silence, the echo writes nothing
		mov 0xf3, #0x60
		mov a, #0
		mov x, #0xef
clear:		mov 0x00+x, a
		dec x
		bne clear
		mov 0x00, a
		mov x, #0x7f		; every register of the chip: nobody knows what stands there at power-on
regs:		cmp x, #0x6c
		beq regs1
		mov 0xf2, x
		mov 0xf3, a
regs1:		dec x
		bpl regs
		mov 0xf2, #0x5d
		mov 0xf3, #DIRECTORY
		mov 0xf2, #0x5c
		mov 0xf3, #0xff
		mov still, #0x20
		mov 0xf2, #0x6c
		mov 0xf3, still
		mov mode, #2		; no song yet
		dec ours
		dec full
		mov x, #3
		mov a, #0x80
nobody:		mov e_voice+x, a
		dec x
		bpl nobody
		call !lend
		mov 0xf4, #0
		mov 0xf5, #0
		mov 0xf6, full
		mov 0xfa, #16		; 16 x 125 microseconds
		mov 0xf1, #0x01
		mov 0xf7, #0x7f		; ready
		jmp !idle
the_end:
