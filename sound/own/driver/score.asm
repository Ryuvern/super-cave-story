; Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
;
; Our sound driver, part 3 of 4: sound effects that lie in the sound memory as scores (../effects/score.py writes and reads them).
; An order is one byte, what x 32 + n, then its values; n = steps to the next order. Four slots, X = 0 to 3.
;
; The orders o_xxx are reached through the table `orders`, with X and A free, `slot` = the slot, p = the order's address, Y = 1: its first value is
; [p]+y. Each leaves X = the slot and Y behind its values, and goes to o_done.

; 5: every slot moves its level and its pitch and reads its orders when they are due. 6: the keys of all effects that begin go down together
effects_step:	mov x, #3
s_slot:		mov a, e_voice+x
		bmi s_next
		mov 0xf2, a
		mov a, e_sl+x
		or a, e_sh+x
		beq s_flat
		mov a, e_ll+x
		clrc
		adc a, e_sl+x
		mov e_ll+x, a
		mov a, e_lh+x
		adc a, e_sh+x
		mov e_lh+x, a
		mov 0xf3, a
s_flat:		mov a, e_bl+x
		or a, e_bh+x
		beq s_even
		mov a, 0xf2
		and a, #0xf2
		mov 0xf2, a
		mov a, e_tl+x
		clrc
		adc a, e_bl+x
		mov e_tl+x, a
		mov 0xf3, a
		mov a, e_th+x
		adc a, e_bh+x
		mov e_th+x, a
		inc 0xf2
		mov 0xf3, a
s_even:		dec e_wait+x
		beq s_orders
s_next:		dec x
		bpl s_slot
		mov a, keys
		beq s_none
		mov y, #0		; the song's own keys have stood for more than 64 cycles by now
		call !key
		mov x, #3		; only now their volume and their level: what sounded on the voice before must not be heard with them
s_loud:		mov a, e_bit+x
		and a, keys
		beq s_loud1
		mov a, e_voice+x
		and a, #0xf0
		mov 0xf2, a
		mov a, e_vol+x
		mov 0xf3, a
		inc 0xf2
		mov 0xf3, a
		mov a, e_voice+x
		mov 0xf2, a
		mov a, e_lh+x
		mov 0xf3, a
s_loud1:	dec x
		bpl s_loud
		mov keys, #0
s_none:		ret

; END: the effect is over
o_end:		call !give
		bra s_next
; An order is due for slot X
s_orders:	mov a, e_lh+x
		cmp a, #FRESH
		bne s_orders1
		mov a, e_voice+x	; it has not begun yet: does the voice still sound? (after a key-up that takes 8 ms, whatever GAIN says)
		inc a
		mov 0xf2, a
		mov a, 0xf3
		and a, #0x78		; (24 dB under full: a fall of one step can be so far from its end)
		beq s_orders1
		inc e_wait+x
		bra s_next
s_orders1:	mov slot, x
		mov a, e_pl+x
		mov y, e_ph+x
		movw p, ya
o_next:		mov y, #0
		mov a, [p]+y
		beq o_end
		inc y
		push a
		and a, #31
		mov e_wait+x, a
		pop a
		xcn a
		and a, #14
		mov x, a
		jmp [!orders+x]
; n = 1 to 30: only the time until the next order; n = 31: LOOP
o_wait:		mov x, slot
		mov a, e_wait+x
		cmp a, #31
		bne o_done
		mov a, [p]+y		; LOOP
		mov word, a
		inc y
		mov a, [p]+y
		mov word+1, a
		movw ya, p
		subw ya, word
		movw p, ya
		bra o_next
; SLOPE
o_slope:	mov x, slot
		mov a, [p]+y
		mov e_sl+x, a
		inc y
		mov a, [p]+y
		mov e_sh+x, a
		inc y
		bra o_done
; LEVEL and PITCH, PITCH
o_both:		call !level
o_pitch:	mov x, slot
		mov a, e_voice+x
		and a, #0xf2
		mov 0xf2, a
		mov a, [p]+y
		mov e_tl+x, a
		mov 0xf3, a
		inc 0xf2
		inc y
		mov a, [p]+y
		mov e_th+x, a
		mov 0xf3, a
		inc y
		mov a, #0
		mov e_bl+x, a
		mov e_bh+x, a
		bra o_done
; BEND
o_bend:		mov x, slot
		mov a, [p]+y
		mov e_bl+x, a
		inc y
		mov a, [p]+y
		mov e_bh+x, a
		inc y
		bra o_done
; LEVEL
o_level:	call !level
; Behind every order: p goes on by its bytes, and if the next one is due at once it follows. At last the level goes to the chip, but for an effect
; that begins in this step: that one is still silent
o_done:		mov a, y
		mov y, #0
		addw ya, p
		movw p, ya
		mov e_pl+x, a
		mov e_ph+x, y
		mov a, e_wait+x
		beq o_next
		mov a, e_bit+x
		and a, keys
		bne s_next2
		mov a, e_voice+x	; its level into the chip
		mov 0xf2, a
		mov a, e_lh+x
		mov 0xf3, a
s_next2:	jmp !s_next
; SAMPLE: a sample, or the chip's noise
o_sample:	mov x, slot
		mov a, e_bit+x
		tclr !noise
		mov a, [p]+y
		cmp a, #0xe0
		bcs o_noise
		mov word, a
o_source:	mov a, e_voice+x
		and a, #0xf4
		mov 0xf2, a
		mov 0xf3, word
		call !non
		inc y
		bra o_done
o_noise:	and a, #31		; the chip's noise with this clock
		or a, still
		mov 0xf2, #0x6c
		mov 0xf3, a
		mov a, e_bit+x
		tset !noise
		mov word, #0		; under it silence goes round: a sample that ends would end the noise too
		bra o_source
; BEGIN: the key goes down at the end of effects_step
o_begin:	mov x, slot
		mov a, e_bit+x
		tset !keys
		bra o_done
; level: the order's value is the slot's level, and it stands still. Out: X = slot, Y behind the value. Changes A
level:		mov x, slot
		mov a, [p]+y
		mov e_lh+x, a
		inc y
		mov a, #0
		mov e_ll+x, a
		mov e_sl+x, a
		mov e_sh+x, a
		ret
