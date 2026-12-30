; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The end of an object: smoke, what it leaves, its flag (0x471B80 and what that calls)
; FRAME_CLOCK, CLOUDS_MOST and ENDS_LATER are the switches of the game at 60 steps; without them, in the comparison build, everything happens at once,
; as in the original.
;
; SA-1, A and X 16 bits, DB = 0, D = 0. An object is its handle in X; its record is read with long addresses, so the window may show anything, and
; number_new leaves it at SHOT_BLOCK. A, X, Y are lost unless a line says otherwise. What is made here goes to new_x, new_y; the locals dr_* are lost
; with each call.
.include "shot.inc"
.ifdef CLOUDS_MOST
.import pool_burst, pool_behind	; src/pools
.import cam_x, cam_y		; the picture of the frame before, whole pixels
.endif
.segment "ENGINE"
dr_x		= WS + 12		; 4 bytes: the middle of the smoke
dr_y		= WS + 16
dr_spread	= WS + 20
dr_count	= WS + 22
dr_object	= WS + 26
dr_exp		= WS + 28
dr_amount	= WS + 30
dr_kinds	= WS + 32		; bit 0: the first missile weapon in the list is the Super one; bit 1: the second one

; object_dies: X = object. It becomes type 3 when it shows damage, else it is gone. D = 0. Changes everything
object_dies:
	stx dr_object
	ldy #0
	jsr dies_smokes
	lda f:RECORDS + r_exp,x
	beq @flag
	sta dr_exp
	jsr dies_here
	jsr reward
@flag:
	ldx dr_object
	lda f:RECORDS + r_flag,x
	jsl flag_set
	ldx dr_object
	lda f:RECORDS + r_bits,x
	bpl @gone
	lda f:RECORDS + r_damage_shown,x
	beq :+
	jsr number_new
	ldx dr_object
:	lda #TYPE_GONE
	jmp object_become
@gone:	jmp object_delete

; ---- The same in two halves, for those that a shot killed, in the game (ENDS_LATER, src/join/build.sh). Ten enemies that die in one step are 50,000 of
; a frame's 178,684 cycles, and in the Sand Zone that happens: a polish breaks into ten small ones, and one blast kills them all. So the frame does only
; what it shows: the sound, the flash, the number, and the object is not drawn any more. The rest comes when the frame has been handed over (ends_due,
; src/platform/sa1.s), before the next step. Nobody can tell the difference: a cloud and what an object leaves have no picture before their first
; step, and the scripts, who ask for flags and objects, are the head of the next step.

MANY_DEATHS	= 6		; 60 steps: what dies behind so many others of the same step has no flash of its own: a blast can end twenty at once, and all their smoke comes
DEATHS_LONG	= 120000 / 16	; ... and behind the third one when the last frame took so long
; Ten that die in the frame in which a polish made them, while Quote gathers what the last ones left, are more than two frames can hold (219,000 cycles).
; So behind the first DEATHS_WHOLE of a step the flash and the number come behind the frame too, a frame later than the others', and behind the first
; REWARDS_NOW what an object leaves waits: in each step behind that one REWARDS_NOW more, however long that frame was.
; REWARDS_WAIT at most, any more come at once. No script can hold the game between: ends_due knows by `steps` that the game went on
DEATHS_WHOLE	= 3
DEATHS_BEHIND	= $8000			; in deaths_made: from now on all of them. Also the first ones of a step in a frame of which 57 % are used (sh_clock): two polishes that break in one step, and three
					; dead besides, would else make a frame come late with the highest weapons
REWARDS_NOW	= 2
REWARDS_WAIT	= 8
REWARD_SIZE	= 8
REWARD_EXP	= 0			; and in its two highest bits what reward_drawn has drawn
REWARD_AMOUNT	= $3FFF
REWARD_X	= 2			; 3 bytes
REWARD_Y	= 5			; 3 bytes
.ifdef FRAME_CLOCK
.segment "BWREST2" : far		; and rewards_top (src/engine/list.s): REWARD_SIZE * how many wait. The last one comes first
rewards_step:	.res 2			; `steps` when some were made last
rewards_now:	.res 2			; so many more in this step
rewards:	.res REWARDS_WAIT * REWARD_SIZE
.import rewards_top : far
.segment "ENGINE"
.endif
; object_dies_soon: the first half. X = object, D = 0. Changes everything
object_dies_soon:
	stx dr_object
	lda f:RECORDS + r_sounds,x
	xba
	and #$00FF
	.ifdef CLOUDS_MOST
	jsr sound_once
	.else
	jsr sound_new
	.endif
	.ifdef FRAME_CLOCK
	ldx dr_object
	lda deaths_made
	cmp #DEATHS_WHOLE		; C = 1: the rest of what it shows comes with ends_due
	bcs @queue
	lda a:FRAME_CLOCK		; ... and so it does from here on when 57 % of the frame are used
	cmp #1
	bcs @behind
	inc deaths_made
	.endif
	jsr dies_shows
	clc
	.ifdef FRAME_CLOCK
	bra @queue
@behind:
	lda deaths_made
	ora #DEATHS_BEHIND
	sta deaths_made
	.endif
@queue:	ENTER_LISTS
	stz a:REC + r_shaking,x
	php
	jsr hide_here			; keeps X
	plp
	stz a:REC + r_floor,x
	ldy <ends_last
	lda <ends_first
	bne :+
	stx <ends_first			; ends_due knows by deaths_made whether it has shown its end
	bra @last
:	txa
	adc #0				; bit 0 of a link: who stands there has not shown its end yet
	sta a:REC + r_floor,y
@last:	stx <ends_last
	LEAVE_LISTS
	rts

; dies_shows: the flash and the number of object dr_object. The window shows SHOT_BLOCK. Out: X = dr_object
dies_shows:
	jsr dies_here			; out: X = dr_object
	lda f:RECORDS + r_size,x
	beq @no_flash
	cmp #4
	bcs @no_flash
	.ifdef FRAME_CLOCK
	ldy #MANY_DEATHS + 1		; this one is counted already
	lda a:FRAME_BUSY
	cmp #DEATHS_LONG
	bcc :+
	ldy #DEATHS_WHOLE + 1
:	cpy deaths_made
	bcc @no_flash
	beq @no_flash
	.endif
	lda #EFFECT_FLASH
	ldx #0
	jsr effect_new
	ldx dr_object
@no_flash:
	lda f:RECORDS + r_bits,x
	bpl :+
	lda f:RECORDS + r_damage_shown,x
	beq :+
	jsr number_new
	ldx dr_object
:	rts

; ends_due: the other half, for all of this step. C = 1: this comes so late that the next frame has begun, and with it sh_clock: no smoke now, all of it
; waits for the next steps (pool_burst), and so it does behind a full frame. Any D, DB = 0. Changes everything but D
ends_due:
	.ifdef FRAME_CLOCK
	bcs @late
	lda a:FRAME_CLOCK		; handed over behind the mark: the clock may begin anew while this runs, and then no cloud would wait any more
	beq :+
@late:	stz pool_allow			; pool_waiting sets it anew in each step
:	.endif
	phd
	lda #0
	tcd
	.ifdef FRAME_CLOCK
	jsr pool_behind			; first: what ends here makes smoke, and its first step is the next one's
	.endif
	ENTER_LISTS
	lda <shake_first
	beq :+
	jsr shake_clean			; once for all
:	LEAVE_LISTS
	lda dead_first			; so many that the step left them here (step_sweep, src/engine/list.s): their records first, what the others leave takes some
	beq :+
	jsr list_sweep
:
	.ifdef FRAME_CLOCK
	jsr rewards_come
	.endif
	ldx ends_first
	beq @nobody
	stz ends_first
	.ifdef FRAME_CLOCK
	lda #SHOT_BLOCK
	sta BMAP
	lda deaths_made			; so many have shown theirs in the step
	and #.loword(~DEATHS_BEHIND)
	sta deaths_made
	sec				; nobody has: not the first one either
	beq @one
	.endif
	clc
@one:	stx dr_object
	lda f:RECORDS + r_floor,x
	pha
	.ifdef FRAME_CLOCK
	bcc :+
	lda #SHOT_BLOCK
	sta BMAP
	inc deaths_made
	jsr dies_shows
:	.endif
	jsr dies_here
	ldy #0
	jsr clouds_of_it
	bcs @no_clouds
	.ifdef CLOUDS_MOST
	tay
	jsr pool_burst			; dies_here has set everything else
	.else
	ldy #DIR_LEFT
	jsr clouds
	.endif
@no_clouds:
	ldx dr_object
	lda f:RECORDS + r_exp,x
	beq :+
	sta dr_exp
	jsr dies_here
	.ifdef FRAME_CLOCK
	jsr reward_or_later
	.else
	jsr reward
	.endif
:	ldx dr_object
	lda f:RECORDS + r_flag,x
	jsl flag_set
	ldx dr_object
	lda f:RECORDS + r_bits,x
	bpl @gone
	lda #TYPE_GONE
	jsr object_become
	bra @next
@gone:	jsr object_delete
@next:	pla
	beq @last
	tax
	lsr a				; C = 1: this one has not shown its end yet
	bcc @one
	dex
	bra @one
@last:
	lda dead_first
	beq @nobody
	jsr list_sweep
@nobody:
	.ifdef FRAME_CLOCK
	lda boxes_void			; tiles that changed behind the objects' turn: who stands beside them learns it now instead of at the head of the next step (rest_wake)
	cmp #BOXES_BETWEEN
	bne :+
	jsr void_boxes
	lda #BOXES_TOLD
	sta boxes_void
:	.endif
	pld
	rtl

.ifdef FRAME_CLOCK
; rewards_come: some of those that wait, when the game has made a step. Sets rewards_now
rewards_come:
	lda steps
	cmp f:rewards_step
	bne :+
	lda #0				; the game stands: what ends now has to wait
	sta f:rewards_now
	rts
:	sta f:rewards_step
	lda #REWARDS_NOW
	sta f:rewards_now
@one:	lda f:rewards_now
	beq @done
	lda f:rewards_top
	beq @done
	sec
	sbc #REWARD_SIZE
	sta f:rewards_top
	tax
	lda f:rewards_now
	dec a
	sta f:rewards_now
	lda f:rewards + REWARD_EXP,x
	sta dr_exp
	lda f:rewards + REWARD_X,x
	sta new_x
	lda f:rewards + REWARD_X + 2,x
	jsr @signed
	sta new_x + 2
	lda f:rewards + REWARD_Y,x
	sta new_y
	lda f:rewards + REWARD_Y + 1,x
	xba
	jsr @signed
	sta new_y + 2
	stz new_xspeed
	stz new_yspeed
	stz new_parent
	lda #DIR_LEFT
	sta new_dir
	lda dr_exp			; what it is stands above the amount
	pha
	and #REWARD_AMOUNT
	sta dr_exp
	pla
	asl a
	rol a
	rol a
	and #3
	jsr reward_made
	bra @one
@done:	rts
@signed:
	; A = its lower byte, with its sign
	and #$00FF
	eor #$0080
	sec
	sbc #$0080
	rts
; reward_or_later: `reward` now, when this step may still make one, else a note for one of the next steps. In: dr_exp, new_x, new_y as dies_here leaves them
reward_or_later:
	lda f:rewards_now
	beq :+
	dec a
	sta f:rewards_now
@now:	jmp reward
:	lda f:rewards_top
	cmp #REWARDS_WAIT * REWARD_SIZE
	bcs @now
	adc #REWARD_SIZE		; C = 0
	sta f:rewards_top
	jsr reward_drawn		; now, as in the original, so that what the others draw stays what it was
	lsr a
	ror a
	ror a
	ora dr_exp
	pha
	lda f:rewards_top
	sec
	sbc #REWARD_SIZE
	tax
	pla
	sta f:rewards + REWARD_EXP,x
	lda new_x
	sta f:rewards + REWARD_X,x
	lda new_y + 1
	sta f:rewards + REWARD_Y + 1,x
	lda new_x + 2
	and #$00FF
	sta w_1
	lda new_y
	xba
	and #$FF00
	ora w_1
	sta f:rewards + REWARD_X + 2,x
	rts
.endif

.ifdef CLOUDS_MOST
; sound_once: A = sound of the object at dr_object. The last event of this step was this very sound: then not again. Changes A, X, Y
sound_once:
	ldx event_end
	beq @new
	cmp f:EVENTS + 2 - EVENT_SIZE,x
	bne @new
	tay
	lda f:EVENTS - EVENT_SIZE,x
	cmp #EVENT_SOUND
	beq @done
	tya
@new:	jmp sound_new
@done:	rts
.endif

; object_smokes: X = object: the sound and the smoke of its death and nothing else, for <DNA and four bosses (0x4702D0): 4, 8 or 16 clouds by its size, where object_dies
; makes 3, 7 or 12. It may be gone already, as in the original, so that a cloud can take its place in the list. D = 0. Keeps X
; In the game a step has room for so much of it: Hell's last corridor ends all of its 35 at once when the Heavy Press comes, and with a sound, a flash and
; clouds for each that step would take 110 % of a frame. The same sound twice running in a step is one sound. And only those have smoke that somebody can see:
; SMOKES_REACH pixels beside the screen at most, and SMOKES_NEAR behind the first MANY_DEATHS. A cloud lives for 40 steps of 50. The camera goes so far
; with Quote in none of them, and to somebody else in the same script only in the Gard, where nothing can be more than 224 pixels away
.ifdef CLOUDS_MOST
SMOKES_REACH	= 224
SMOKES_NEAR	= 128
dr_reach	= dr_spread
object_smokes:
	stx dr_object
	lda f:RECORDS + r_sounds,x
	xba
	and #$00FF
	jsr sound_once
	ldx dr_object
	ldy #SMOKES_REACH
	lda ends_made
	cmp #MANY_DEATHS
	bcc :+
	ldy #SMOKES_NEAR
:	sty dr_reach
	.repeat 2, N
	lda f:RECORDS + r_x + 1 + N * (r_y - r_x),x
	cmp #$8000
	ror a				; whole pixels
	sec
	.if N = 0
	sbc cam_x
	.else
	sbc cam_y
	.endif
	bpl :+
	eor #$FFFF			; 1 less than so far beside the left or upper edge
	bra :++
:	sec
	sbc #256 - 32 * N
	bcc :++				; on the screen
:	cmp dr_reach
	bcs @far
:
	.endrepeat
	inc ends_made
	ldy #8
	bra dies_clouds
@far:	rts
.else
object_smokes:
	stx dr_object
	ldy #8
.endif
; Y = where in clouds_of. Out: X = dr_object. A type's number counts without the bit that says that it is gone
dies_smokes:
	phy
	lda f:RECORDS + r_sounds,x
	xba
	and #$00FF
	jsr sound_new
	ply
dies_clouds:
	jsr dies_here			; keeps Y
	jsr clouds_of_it
	bcs @none
	jsr smoke_right
	ldx dr_object
@none:	rts

; clouds_of_it: X = dr_object, Y = where in clouds_of. Out: X = how many clouds, A = how far away they are at most, C = 1: none
clouds_of_it:
	lda f:RECORDS + r_size,x
	beq @none
	cmp #4
	bcs @end
	asl a
	sty dr_count
	adc dr_count			; C = 0: both are small
	tay
	lda a:clouds_of,y
	pha
	lda f:RECORDS + r_type,x
	and #$7FFF
	tax
	lda f:view_back,x
	and #$00FF
	cmp #$00FF
	bne @how_far
	ldx dr_object			; a brick: how large it is shows in its box
	lda f:RECORDS + r_hit_back,x
	cmp #12 * PIXEL
	lda #8
	bcc @how_far
	asl a
@how_far:
	plx
	clc
	rts
@none:	sec
@end:	rts

; dies_here: new_* for what comes out of the object dr_object: its place, no speed, no parent, direction left. Out: X = dr_object. Changes A. Keeps Y
dies_here:
	ldx dr_object
	lda f:RECORDS + r_x,x
	sta new_x
	lda f:RECORDS + r_x + 2,x
	sta new_x + 2
	lda f:RECORDS + r_y,x
	sta new_y
	lda f:RECORDS + r_y + 2,x
	sta new_y + 2
	stz new_xspeed
	stz new_yspeed
	stz new_parent
	lda #DIR_LEFT
	sta new_dir
	rts

; drop_reward: what a beaten object leaves, without the rest of its end: a heart, missiles or the experience, by random(1, 5). A = its
; experience, not 0; new_x, new_y = where; they stay as they are. For types that end by hand (175, 197). D = 0. Changes everything else of new_*
drop_reward:
	sta dr_exp
	stz new_xspeed
	stz new_yspeed
	stz new_parent
	lda #DIR_LEFT
	sta new_dir
; reward: what an object with the experience dr_exp leaves at new_x, new_y. reward_made: the same when it is known what: A = what reward_drawn has drawn
reward:	jsr reward_drawn
reward_made:
	tax
	beq @heart
	cpx #OF_EXP
	bne @missiles
	jmp drop_exp
@heart:	lda #2
	ldy dr_exp
	cpy #7
	bcc :+
	lda #6
:	sta dr_amount
	lda #TYPE_HEART
	jmp drop
@missiles:
	lda #1
	ldy dr_exp
	cpy #7
	bcc :+
	lda #3
:	sta dr_amount
	dex
	phx				; for which of his weapons
	lda #TYPE_MISSILE
	jsr drop
	pla
	bcs @full
	sta f:RECORDS + r_event,x
	rts
@full:	jmp drop_exp			; the original goes on to the experience here as well, and that finds no room either

; reward_drawn: what a beaten object leaves, by the original's random numbers. A = 0: a heart, 1 or 2: missiles for the Missile Launcher or the Super
; one, OF_EXP: experience
OF_EXP		= 3
reward_drawn:
	ldx #1
	ldy #5
	jsr random_between
	dec a
	beq @out
	dec a
	bne @exp
	jsr missiles_drawn
	bcs @exp			; he has nothing that they fit
	inc a
@out:	rts
@exp:	lda #OF_EXP
	rts

; smoke_right, smoke_up: X clouds around new_x, new_y, up to A pixels away, and a flash in the middle. Changes A, X, Y
smoke_up:
	ldy #DIR_UP
	bra smoke
smoke_right:
	ldy #DIR_LEFT
smoke:	jsr clouds
	lda #EFFECT_FLASH
	ldx #0
	jmp effect_new
; The clouds alone. Y = DIR_*
clouds:	sty new_dir
.ifdef CLOUDS_MOST			; the game with its pool (src/join/build.sh), which makes all of them in one loop
	stz new_parent			; for what he drops behind it, too
	stz new_xspeed
	stz new_yspeed
	tay
	jmp pool_burst
.else
	stx dr_count
	sta dr_spread
	stz new_parent			; for what he drops behind it, too
	stz new_xspeed
	stz new_yspeed
	lda dr_count
	beq @alone
	.repeat 4, N
	lda new_x + 2 * N
	sta dr_x + 2 * N
	.endrepeat
@one:	jsr @away
	clc
	adc dr_x
	sta new_x
	txa
	adc dr_x + 2
	sta new_x + 2
	jsr @away
	clc
	adc dr_y
	sta new_y
	txa
	adc dr_y + 2
	sta new_y + 2
	ldy #FIRST_FREE_PLACE
	lda #TYPE_CLOUD
	jsr create_object
	dec dr_count
	bne @one
	.repeat 4, N
	lda dr_x + 2 * N
	sta new_x + 2 * N
	.endrepeat
@alone:	rts
; X:A = random(-spread, spread) * 512, for a spread of 128 at most
@away:	lda dr_spread
	tay
	eor #$FFFF
	inc a
	tax
	jsr random_between
	ldx #0
	cmp #128			; the widest there is: the bomb of a countdown (206)
	beq @far
	xba
	and #$FF00
	asl a
	bcc :+
	dex
:	rts
@far:	inx				; $1:0000, which the shift above would take for -128
	lda #0
	rts
.endif

; drop_exp: experience in pieces of 20, 5 and 1 (0x46F2B0), until dr_exp is used up or no place is left
drop_exp:
@one:	lda dr_exp
	beq @done
	ldy #20
	cmp #20
	bcs :+
	ldy #5
	cmp #5
	bcs :+
	ldy #1
:	sty dr_amount
	sec
	sbc dr_amount
	sta dr_exp
	lda #TYPE_EXP
	jsr drop
	bcc @one
@done:	rts

; drop: an object of type A at new_x, new_y that is worth dr_amount (its r_exp). Out: C = 0, X = the object; C = 1: no room
drop:	ldy #FIRST_FREE_PLACE
	jsr create_object
	bcs :+
	lda dr_amount
	sta f:RECORDS + r_exp,x
	clc
:	rts

; missiles_drawn: missiles (0x46F430): for which of the weapons that need them? C = 0: A = 0 or 1, for the Missile Launcher or the Super one; C = 1:
; he has none
missiles_drawn:
	stz dr_kinds
	ldy #0				; how many
	ldx #0
@look:	lda f:weapon_type,x
	cmp #5
	beq @found
	cmp #10
	bne @next
	lda a:bit_near,y		; Y = 2 * how many so far
	tsb dr_kinds
@found:	iny
	iny
@next:	inx
	inx
	cpx #2 * WEAPONS
	bne @look
	tya
	beq @none
	lsr a
	pha
	asl a
	sta w_1
	asl a
	asl a
	adc w_1				; * 10
	tay
	ldx #1
	jsr random_between
	plx
	dex
	beq @first			; one kind only
	and #1				; its remainder by 2
	bne @second
@first:	lda dr_kinds
	and #1
	clc
	rts
@second:
	lda dr_kinds
	lsr a
	and #1
	clc
	rts
@none:	sec
	rts

.segment "NEAR_DATA"
clouds_of:	.word 0, 3, 7, 12, 0, 4, 8, 16	; by its size: object_dies, then object_smokes
.segment "ENGINE_DATA"
; For each type how far its smoke spreads, in pixels, by its picture box; $FF: two sizes (clouds_of_it). make_tables.py writes it
view_back:	.incbin "view_back.bin"
	.byte 0
