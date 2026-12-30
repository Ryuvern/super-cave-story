; Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
;
; Our sound driver, part 2 of 4: voices are lent to sound effects and come back in the middle of a note.
;
; Whose is a voice?	`ours`: the song's. Its strokes write into the chip.
;			lent: its registers as the song wants them stand in its record, the strokes go there. It is lent to a slot; or it falls silent (`ending`), waits (`bring`),
;			or is on its way back (`soon`, `second`); or the song stands.

; take: a message TAKE has come: slot and voice belong to an effect, and its score begins t_wait steps from now. If the slot has had another voice
; that one goes back; if the voice is the song's it is put away first. In: t_which = slot + 8 if soft + voice x 16, t_vol, t_score, t_wait
take:		mov a, t_which
		and a, #3
		mov x, a
		mov a, t_which
		or a, #0x0f
		eor a, #0x08
		mov t_voice, a
		mov a, e_voice+x
		bmi take_new
		cmp a, t_voice
		beq take_same
		call !give		; the slot had another voice
take_new:	inc taken
		mov a, t_voice
		mov e_voice+x, a
		xcn a
		and a, #7
		mov y, a
		mov a, !bits+y
		mov e_bit+x, a
		call !forget
		tset !lent
		tclr !ours
		mov slot, x
		mov a, t_voice
		and a, #0x70
		mov x, a
		mov a, LENT+x
		bne take_has
		call !shelve
		call !lend
		mov x, slot
		bra take_go
take_has:	mov x, slot		; its record has everything already
		mov a, t_voice
take_same:	bbs t_which.3, take_go	; soft: it is silent already
		call !hush
take_go:	mov a, t_vol
		mov e_vol+x, a
		mov a, t_wait
		mov e_wait+x, a
		movw ya, t_score
		mov e_pl+x, a
		mov e_ph+x, y
		mov a, #FRESH		; (also the level of a score that says none, score_hush)
		mov e_lh+x, a
		mov a, #0
		mov e_sl+x, a
		mov e_sh+x, a
		mov e_bl+x, a
		mov e_bh+x, a
		mov e_late+x, a
		ret

; give: the effect of slot X is over, or shall be: its voice falls silent and goes back. A slot that is free already stays so. Changes A. Keeps X, Y
give:		mov a, e_voice+x
		bmi give1
		call !hush
		mov a, #0x80
		mov e_voice+x, a
		dec taken
		bbs mode.1, give1	; (while the song stands its voices wait for it)
		mov a, e_bit+x
		tset !ending
give1:		ret

; shelve: voice X (x 16): what the chip has goes into its record, and it falls silent. The bits in `lent` and `ours` are the caller's. Changes A, X,
; Y
shelve:		mov a, #0x80
		mov LENT+x, a
		mov 0xf2, x
		mov y, #8
		bbc mode.2, shelve1
		mov y, #6		; (the volumes in the chip are not the song's own now: the record has them)
		inc x
		inc x
		mov 0xf2, x
shelve1:	mov a, 0xf3
		mov V+x, a
		inc x
		inc 0xf2
		dbnz y, shelve1
		mov a, 0xf3		; the envelope by now
		mov H_LEVEL-8+x, a
		mov a, V-8+6+x
		and a, #31
		bne shelve2
		mov a, V-8+6+x		; under its hold, though nothing makes it softer: it still rises, and does so while it is away. (../convert/strokes.py writes no sustain rate before it is up)
		call !hold
		clrc
		sbc a, H_LEVEL-8+x
		bcc shelve2
		mov a, H_LEVEL-8+x
		or a, #0x80
		mov H_LEVEL-8+x, a
shelve2:
		mov a, #0x80		; half of the way to its next level. H_PART: any part of a level more; and if it rises a step that is long past, so that `age` does not take it for one that has only just begun
		mov H_AGE-8+x, a
		eor a, clock
		mov H_PART-8+x, a
		mov a, 0xf2
		dec a
; hush: A = voice x 16 + 7: silent in 2 ms. Keeps X, Y
hush:		mov 0xf2, a
		mov 0xf3, #FALL
		dec 0xf2
		dec 0xf2
		mov 0xf3, #0
		ret

; age, 4: the note that is held under an effect goes on falling, by its own rate: one slot looks in each step, so each of them every 8 ms
; age_v: the same for one voice. In: X = its number x 16 + 7. Changes A, Y, word. Keeps X
age:		mov a, clock
		and a, #3
		mov x, a
		mov a, e_voice+x
		bmi age_out
		mov x, a		; from here on X = voice x 16 + 7
age_v:		mov a, H_LEVEL-7+x
		bpl age_v1
		mov a, clock		; it rises
		setc
		sbc a, H_PART-7+x
		cmp a, #YOUNG
		bcc age_out		; it has only just begun: if the effect ends now, it begins once more
		mov a, V-7+5+x		; a quarter of the way at a time
		bpl age_gain
		asl a
		and a, #0x1e
		or a, #1
		cmp a, #22
		bcs age_up		; that quick: it is up by now
		call !age_by
		bcc age_out
		mov a, H_LEVEL-7+x
		adc a, #0x20 - 1	; (the carry is set)
		bcs age_up
age_3:		mov H_LEVEL-7+x, a
age_out:	ret
age_v1:		mov a, V-7+5+x
		bmi age_adsr1
age_gain:	mov a, V-7+7+x		; a fixed level
		bpl age_3
		asl H_LEVEL-7+x		; or it moves, from where it was: without the mark that it rises in an attack
		lsr H_LEVEL-7+x
		cmp a, #0xc0
		bcs age_out		; it rises: it goes on doing so from this level when it is back
		bra age_falls
; hold: In: A = the second byte of an envelope. Out: A = the level that it holds, 15 to 127. Keeps X, Y
hold:		and a, #0xe0		; the level that an envelope holds
		lsr a
		or a, #0x0f
		ret
; age_by: In: A = a rate, 0 to 21, X as for age_v. Out: carry set = the time for the next loss at this rate has come. Changes A, Y. Keeps X
age_by:		mov y, a		; (comes with the carry clear)
		mov a, !speed+y
		adc a, H_AGE-7+x
		mov H_AGE-7+x, a
		ret

age_up:		mov a, #127		; at the top
		mov H_LEVEL-7+x, a
age_adsr1:	mov a, V-7+6+x
		call !hold
		mov word, a
		cmp a, H_LEVEL-7+x
		bcc age_decay
		mov a, V-7+6+x
age_falls:	mov word, #0
		and a, #31
		beq age_out
; It falls, at the rate A, down to the level `word`
age_1:		cmp a, #22
		bcs age_quick
		call !age_by
		bcc age_out
		mov a, #22		; 15/16 of it
; Rates of 22 and more: several losses in 8 ms
age_quick:	mov y, a		; what is left of it after 8 ms
		mov a, !quick-22+y
		mov y, a
		mov a, H_LEVEL-7+x
		adc a, #8 - 1		; (the chip takes away level / 256 and rounds it up: that is the way to 8 under silence. The carry is set)
		mul ya
		adc a, H_PART-7+x	; (and clear)
		mov H_PART-7+x, a
		mov a, y
		adc a, #0
		sbc a, #8 - 1		; (clear)
		bcc age_least
		cmp a, word
		bcs age_3
age_least:	mov a, word
		bra age_3
age_decay:	mov a, V-7+5+x		; above its hold it falls by another rate, 16 and more, and not further than that
		xcn a
		and a, #15
		asl a
		bra age_1

; The note has only just begun under the effect: it begins here, from its beginning
back_n:		call !back_all
		jmp !back_key

; back_1, 8: one of the voices that wait comes back, those with a held note first
back_1:		mov a, bring
		and a, held
		bne back_a
		mov a, bring
		beq back_z
back_a:		mov y, #8
back_b:		dec y
		asl a
		bcc back_b
		mov a, !bits+y
		mov bit, a
		tclr !bring
		mov a, y
		xcn a
		or a, #7
		mov x, a
		mov a, bit
		and a, held
		beq back_c
		call !age_v		; (once more: until it is heard again it takes 8 ms and more)
		mov a, x
		and a, #0x70
		mov x, a
		mov a, H_LEVEL+x
		eor a, #RISES
		or a, H_AGE+x
		beq back_n
		mov a, V+4+x
		cmp a, drums
		bcs back_c
		mov a, V+5+x
		bmi back_j
		mov a, V+7+x		; it fades already, and in another way than `age` knows ($80 to $9F, in even steps): that is no note to come back to
		bpl back_j
		and a, #0x60
		beq back_c
back_j:		mov a, H_LEVEL+x
		bne back_d
back_c:		call !back_all		; nothing is held: all registers at once, for its next note
back_z:		mov a, ending		; those whose effect has ended in this step have their turn in the next one
		tset !bring
		mov ending, #0
		ret

; back_all: the voice `bit` is the song's at once, silent, with all registers
back_all:	mov word+1, #0
		mov a, bit
		jmp !hurry

; back_d: a note is held. The chip can only begin with an attack: so it begins silent, at the note's loop (its number OR 1), with the level of now
; waiting in GAIN; two steps later its envelope goes on from there. X = voice x 16
back_d:		mov a, bit
		mov soon, a
		mov soon_v, x
		call !plain
		mov 0xf2, x
		mov a, #0
		mov 0xf3, a
		inc 0xf2
		mov 0xf3, a
		inc 0xf2
		mov a, V+2+x
		mov 0xf3, a
		inc 0xf2
		mov a, V+3+x
		mov 0xf3, a
		inc 0xf2
		mov a, V+4+x
		or a, #1
		mov 0xf3, a
		inc 0xf2
		mov y, #0x80		; a note that still rises: the slowest attack, so that it is still in it when its own comes back, and goes on rising from its level
		mov a, H_LEVEL+x
		bmi back_i
		mov a, V+6+x
		call !hold
		mov word, a
		mov y, #0x8f		; any other: the quickest, to have it behind the envelope
back_i:		mov 0xf3, y
		inc 0xf2
		mov a, word		; has it fallen to its hold already? Then the envelope shall stand behind the hold (a hold of 7 is reached at once), otherwise in front of it
		cmp a, H_LEVEL+x
		mov a, V+6+x
		bcc back_e
		or a, #0xe0
back_e:		mov 0xf3, a
		inc 0xf2
		mov a, H_LEVEL+x
		and a, #0x7f
		mov 0xf3, a
back_key:	mov a, bit
		mov y, #0
		call !key
		set1 mode.3
		jmp !back_z

; back_2, 2: the voice that began two steps ago is loud again, and the one of the last step moves up from `soon` to `second`
back_2:		mov a, second
		beq back_shift
		mov x, second_v
		and a, held
		bne back_k
		mov a, second		; its note has ended meanwhile: it is never heard. It falls silent, and all its registers come in its next turn (a fall from here could last into the next note)
		tset !ending
		mov a, x
		or a, #7
		call !hush
		bra back_shift
back_k:		mov a, x
		or a, #5
		mov 0xf2, a
		mov 0xf3, #0		; the envelope off: the level in GAIN takes over within two samples (64 cycles). `itself` needs 78 to come to it again: then the envelope goes on from there
		mov a, second
		tclr !lent
		tset !ours
		call !itself		; (the sample's own number only counts at the next key; the pitch may have moved)
		call !lend
back_shift:	movw ya, soon		; (and soon_v)
		movw second, ya
		mov soon, #0
		mov a, second
		bne back_g
		clr1 mode.3
back_g:		ret

; hurry: the voices A are the song's at once, with all their registers, silent until their next note. word+1 = other keys that go up in this moment
hurry:		mov walk, a
		call !forget
		tclr !lent
		tset !ours
		or a, word+1		; the key up first: an envelope that stands in an attack must not go on with it
		mov 0xf2, #0x5c
		mov 0xf3, a
		call !plain
		mov x, #0x70
hurry1:		asl walk
		bcc hurry3
		call !itself
hurry3:		mov a, x
		setc
		sbc a, #0x10
		mov x, a
		bcs hurry1
		jmp !lend

; itself: voice X (x 16) gets all registers out of its record, and is the song's. Changes A, Y. Keeps X
itself:		inc x
		inc x
		mov 0xf2, x
		mov y, #6
itself1:	mov a, V+x
		mov 0xf3, a
		inc x
		inc 0xf2
		dbnz y, itself1
		mov a, #0
		mov LENT-8+x, a
		mov a, x
		and a, #0x70
		mov x, a
		jmp !volume		; the volumes last: a voice on its way back is only silent by them

; plain: the voices A have their samples, not the chip's noise. Keeps A, X, Y
plain:		tclr !noise
; non: tells the chip which voices have the noise. Keeps A, X, Y
non:		mov 0xf2, #0x3d
		mov 0xf3, noise
		ret

; forget: the voices A do not wait for their return any more. Keeps A, X, Y
forget:		tclr !ending
		tclr !bring
		tclr !soon
		tclr !second
		ret

; slots_: Out: A = the voices that effects have. Changes X, Y
slots_:		mov x, #3
		mov a, #0
slots1:		mov y, e_voice+x
		bmi slots2
		or a, e_bit+x
slots2:		dec x
		bpl slots1
		ret

; The message PAUSE: the song stands, its voices are silent, their registers wait in the records. Effects go on
rest_all:	bbs mode.1, rest3
		mov a, second		; those on their way back turn round: their records are right, but in the chip they are silent only by their volumes, and would be heard later, when those come
		beq rest0
		mov a, second_v
		or a, #7
		call !hush
rest0:		mov a, soon
		beq rest_
		mov a, soon_v
		or a, #7
		call !hush
rest_:		set1 mode.1
		mov a, #0xff
		call !forget
		mov walk, ours
		mov x, #0x70
rest1:		asl walk
		bcc rest2
		push x
		call !shelve
		pop x
rest2:		mov a, x
		setc
		sbc a, #0x10
		mov x, a
		bcs rest1
		mov lent, #0xff
		mov ours, #0
rest3:		jmp !to_lend

; The message RESUME: whoever is not lent to an effect waits for his turn to come back
wake_all:	bbc mode.1, wake1
		clr1 mode.1
		call !slots_
		eor a, #0xff
		and a, lent
		mov bring, a
wake1:		jmp !look
