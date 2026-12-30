; Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
;
; Our sound driver, part 1 of 4: the clock, the song, the ports. (lend.asm: voices are lent and come back. score.asm: sound effects. tables.asm. build.py joins them.)
;
; One clock: timer 0 fires every 2 ms, a STEP. The song comes from the ROM as strokes (../convert/strokes.py) into a ring that is the stack page: the stack pointer is the
; place where the song is read, so a byte costs 4 cycles and the ring closes by itself. What has been read is free, and there the calls find room: the main processor leaves 40 bytes.
;
; A stroke is [address, voices or count] [order] [values]. As long as no voice is lent and the music is at full volume, the table `free` leads to code that writes straight into
; the chip and knows nothing of voices. Otherwise `careful` leads to code that looks whose voice it is.
;
; Rule for all four parts: A, X, Y, `word`, `bit` and `walk` belong to nobody, and a routine may change them unless its head says that it keeps
; them; nor does the chip's address register (port 0xf2) keep its value. The direct page is always page 0. A voice is given as X = its number x 16
; (its record), + 7 where its GAIN is meant; a slot as X = 0 to 3; several voices as bits, bit 0 = voice 0. Whoever is done jumps back: to `next`
; for the next stroke, to `after` behind a group of the song, to `look` behind a message.

; ---- variables
clock	= 0x00		; steps since the start, low byte (port 0 shows it)
rest	= 0x01		; steps to the song's next group
full	= 0x02		; last byte of the last whole group in the ring
dry	= 0x03		; groups of the song that came too late (port 1 shows it)
mode	= 0x04		; bit 0 = inside a message, 1 = the song stands, 2 = the music's volume is not full, 3 = a voice is on its way back
left	= 0x05		; steps still to do in this look at the timer
; Voices as bits. Each voice is in exactly one of these two
lent	= 0x06		; an effect has it, or it waits to come back, or the song stands
ours	= 0x07		; the song writes its registers
way	= 0x08		; 0: nothing but the song is there, strokes go straight into the chip
held	= 0x09		; voices whose key the song holds down, lent or not
ending	= 0x0a		; their effect has ended in this step: they fall silent for one step more ...
bring	= 0x0b		; ... then they wait here to come back, one a step
soon	= 0x0c		; the one that has begun again, silent, in this step
soon_v	= 0x0d		; its number x 16
second	= 0x0e		; the one that becomes loud in the next step
second_v = 0x0f
eon	= 0x10		; voices of the song that go into the echo
noise	= 0x11		; voices with the chip's noise (effects only)
still	= 0x12		; FLG without the noise's clock: 0x20 while the echo unit may not write
loud	= 0x13		; the music's volume x 256, 0 = full
round	= 0x14		; voices that still wait for a new volume
turn	= 0x15		; whose turn it is
keys	= 0x16		; effects that begin in this step
taken	= 0x17		; slots that play
word	= 0x18		; 2: for this and that, never across a step
slot	= 0x1a
p	= 0x1b		; 2: the next order of a score
bit	= 0x1d
walk	= 0x1e		; voices as bits, shifted out one by one
; What a message keeps while steps run between its exchanges
kind	= 0x20
keep	= 0x21		; 2: exchanges still to come; the second byte is always 0
seen	= 0x23		; the last head that was answered
t_score	= 0x24		; 2: TAKE's three bytes come as if they were for the memory ...
t_wait	= 0x26		; ... and lie here
t_which	= 0x27		; TAKE: slot, soft, voice
t_vol	= 0x28
t_voice	= 0x29		; voice x 16 + 7
drums	= 0x2a		; from this number on the song's sounds have no loop: a drum does not come back in its middle (the main processor writes it, with a MEMORY message, before START)
last	= 0x2b		; SONG: the new `full`

; ---- a voice's record: V + 16 x voice
V	= 0x40		; 0 to 7: its registers as the song wants them
H_LEVEL	= V + 12	; the note that is held under an effect: its level by now, like GAIN. RISES + level: it is still in its attack
H_PART	= V + 13	; 1/256 of it; as long as it rises the step in which it began
H_AGE	= V + 14	; how far it is on the way to the next loss, or to the next quarter of its attack
LENT	= V + 15	; 0x80 if it is not the song's (as in `lent`)
RISES	= 0x90		; (0x80 and half of the first quarter: it is reckoned in quarters)
YOUNG	= 5		; steps: a note younger than this begins once more when its voice comes back: 8 ms late nobody hears it, and a drum would be lost. Of an older one `age` knows the level

; ---- the slots of the effects, four bytes each, one for each slot (score.asm)
e_wait	= 0x48		; steps to its next order
e_pl	= 0x58		; where that lies: low byte,
e_ph	= 0x68		; ... high byte
e_ll	= 0x78		; its level: 1/256,
e_lh	= 0x88		; ... what GAIN gets
e_sl	= 0x98		; SLOPE: so much is added to the level in every step
e_sh	= 0xa8
e_tl	= 0xb8		; its pitch
e_th	= 0xc0
e_bl	= 0xc4		; BEND: so much is added to the pitch in every step
e_bh	= 0xc8
e_voice	= 0xcc		; its voice x 16 + 7 (GAIN); 0x80 and more: the slot is free
e_bit	= 0xd0		; its voice as a bit
e_vol	= 0xd4		; its volume, the same on both sides
e_late	= 0xd8		; not 0: the next note that the song begins on its voice has it back at once (GIVE with p1 = 1)

FALL	= 0x9f		; GAIN: silent in 2 ms, without a click
FRESH	= 0xbf		; e_lh of an effect that has not begun yet: as good as FALL for the chip, and no score says it
DIRECTORY = 0x0a	; page of the list of samples

		org 0x0200
; ---- nothing to do: 12 cycles a round. Two things can come: a message (port 3 has a head: bit 7), or a step of the timer
idle:		mov a, 0xf7
		bmi to_head
look:		mov a, 0xfd
		beq idle

; In: A = the steps that the timer has counted since the last look, 1 to 15. All of them are done, one after the other. The way back to `rx` is for
;     a step that came in a message
; ---- a step (the numbers 1 to 9 give the order of its parts)
step:		mov left, a
again:		inc clock		; 1
		bbs mode.3, to_back2
again1:		bbs mode.1, after
		dec rest
		beq song
after:		mov a, way
		bne busy
stepped:	mov 0xf4, clock		; 9
		dbnz left, again
		bbc mode.0, idle
		jmp !rx_again		; the step came in the middle of a message

to_head:	jmp !head
to_back2:	call !back_2		; 2
		bra again1

; More than the song alone (`way`): effects sound, voices come back, or the volume changes
busy:		mov a, taken
		beq busy2
		bbs mode.1, busy1
		call !age		; 4
busy1:		call !effects_step	; 5, 6
busy2:		mov a, round
		beq busy3
		mov x, turn		; 7
		mov a, LENT+x
		bne turned
		call !volume
turned:		mov a, turn
		adc a, #0x10		; (a carry makes no difference: its bit goes with the next line)
		and a, #0x70
		mov turn, a
		dec round
		bne busy3
		mov a, loud
		bne busy3
		clr1 mode.2		; at full volume again: the short way
		call !lend
busy3:		mov a, bring
		or a, ending
		beq stepped
		call !back_1		; 8
		bra stepped

; ---- 3: the song, group after group. X = the place where the ring is read; if it is that of `full` no whole group is there
song:		mov x, sp
		cmp x, full
		beq empty
next:		pop a
		mov 0xf2, a
		pop x
; The table: A = the stroke's first byte, X = its order. A run of registers has its address in 0xf2 already
go:		jmp [!free+x]		; (`lend` changes the address between `free` and `careful`)

empty:		inc rest		; the ring ran out: the song waits, sounding notes stand
		inc dry
		mov 0xf5, dry
		bra after

; ---- the orders on the short way. Each takes its values off the stack and goes on with the next stroke
r8:		pop a			; runs of 8 to 1 registers
		mov 0xf3, a
		inc 0xf2
r7:		pop a
		mov 0xf3, a
		inc 0xf2
r6:		pop a
		mov 0xf3, a
		inc 0xf2
r5:		pop a
		mov 0xf3, a
		inc 0xf2
r4:		pop a
		mov 0xf3, a
		inc 0xf2
r3:		pop a
		mov 0xf3, a
		inc 0xf2
r2:		pop a
		mov 0xf3, a
		inc 0xf2
r1:		pop a
		mov 0xf3, a
		pop a			; the same as `next`, without the way there
		mov 0xf2, a
		pop x
go1:		jmp [!free+x]

; WAIT: A = steps to the next group
t_wait_:	mov rest, a		; the group ends
		mov x, sp
		mov 0xf6, x		; so far has the ring been read
		jmp !after
; OFF: the keys of the voices A go up
t_off:		tclr !held
t_off1:		mov 0xf2, #0x5c
		mov 0xf3, a
		bra next
; ON: the keys of the voices A go down
t_on:		mov x, a
		tset !held
		pop a
		mov 0xf2, #0x5c		; the keys that go up in this group; all others are taken back
		mov 0xf3, a
		mov 0xf2, #0x4c
		mov 0xf3, x
		bra next
; EON: the voices A of the song go into the echo
t_eon:		mov eon, a
t_eon1:		mov 0xf2, #0x4d
		mov 0xf3, a
		bra next

; ---- the same with voices lent, or with the music turned down
; A run of registers: into the chip, or into the record of a voice that is not the song's
c_run:		mov word, x		; twice the registers, less two
		mov x, a
		or a, #0x0f
		mov y, a
		mov a, !V+y
		bne c_lent
		bbs mode.2, c_loud
c_plain:	mov x, word
		jmp [!free+x]
c_lent:		lsr word		; into the record
c_lent1:	pop a
		mov V+x, a
		inc x
		dec word
		bpl c_lent1
c_next:		jmp !next
c_loud:		mov a, x		; the two volumes get the music's part, the rest goes the short way
		and a, #0x0e
		bne c_plain
c_loud1:	pop a
		mov V+x, a
		call !vol1
		dec word
		dec word
		bmi c_next
		inc 0xf2
		inc x
		mov a, x
		lsr a
		bcs c_loud1
		mov x, word
		jmp [!free+x]

; EON: only for the voices that are the song's now; `lend` does the others when they are back
c_eon:		mov eon, a
		and a, ours
		jmp !t_eon1
; OFF
c_off:		tclr !held
		and a, ours
		jmp !t_off1
; ON: of the voices whose key goes down some are the song's; some wait for their return, and have it at once; some still have an effect, and there
; the note only counts from now on (`age`)
c_on:		mov word, a
		tset !held
		pop a
		and a, ours
		mov word+1, a
		mov a, second		; a new note for a voice that is still on its way back: it is the song's at once. (`soon` is empty here: back_2 has just moved it on)
		and a, word
		mov 0xf2, #0x4c		; (one that has begun again already is silent only by its volumes, and hurry brings those: a key takes its envelope away at once)
		mov 0xf3, a
		or a, bring
		and a, word
		beq c_on1
		call !hurry
c_on1:		mov a, word
		and a, ours
		mov y, word+1
		call !key
		mov x, #3
c_on2:		mov a, e_late+x
		beq c_on3
		mov a, e_bit+x
		and a, word
		beq c_on3
		call !give		; the effect was over but for its tail: the note begins two or three steps from now, by itself (`back_n`)
c_on3:		dec x
		bpl c_on2
		mov a, word
		and a, lent
		beq c_on6
		mov x, #0x70		; a note begins under an effect, or while the effect falls silent
c_on4:		asl a
		bcc c_on5
		mov y, clock		; when it began (`age`)
		mov H_PART+x, y
		mov y, #RISES		; it begins to rise, from nothing
		mov H_LEVEL+x, y
		mov y, #0
		mov H_AGE+x, y
c_on5:		push a
		mov a, x
		setc
		sbc a, #0x10
		mov x, a
		pop a
		bcs c_on4
c_on6:		jmp !next

; key: Y = those that go up (all others are taken back), A = those that go down. Keeps A, X, Y
key:		mov 0xf2, #0x5c
		mov 0xf3, y
		mov 0xf2, #0x4c
		mov 0xf3, a
		ret

; volume: the volumes of voice X (x 16) out of its record, times the music's volume. Changes A, Y. Keeps X
volume:		mov 0xf2, x
		call !vol1
		inc x
		inc 0xf2
		call !vol1
		dec x
		ret
; vol1: one of them. In: X = its place in the records less V, 0xf2 = its register. Changes A, Y. Keeps X
vol1:		mov a, V+x
		mov y, loud
		beq vol2
		mul ya
		mov a, y
		mov y, V+x		; a side that is turned over: MUL took it for 256 more than it is (and so that it ends at 0, not at -1)
		bpl vol2
		setc
		sbc a, loud
		inc a
vol2:		mov 0xf3, a
		ret

; lend: after every change of `lent`, `ours`, `eon` or of the volume: who goes into the echo, and which way the strokes take. Changes A, Y, way.
; Keeps X
lend:		mov a, eon
		and a, ours
		mov 0xf2, #0x4d
		mov 0xf3, a
		mov y, #low(careful)
		mov a, mode
		and a, #4
		or a, lent
		mov way, a
		bne lend1
		mov y, #low(free)
lend1:		mov !go+1, y
		mov !go1+1, y
		ret

; ---- messages of the main processor
; A head has come: A = port 3. Its answer is the same byte. Then `kinds` leads on, with word = port 0, word+1 = port 1, keep = the exchanges, X =
; the kind
head:		cmp a, 0xf7		; a port that is read while it is written can show a mixture
		bne rx_end
		cmp a, seen		; the head that was answered last still stands there
		beq rx_end
		mov seen, a
		mov x, 0xf6
		mov kind, x
		movw ya, 0xf4
		movw word, ya
		mov a, seen
		mov 0xf7, a		; seen: the main processor may go on
		and a, #0x3f
		mov keep, a
		jmp [!kinds+x]

; TAKE: its three bytes come into t_score and t_wait as if they were for the memory; then `take`
k_take:		movw ya, word
		movw t_which, ya	; (and t_vol)
		mov word, #t_score
		mov word+1, #0
		bra k_memory
; SONG: bytes for the ring, page 1. Only when all of them are there does `full` say so
k_song:		mov last, word+1	; port 1 = last byte of the last whole group
		mov word+1, #1
; MEMORY: bytes for the address in word
k_memory:	decw word		; three lists side by side: each exchange has a byte for each third of the message
		movw ya, word
		mov !rx0+1, a
		mov !rx0+2, y
		addw ya, keep
		mov !rx1+1, a
		mov !rx1+2, y
		addw ya, keep
		mov !rx2+1, a
		mov !rx2+2, y
		mov y, keep
; One exchange: 42 cycles for three bytes. Y = its number, from `keep` down to 1; port 3 has it when the bytes stand there, and gets it back
rx:		cmp y, 0xf7
		bne rx_wait
		mov a, 0xf4
rx0:		mov !0+y, a
		mov a, 0xf5
rx1:		mov !0+y, a
		mov a, 0xf6
		mov 0xf7, y
rx2:		mov !0+y, a
		dbnz y, rx
		mov x, kind
		beq rx_end
		cmp x, #2
		bne rx_take
		mov full, last
rx_end:		jmp !look
rx_take:	call !take
		bra rx_end
; Not there yet. Is a step due? Then it is done first, and comes back to rx_again
rx_wait:	mov a, 0xfd
		beq rx
		mov keep, y
		set1 mode.0
		jmp !step
rx_again:	clr1 mode.0
		mov y, keep
		mov a, 0xf7		; the main processor has given this message up and begins another one? (Seen twice: half a head must not end this one)
		bpl rx
		cmp a, 0xf7
		bne rx
		cmp a, seen
		beq rx
		jmp !head

; GIVE: word = the slot, word+1 = 0: now
k_give:		mov x, word
		mov a, word+1		; not now, but as soon as a note wants the voice
		mov e_late+x, a
		bne rx_end
		call !give
		bra rx_end
; CHIP: word = the register, word+1 = its value
k_chip:		mov 0xf2, word		; one register of the chip
		mov a, word+1
		cmp word, #0x6c
		bne k_chip1
		mov still, a
		mov a, 0xf3		; an effect may have the noise: its clock stays
		and a, #31
		or a, still
k_chip1:	mov 0xf3, a
		bra rx_end
; LOUD: word = the music's new volume. The eight voices get it one after the other, one in a step (`busy`)
k_loud:		mov loud, word
		mov round, #8
		bbs mode.2, rx_end
		mov x, #0x70		; from here on the records hold the song's own volumes
loud1:		mov a, LENT+x
		bne loud2
		mov 0xf2, x
		mov a, 0xf3
		mov V+x, a
		inc 0xf2
		mov a, 0xf3
		mov V+1+x, a
loud2:		mov a, x
		setc
		sbc a, #0x10
		mov x, a
		bcs loud1
		set1 mode.2
to_lend:	call !lend
		jmp !look
; START
k_start:	mov x, word		; a new song: port 0 = the byte in front of its first group in the ring
		mov sp, x
		mov 0xf6, x
		mov rest, word+1	; port 1 = steps until that group
		mov a, #0xff
		call !forget
		mov a, #0
		mov mode, a
		mov loud, a
		mov round, a
		mov held, a
		mov eon, a
		call !slots_		; what the effects have they keep, all else is the song's
		mov lent, a
		mov walk, a
		eor a, #0xff
		mov ours, a
		call !plain		; (an effect with the noise that ended while the song stood has left it on)
		mov 0xf2, #0x5c
		mov 0xf3, a
; `lent` in the records, too
		mov x, #0x70
start1:		asl walk
		mov a, #0
		ror a
		mov LENT+x, a
		mov a, x
		sbc a, #0x10 - 1	; (the carry is clear)
		mov x, a
		bcs start1
		bra to_lend
