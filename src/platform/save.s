; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Saved games in battery memory: two copies of every block, each with a mark, two sums and a counter.
;
; Rules:
; - The game never touches the 8 KB itself. It fills SAVE_IMAGE from offset SAVE_STAGE (settings: SETTINGS_LAST_SLOT)
;   on, and reads it back from there.
; - Saving is spread over many steps: save_start once, then save_step every frame, or more often, until it says "finished".
; - A copy's mark goes away before anything else is written and comes back last. So a half-written copy never counts.
; - The copy that does not count, or the older one, is written first. The other one follows in the next step.
; - The memory is write-protected except inside write_copy, save_erase, unlock and lock. Nobody else writes to CBWE.
; - Who loads a game with a damaged copy writes that one again. The next step, or whoever needs the variables first, reads it back and says in save_mended how it is.
; - All routines share the variables below. So those that look at a block, load or erase first finish a save that still
;   runs (save_finish); only save_start refuses, because a new save needs SAVE_IMAGE.
;
; All routines: SA-1, A/X/Y 16 bits, direct page $3000, data bank 0. They change A, X and Y.
.include "platform.inc"
.include "snes.inc"
.include "save.inc"

.segment "SAVERAM"			; Kept from one step to the next
save_state:	.res 2			; Step that comes next, times 2; 0 = nothing to do
save_good:	.res 2			; Of the block looked at last: bit 0 = copy A is whole, bit 1 = copy B is whole
save_count:	.res 2			; Its counter: number of saves; 0 = no copy is whole
save_best:	.res 2			; Offset of the copy that counts
save_result:	.res 2			; Of the last save: 0 = at least one of the two copies was read back whole, 1 = none: this memory does not keep data
save_first:	.res 2			; Offset of the copy to write first
save_a:		.res 2			; Offset of copy A
save_size:	.res 2			; Bytes in the block

.segment "BWREST1" : far
save_mended:	.res 2			; Of a saved game's copy that was written again: MENDED_WHOLE or MENDED_FAILED once it has been read back. Whoever tells of it makes it 0

.segment "SAVEDP"			; Only during a call
save_end:	.res 2
save_sum1:	.res 2
save_sum2:	.res 2
save_other:	.res 2			; Counter of copy B

.segment "CODE"
.a16
.i16

block_offset:	.word SAVE_FIRST, SAVE_FIRST + 2 * SAVE_SIZE, SAVE_FIRST + 4 * SAVE_SIZE, 0
block_size:	.word SAVE_SIZE, SAVE_SIZE, SAVE_SIZE, SETTINGS_SIZE

; save_finish: does all steps that a running save still has, at once: up to 83 % of a frame. Without a running save it does
; nothing. Call it before SAVE_IMAGE is filled again while a save may still run. Keeps A.
save_finish:
	pha
:
	jsr save_step
	bcs :-
	pla
	rts

; save_look: is there a saved game, and which copy counts? Finishes a running save first.
; In: A = KIND_... Out: carry set = yes; save_good, save_count, save_best.
save_look:
	jsr save_finish
	jsr set_block
	jsr look_a
	jsr look_b
	lda save_good
	cmp #1				; Carry set when a copy is whole
	rts

; save_load: brings a block into SAVE_IMAGE. Finishes a running save first. If only one copy is whole, writes the other one
; again. In: A = KIND_... Out: carry set = done; clear = there is no saved game, and nothing has changed.
; save_good tells what was found, before the repair.
save_load:
	jsr save_look
	bcs save_take
	rts

; save_take: the second half of save_load, for whoever has called save_look for the same block in this frame and found a game: both sums
; of both copies take 50,800 cycles, and a frame that also loads a room has no time for them twice. Out: carry set.
; A game's copy that was written again is read back in a step of its own (step_proof), so this frame has no more to do for it.
save_take:
	ldx save_best
	ldy #.loword(SAVE_IMAGE)
	lda save_size
	dec
	phb
	mvn #SAVE_BANK, #SAVE_BANK
	plb
	lda save_good
	cmp #3
	beq @whole
	ldx save_first
	jsr write_copy
	lda save_size
	cmp #SAVE_SIZE
	bne @whole			; the settings: nobody is told of them
	lda #SAVE_PROOF
	sta save_state
@whole:
	sec
	rts

; save_start: begins to save SAVE_IMAGE. In: A = KIND_... Out: carry set = refused, a save is still running.
; SAVE_IMAGE must not change until the save is finished: save_state = 0, or after save_finish.
save_start:
	ldx save_state
	bne @refused
	jsr set_block
	lda #2
	sta save_state
	clc
	rts
@refused:
	sec
	rts

; save_step: one step of a running save. Call it once per frame. Out: carry set = still running.
save_step:
	ldx save_state
	beq @idle
	jsr (steps - 2,x)
	ldx save_state
	inx
	inx
	cpx #steps_end - steps + 2
	bcs @finished
	stx save_state
	sec
	rts
@finished:
	stz save_state
@idle:
	clc
	rts

; Each step: near; A, X, Y are lost. It finds and leaves its results in the variables at the head of this
; file, for a step may come a frame later than the one before it
steps:
	.addr look_a			; Which copy counts?
	.addr step_head
	.addr step_sum
	.addr step_first
	.addr step_second
	.addr look_a			; Are the copies there now?
	.addr step_judge
steps_end:
	.addr step_proof		; Not one of a save's: the only step behind a repaired copy
SAVE_PROOF = steps_end - steps + 2	; save_state while it waits

; Second half of the look, then the start of the new block: mark, version, a counter one higher
step_head:
	jsr look_b
	lda save_count
	inc
	sta f:SAVE_IMAGE + SAVE_COUNTER
	lda #SAVE_VERSION_VALUE
	sta f:SAVE_IMAGE + SAVE_VERSION
	lda #SAVE_MAGIC_VALUE
	sta f:SAVE_IMAGE + SAVE_MAGIC
	rts

step_sum:
	ldx #.loword(SAVE_IMAGE)
	jsr sum_block
	lda <save_sum1
	sta f:SAVE_IMAGE + SAVE_SUM1
	lda <save_sum2
	sta f:SAVE_IMAGE + SAVE_SUM2
	rts

; The copy of a saved game that does not count, or the older one. The settings say which game was used last, and whoever presses RESET just behind a save must
; find the list's hand on it. So their older copy is made ready here with this game's number, and both get their marks one after the other: before that
; moment the old game and the old number count, after it the new ones. (What calls this may still save the settings afterwards; that brings the other copy.)
; Without a whole copy of the settings nothing is known of them, and nothing is written: files.s has them written before the first game.
step_first:
	lda save_size
	cmp #SETTINGS_SIZE
	bne :+
	ldx save_first
	jmp write_copy
:
	lda save_a
	pha
	lda save_first
	pha
	lda #KIND_SETTINGS
	jsr set_block
	jsr look_a
	jsr look_b
	ldy #$FFFF			; no copy to mark
	lda save_good
	beq @ready
	lda 3,s				; the game's place
	ldx #KIND_SLOT_3 * 2
:
	cmp f:block_offset,x
	beq :+
	dex
	dex
	bne :-
:
	txa
	lsr
	ldx save_best
	cmp f:SAVE_AREA + SETTINGS_LAST_SLOT,x
	beq @ready			; they say so already
	pha
	jsr unlock
	ldx save_first
	phx
	lda #0
	sta f:SAVE_AREA + SAVE_MAGIC,x
	ldx save_best
	ldy save_first
	inx
	inx
	iny
	iny
	lda #SETTINGS_SIZE - 3		; bytes without the mark, minus 1
	phb
	mvn #SAVE_BANK, #SAVE_BANK
	plb
	plx
	pla
	sta f:SAVE_AREA + SETTINGS_LAST_SLOT,x
	lda f:SAVE_AREA + SAVE_COUNTER,x
	inc
	sta f:SAVE_AREA + SAVE_COUNTER,x
	phx
	jsr sum_block
	plx
	lda <save_sum1
	sta f:SAVE_AREA + SAVE_SUM1,x
	lda <save_sum2
	sta f:SAVE_AREA + SAVE_SUM2,x
	jsr lock
	txy
@ready:
	plx				; the game again
	stx save_first
	pla
	sta save_a
	lda #SAVE_SIZE
	sta save_size
	phy
	jsr write_copy
	plx
	bmi :+
	jsr unlock
	lda #SAVE_MAGIC_VALUE
	sta f:SAVE_AREA + SAVE_MAGIC,x
	jmp lock
:
	rts

step_second:				; The other one of the two offsets
	lda save_a
	asl
	clc
	adc save_size
	sec
	sbc save_first
	tax
	jmp write_copy

step_judge:
	lda f:SAVE_IMAGE + SAVE_COUNTER
	pha
	jsr look_b
	pla
	ldx #1				; one whole copy with the new number is the saved game: it loads, and the next look at it repairs the other one or says that it cannot
	cmp save_count
	bne :+
	lda save_good
	beq :+
	dex
:
	stx save_result
	rts

; step_proof: is the copy that save_take has written again there now, with the counter of the one that counts? It only reads.
step_proof:
	ldx save_first
	jsr check_copy
	bcc @failed
	cmp save_count
	bne @failed
	lda #MENDED_WHOLE
	bra :+
@failed:
	lda #MENDED_FAILED
:
	cmp save_mended			; of two that nobody has told of yet the worse one
	bcc :+
	sta save_mended
:
	rts

; save_erase: makes a block empty. Finishes a running save first. In: A = KIND_...
; The copy that counts goes last: when the power goes between the two, the block is as it was, and never an older game.
save_erase:
	jsr save_look
	jsr unlock
	ldx save_first
	lda #0
	sta f:SAVE_AREA + SAVE_MAGIC,x
	lda save_a			; the other one of the two, as in step_second
	asl
	clc
	adc save_size
	sec
	sbc save_first
	tax
	lda #0
	sta f:SAVE_AREA + SAVE_MAGIC,x
	jmp lock

; set_block: In: A = KIND_... Out: save_a, save_size.
set_block:
	asl
	tax
	lda f:block_offset,x
	sta save_a
	lda f:block_size,x
	sta save_size
	rts

; look_a, look_b: check the copies of the block one after the other. Out, after look_b: save_good, save_count, save_best,
; save_first.
look_a:
	stz save_good
	stz save_count
	ldx save_a
	stx save_best
	stx save_first
	jsr check_copy
	bcc :+
	sta save_count
	inc save_good
	lda save_a			; A counts, so B is written first
	clc
	adc save_size
	sta save_first
:
	rts

look_b:
	stz <save_other
	lda save_a
	clc
	adc save_size
	tax
	jsr check_copy
	bcc @done
	sta <save_other
	lda save_good
	ora #2
	sta save_good
	cmp #2
	beq @b_counts			; A is damaged
	lda <save_other			; Both are whole: B counts if its counter is ahead. It may have passed $FFFF
	sec
	sbc save_count
	beq @done
	bmi @done
@b_counts:
	lda <save_other
	sta save_count
	lda save_a
	sta save_first
	clc
	adc save_size
	sta save_best
@done:
	rts

; check_copy: is this copy whole? In: X = its offset, save_size. Out: carry set = yes, A = its counter.
check_copy:
	lda f:SAVE_AREA + SAVE_MAGIC,x
	cmp #SAVE_MAGIC_VALUE
	bne @bad
	lda f:SAVE_AREA + SAVE_VERSION,x
	cmp #SAVE_VERSION_VALUE
	bne @bad
	phx
	jsr sum_block
	plx
	lda <save_sum1
	cmp f:SAVE_AREA + SAVE_SUM1,x
	bne @bad
	lda <save_sum2
	cmp f:SAVE_AREA + SAVE_SUM2,x
	bne @bad
	lda f:SAVE_AREA + SAVE_COUNTER,x
	sec
	rts
@bad:
	clc
	rts

; sum_block: adds up all words from SAVE_SUMMED to the end of a block, and adds up that sum after each word.
; In: X = offset of the block in the bank, save_size. Out: save_sum1, save_sum2.
; The loop starts at an even address: the SA-1 fetches ROM two bytes at a time, and an odd start costs 2.5 % more.
	.align 2
	.byte 0				; Never executed: it makes the loop's address even
sum_block:
	txa
	clc
	adc save_size
	sta <save_end
	txa
	clc
	adc #SAVE_SUMMED
	tax
	stz <save_sum1
	stz <save_sum2
	phb
	pea SAVE_BANK << 8 | SAVE_BANK
	plb
	plb
@word:
	.assert (@word - sum_block) & 1 = 1, error, "the loop must start at an even address"
	lda a:0,x
	clc
	adc <save_sum1
	sta <save_sum1
	clc
	adc <save_sum2
	sta <save_sum2
	inx
	inx
	cpx <save_end
	bne @word
	plb
	rts

; write_copy: near. SAVE_IMAGE into a copy. In: X = offset of the copy, save_size. Changes A, Y. The mark goes first and comes last, so the
; copy counts only when all of it is there.
write_copy:
	jsr unlock
	lda #0
	sta f:SAVE_AREA + SAVE_MAGIC,x
	phx
	txy
	iny
	iny
	ldx #.loword(SAVE_IMAGE) + 2
	lda save_size
	sec
	sbc #3				; Bytes without the mark, minus 1
	phb
	mvn #SAVE_BANK, #SAVE_BANK
	plb
	plx
	lda #SAVE_MAGIC_VALUE
	sta f:SAVE_AREA + SAVE_MAGIC,x
	; On into lock

; unlock, lock: write protection of the saved games off and on. They keep X and Y. Change A.
lock:
	lda #$0000
	bra set_cbwe
unlock:
	lda #$0080
set_cbwe:
	sep #$20
	.a8
	sta CBWE
	rep #$20
	.a16
	rts

fsave_look:	jsr save_look
		rtl
fsave_load:	jsr save_load
		rtl
fsave_take:	jsr save_take
		rtl
fsave_start:	jsr save_start
		rtl
fsave_step:	jsr save_step
		rtl
fsave_finish:	jsr save_finish
		rtl
fsave_erase:	jsr save_erase
		rtl
