; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; SA-1 start-up and frame loop: open a packet, let the game fill it, publish it, wait for the main CPU.
; All routines behind the start: near, A16, X16, D = $3000, DB = 0; A, X, Y are lost. A name with f in front is far (pads.inc).
.include "platform.inc"
.include "snes.inc"
.include "buttons.inc"
.include "sound.inc"
.import vblank_nmi
.import line_irq			; the interrupt on lines of the picture, in vblank.s
.import lines_none, lines_look_1, lines_look_2, lines_look_3, lines_look_4
.import upload_begin, upload_end, sprites_begin, sprites_end
.import screen_bright, screen_wanted
.export sa1_reset

STEPS_OF_6	= 5			; frames of 6 in which the clock of 50 moves on
EVERY_FRAME	= STEPS = 50		; the comparison build: each frame is a step of the original
SPINS_PER_FRAME	= 19854			; 178,683 cycles / 9, which one pass of the wait loop takes

.segment "PLATDP"		; $3000-$306F
pl_ptr:		.res 3			; long pointer
pl_tmp:		.res 5			; scratch, any routine may change it
pkt_base:	.res 2			; packet being filled: PACKET_A or PACKET_B
pad_held:	.res 2			; controller 1 for this frame: what its buttons mean, buttons.inc
pad_pressed:	.res 2			; buttons that went down since the last frame
pad_last:	.res 2
last_vblanks:	.res 2
fire_held:	.res 2			; BUTTON_FIRE at the last of the original's 50 looks a second (fire_new: and is it new there?)
step50:		.res 2			; the original's clock of 50: 1 in five of six frames, 0 in the sixth

.segment "PLATRAM"			; $3140-$317F
bg3_x:		.res 2			; text layer scroll
bg3_y:		.res 2
bg2_x:		.res 2			; scroll of the picture behind the room: the game sets it in every frame
bg2_y:		.res 2
level_layer:	.res 2			; 0 = the room is layer 1. Other = layer 2, and the picture layer 1. Bit 15: there is no room, the screen is in mode 0
steps_left:	.res 2			; steps of the clock of 50 until a frame has none
fire_new:	.res 2			; fire_held: is it new at the look of this frame's step? 0 in a frame without a step
.export steps_left			; the pause gives both back (src/main/modes.s)

.segment "BWREST" : far			; $40FB00
bw_clock:	.res 2			; low word of sh_frames

.segment "CODE"

; sa1_reset: the SA-1's reset vector. Never returns.
sa1_reset:
	sei
	clc
	xce
	rep #$38
	.a16
	.i16
	ldx #SA1_STACK_TOP
	txs
	lda #IRAM
	tcd
	sep #$20
	.a8
	; Memory: SA-1 may write all of I-RAM, and BW-RAM without the saved games; its window shows the first object
	; records, never block 0. CIWP comes before anything is pushed: until then the chip refuses every write to I-RAM, and
	; PLB would fetch what was there at power-on. The long address needs no DB
	lda #$FF
	sta f:CIWP
	phk
	plb
	stz CBWE
	lda #OBJECT_BLOCK
	sta BMAP
	; No interrupts to the SA-1, no DMA
	stz DCNT
	stz CIE
	lda #$F0
	sta CIC
	; The main CPU's vertical blank handler is in work RAM
	ldx #.loword(vblank_nmi)
	stx SNV
	ldx #.loword(line_irq)
	stx SIV
	lda #$50
	sta SCNT

	; Clear I-RAM except the shared page and the stack, and BW-RAM except the saved games. The drawing's variables below the stack (draw.inc, DRAW_D) are cleared
	; too: some are read before a frame that shares out the places has written them, and one of them is an offset into this page
	rep #$20
	.a16
	ldx #$00FE
@page0:
	stz a:$3000,x
	dex
	dex
	bpl @page0
	ldx #$3700 - $3140 - 2
@rest:
	stz a:$3140,x
	dex
	dex
	bpl @rest
	lda #0
	ldx #SAVE_AREA_BYTES
@bank40:
	.repeat 8, i
	sta f:BWRAM + i * 2,x
	.endrepeat
	txa
	clc
	adc #16
	tax
	lda #0
	cpx #0
	bne @bank40
@bank41:
	.repeat 8, i
	sta f:BWRAM + $10000 + i * 2,x
	.endrepeat
	txa
	clc
	adc #16
	tax
	lda #0
	cpx #0
	bne @bank41

	; Both sprite tables start as "all 128 entries need hiding"
	lda #512
	sta f:BWRAM + PACKET_A + PKT_OAM_USED
	sta f:BWRAM + PACKET_B + PKT_OAM_USED
	lda #PACKET_B
	sta <pkt_base			; packet_begin flips this to A
	lda #$0F
	sta screen_wanted
	lda #$FFFF			; BG layers show line n + 1 on line n
	sta bg3_y

	jsr pad_plain
	jsr packet_begin
	jsl game_init
	; From here on the same for good: the game fills the packet, it is handed over, the next one is opened
@frame:
	jsl game_frame
	jsr packet_end
	jsr packet_begin
	bra @frame

; packet_begin: switch to the other packet, empty it, move the clock of 50 on, and read the controller (pads.inc). A16, X16. Changes A, X, Y, pl_tmp.
; Out: pkt_base, step50, steps_left, pad_held, pad_pressed, pad_last, fire_held, fire_new; the lists of sprites and of uploads are empty.
.a16
.i16
packet_begin:
	lda <pkt_base
	eor #PACKET_A ^ PACKET_B
	sta <pkt_base
	tax
	lda #0
	sta f:BWRAM + PKT_HDMA,x
	lda #LAYERS_ALL
	sta f:BWRAM + PKT_LAYERS,x
	lda #0
	sta f:BWRAM + PKT_FX_FILLED,x
	lda #1
	sta <step50
.if !EVERY_FRAME
	dec steps_left
	bpl :+
	lda #STEPS_OF_6
	sta steps_left
	stz <step50
:
.endif
	jsr sprites_begin
	jsr upload_begin
	lda f:sh_pad
	jsr pad_meaning
	sta <pad_held
	eor <pad_last
	and <pad_held
	sta <pad_pressed
	lda <pad_held
	sta <pad_last

	; The look at the fire button that belongs to this step: the original makes 50 a second, and how fast he can fire hangs on that. For most
	; steps the main CPU has made it between the pictures; where the two clocks meet it is this frame's own
	stz fire_new
	lda <step50
	beq @no_step
	lda sh_look - 1			; its byte is the upper one
	bpl @own
	bit #$0100
	beq @up
	lda f:pad_deaf			; the player has changed the buttons, and at the look he still held something from then: what the reading means holds (pads.inc)
	bne @own
	lda #BUTTON_FIRE
	bra @looked
@own:
	lda <pad_held
	and #BUTTON_FIRE
	bra @looked
@up:
	lda #0
@looked:
	tax
	eor <fire_held
	stx <fire_held
	and <fire_held
	sta fire_new
@no_step:
	rts

; SCROLLS room, picture: scroll positions of the layers 1 and 2. X = packet. 0 = layer 1, 4 = layer 2
.macro SCROLLS room, picture
	lda cam_x
	clc
	adc level_shift
	sta f:BWRAM + PKT_SCROLL + room,x
	lda cam_y
	dec				; line 1 is the first one shown
	sta f:BWRAM + PKT_SCROLL + room + 2,x
	lda bg2_x
	sta f:BWRAM + PKT_SCROLL + picture,x
	lda bg2_y
	dec
	sta f:BWRAM + PKT_SCROLL + picture + 2,x
.endmacro

.import back_layers : far		; src/backgrounds/backgrounds.s

.if !EVERY_FRAME
look_lines:	; by steps_left
	.addr lines_look_1, lines_none, lines_none, lines_look_4, lines_look_3, lines_look_2
.assert * - look_lines = 2 * (STEPS_OF_6 + 1), error, "look_lines"
.endif

; packet_end: finish the packet, publish it, wait until the main CPU has taken it, keep the time.
; The main CPU sees only the one byte written at "publish", so it can never see a half-built packet; and
; the wait ends only after it took this one, so the packet filled next is never one it still reads.
; A16, X16. Changes A, X, Y, pl_tmp, last_go, last_vblanks, sh_frames, which counts the packets, and sh_busy, sh_busy_max, sh_busy_sum: how much of
; its time this frame has used, the most so far, and all frames together. In the game the drawing's search and the credits' next picture run here, too.
packet_end:
	jsr sprites_end
	jsr upload_end
	ldx <pkt_base
	lda #.loword(lines_none)	; the lines of the interrupt in the next frame: is there a look at the fire button for the step of the one behind it?
	sta f:BWRAM + PKT_LOOKS,x
	lda screen_bright
	sta f:BWRAM + PKT_BRIGHT,x
.if !EVERY_FRAME
	bit #$0080
	bne :+				; dark: uploads may run far into the picture
	lda steps_left			; of this frame. 0: the next one is the one without a step
	asl
	tay
	lda a:look_lines,y
	sta f:BWRAM + PKT_LOOKS,x
:
.endif
	lda level_layer
	bne @swapped
	SCROLLS 0, 4
	bra @layer3
@swapped:
	bpl :+
	jsl back_layers			; a room of clouds, in mode 0
	bra @placed
:
	SCROLLS 4, 0
@layer3:
	lda bg3_x
	sta f:BWRAM + PKT_SCROLL + 8,x
	lda bg3_y
	sta f:BWRAM + PKT_SCROLL + 10,x
@placed:
	jsr sound_packet
	; A byte of BW-RAM outside the saved games that changes in every frame, also in menus: the FXPak Pro then
	; writes the save file at once and not after 20 seconds
	inc sh_frames
	lda sh_frames
	sta f:bw_clock

	; Publish
	lda <pkt_base
	clc
	adc #PKT_WINDOW
	xba
	ldx #0
	sep #$20
	.a8
	sta sh_packet_ready
sa1_published:
	lda <last_go
	eor sh_frame_go
	cmp #1				; C = 1, for ends_due: the next one has begun already
	rep #$20
	.a16
	.ifdef SPARE_WORK		; what only the next step needs has the rest of the frame, and may take some of the next one too
	jsl ends_due
	jsl sprites_scan
	.endif
	ldx #0				; the credits' next picture is unpacked in what is left then. X = passes of the loop below that it stands for
	lda f:points_due
	beq :+
	jsl points_run
:
	sep #$20
	.a8
	lda <last_go
	bra sa1_wait
.ifdef SPARE_WORK
.import ends_due : far			; src/weapons/drops.s
.import sprites_scan : far		; src/sprites/slots.s
.endif
.import points_due : far, points_run : far	; src/ui/points.s
.align 2
sa1_wait:	; 9 cycles per pass; the target must be even, an odd one costs a cycle more
	inx
	cmp sh_frame_go
	beq sa1_wait
	inc <last_go
	rep #$20
	.a16

	; Busy time = whole frames between the releases - time in the loop
	stx <pl_tmp
	lda sh_vblanks
	tax
	sec
	sbc <last_vblanks
	stx <last_vblanks
	tax				; frames, normally 1
	lda #0
	clc
@frames:
	adc #SPINS_PER_FRAME
	dex
	bne @frames
	sec
	sbc <pl_tmp
	bcs :+				; on a console of 312 lines a light frame has more passes than SPINS_PER_FRAME: it was not busy. Without this it counts as fuller than any,
	lda #0				;	and all that asks sh_busy waits
:	; * 9 / 16
	lsr
	sta <pl_tmp
	lsr
	lsr
	lsr
	clc
	adc <pl_tmp
	sta sh_busy
	cmp sh_busy_max
	bcc :+
	sta sh_busy_max
:
	clc
	adc sh_busy_sum
	sta sh_busy_sum
	bcc :+
	inc sh_busy_sum + 2
:
	rts

.include "pads.inc"
