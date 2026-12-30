; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 140
; NAME toroko_frenzied
; BANK 4
; BETWEEN x=wild_rest_x y=wild_rest_y
; Toroko who has eaten the red flower (type 140): she changes, then she throws blocks (141), standing or in a jump, until she is beaten and changes
; back. The original's 0x442BF0. Where: the Sand Zone Storehouse; the script makes her, and she is alone in her room with the blocks and the flowers
; (142).
; States: 0 to 3 she changes; 10 and 11 stands; 20 to 26 the jump: crouches, leaps, rises, holds the block, throws, comes down, slides; 50 to 52 a
; block from where she stands: lifts, holds, flings; 100 to 106 beaten: hurt, drops, lies, sits, changes back, is small, looks and falls down; 140
; and 141 fades away. e_timer = steps in this state, in 11 steps left, e_animtimer = steps of this picture.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "marks.inc"
.include "shared_between.inc"
OWN_FIELDS
OWN "wild_rest_x", 2
OWN "wild_rest_y", 2
.include "shared_far.inc"
.include "shared_moves.inc"
.include "shared_gaudi.inc"
WILD_FALL	= POS($20)
WILD_FASTEST	= POS($5FF)
TOROKO_LEAPS	= POS($200)
TOROKO_FIREBALLS = 3			; she jumps from more than so many
TOROKO_NINTH	= 7282			; 65538 / 9
WEAPON_FIREBALL	= 3			; as the original counts the weapons

; TOROKO_COUNTS: one more step in this state: goes on behind it when these were more than `steps`, else to `not_yet`
; Changes: A.
.macro TOROKO_COUNTS steps, not_yet
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(steps) + 1
	FAR_BCC not_yet
.endmacro
; TOROKO_NOW: this state and this picture from now on. Changes A.
.macro TOROKO_NOW state, frame
	lda #state
	sta e_state
	lda #frame
	sta e_frame
	PICTURE_CHANGED
.endmacro

	ROUTINE toroko_frenzied
	FLIES_BEGINS e_wild_rest_x, e_wild_rest_y
	lda e_state
	cmp #11
	FAR_BNE @others
@stands:
	FACE_QUOTE DIR_RIGHT
	lda e_animtimer
	inc a
	cmp #TIME(4) + 1
	bcc @same
	lda e_frame
	eor #1
	sta e_frame
	PICTURE_CHANGED
	lda #0
@same:	sta e_animtimer
	lda e_timer
	beq @decides
	dec e_timer
@asks:	lda f:missile_bursting		; from these she jumps away
	bne @jumps
	lda f:FAR_SHOTS_OF + 2 * WEAPON_FIREBALL
	cmp #TOROKO_FIREBALLS + 1
	bcc @falls
	bra @jumps
@decides:
	lda #100			; random(0, 99): a jump or a block from where she stands
	jsr random_below
	lsr a
	lda #50
	bcc @is
@jumps:	lda #20
@is:	sta e_state
@falls:	FALL_HOLDS WILD_FALL, WILD_FASTEST
	lda e_xspeed
	beq :+
	MOVE_BY_A e_x
:	jmp @finish

@others:				; 0 to 26, 50 to 52, 100 to 106, 140 and 141: the script gives her 2, 10, 20, 100 and 140
	cmp #27
	bcc @goes
	cmp #100
	bcs @beaten
	sbc #50 - 1			; carry is clear
	cmp #3
	FAR_BCS @falls
	adc #27
	bra @goes
@beaten:
	cmp #140
	bcs @fades
	sbc #100 - 1
	cmp #7
	FAR_BCS @falls
	adc #30
	bra @goes
@fades:	sbc #140
	cmp #2
	FAR_BCS @falls
	adc #37
@goes:	asl a
	tax
	jmp (@ways,x)
; One entry for each state, ten in a row where they begin with 0 or 10
@ways:	.addr @begins, @small, @changes, @big, @falls, @falls, @falls, @falls, @falls, @falls
	.addr @stops, @stands, @falls, @falls, @falls, @falls, @falls, @falls, @falls, @falls
	.addr @crouches, @leaps, @rises, @holds, @throws, @comes_down, @slides
	.addr @lifts, @lifted, @flings
	.addr @hurt, @drops, @lies, @sits, @changes_back, @small_again, @looks
	.addr @leaves, @leaving

@stops:	inc e_state			; 10: she stands
	stz e_frame
	PICTURE_CHANGED
	stz e_animtimer
	lda #130 - 20 + 1		; random(20, 130)
	jsr random_below
	clc
	adc #TIME(20)
	sta e_timer
	lda e_xspeed
	beq :+
	stz e_xspeed
	HOLD_BY_SPEED
:	jmp @stands

; ---- The jump
@crouches:
	TOROKO_NOW 21, 2
	stz e_timer
@leaps:
	TOROKO_COUNTS 10, @falls
	TOROKO_NOW 22, 3
	stz e_timer
	lda #.loword(-POS($5FF))
	sta e_yspeed
	ldx #TOROKO_LEAPS
	lda e_dir
	cmp #DIR_LEFT
	bne :+
	ldx #.loword(-TOROKO_LEAPS)
:	stx e_xspeed
	HOLD HOLD_ACROSS | HOLD_DOWN
	jmp @falls
@rises:
	TOROKO_COUNTS 10, @falls
	TOROKO_NOW 23, 6
	stz e_timer
	jsr @block
	jmp @falls
@holds:
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(30) + 1
	bcc @turns
	TOROKO_NOW 24, 7		; the block sees this state and flies off
	stz e_timer
@turns:	FACE_QUOTE DIR_RIGHT
	jmp @falls
@throws:
	TOROKO_COUNTS 3, @falls
	TOROKO_NOW 25, 3
	jmp @falls
@comes_down:
	bit e_touch
	FAR_BPL @falls
	lda #26
	jsr @lands
	jmp @falls
@slides:
	SLIDES SLIDES_8_LOSES_50, SLIDES_8_ROUNDS_50
	TOROKO_COUNTS 20, @falls
	TOROKO_NOW 10, 0
	jmp @falls

; ---- A block from where she stands
@lifts:	TOROKO_NOW 51, 4
	stz e_timer
	jsr @block
@lifted:
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(30) + 1
	bcc @watches
	TOROKO_NOW 52, 5		; the block sees this state and flies off
	stz e_timer
@watches:
	jmp @turns
@flings:
	TOROKO_COUNTS 3, @falls
	TOROKO_NOW 10, 0
	jmp @falls

; ---- Before the fight
@begins:
	TOROKO_NOW 1, 9
	stz e_timer
	BITS_OFF BIT_TALK_EVENT
@small:
	TOROKO_COUNTS 50, @falls
	TOROKO_NOW 2, 8
	stz e_timer
	jmp @falls
@changes:
	jsr @flickers
	TOROKO_COUNTS 50, @falls
	TOROKO_NOW 3, 0
	stz e_timer
	jmp @falls
@big:
	TOROKO_COUNTS 50, @falls
	lda #10
	sta e_state
	BITS_ON BIT_SHOOTABLE
	jmp @falls

; ---- Beaten
@hurt:	TOROKO_NOW 101, 3
	BITS_OFF BIT_SHOOTABLE
	stz e_damage
	ldx #8
	jsr @smoke
@waits:
@smokes:
	lda e_timer
	sta FACTOR_1
	lda #TOROKO_NINTH
	sta FACTOR_2
	nop
	nop
	lda PRODUCT			; timer * 65538 / 9: only for 9, 18 and so on less than a ninth is left
	cmp #TOROKO_NINTH
	FAR_BCS @falls
	ldx #1
	jsr @smoke
	jmp @falls
@drops:	bit e_touch
	bpl @waits
	lda #102
	jsr @lands
	jmp @smokes
@lies:	SLIDES SLIDES_8_LOSES_50, SLIDES_8_ROUNDS_50
	TOROKO_COUNTS 50, @smokes
	TOROKO_NOW 103, 10
	bra @next
@sits:
	TOROKO_COUNTS 50, @smokes
	TOROKO_NOW 104, 9
@next:	stz e_timer
	jmp @smokes
@changes_back:
	jsr @flickers
	TOROKO_COUNTS 100, @smokes
	TOROKO_NOW 105, 9
	stz e_timer
	jmp @falls
@small_again:
	TOROKO_COUNTS 50, @falls
	TOROKO_NOW 106, 11
	stz e_animtimer
	jmp @falls
@looks:	lda e_frame			; her eyes are clear, then she falls down
	cmp #12
	FAR_BCS @falls
	lda e_animtimer
	inc a
	sta e_animtimer
	cmp #TIME(50) + 1
	FAR_BCC @falls
	stz e_animtimer
	inc e_frame
	PICTURE_CHANGED
	jmp @falls

; ---- She fades away: to be seen in every second step
@leaves:
	inc e_state
	stz e_timer
	SOUND SOUND_TELEPORT
	lda #12
	sta e_frame
@leaving:
	lda e_frame
	cmp #13
	beq @seen
	lda #13
	sta e_frame
	HIDE
	bra @fading
@seen:	lda #12
	sta e_frame
	PICTURE_CHANGED
	SHOW
@fading:
	TOROKO_COUNTS 100, @falls
	ldx #4
	jsr @smoke
	OBJECT_ENDS

; @flickers: the pictures 9 and 10 in turn, big and small. Changes A
@flickers:
	lda e_frame
	inc a
	cmp #11
	bcc :+
	lda #9
:	sta e_frame
	PICTURE_CHANGED
	rts
; @lands: she comes down hard: picture 2, a bang and a quake.
; In:      A = the state that follows.
; Changes: A, X, Y.
@lands:	sta e_state
	stz e_timer
	lda #2
	sta e_frame
	PICTURE_CHANGED
	SOUND SOUND_QUAKE
	QUAKE 20
	rts
; @smoke: X clouds of smoke around her. Changes A, X, Y, t_*, h_*, new_*, o_1.
@smoke:	stx o_1
	NEW_HERE
	ldx o_1
	lda #12
	tay
	jmp smoke_thrown
; @block: makes the block over her head, which finds its place in its first step. Changes A, X, Y, t_*, new_*.
@block:	stz new_x
	stz new_x + 2
	stz new_y
	stz new_y + 2
	stz new_xspeed
	stz new_yspeed
	lda #DIR_LEFT
	sta new_dir
	THIS_HANDLE
	stx new_parent
	MAKE TYPE_TOROKO_BLOCK, 0
	rts
@finish:	FLIES_ENDS e_wild_rest_x, e_wild_rest_y
