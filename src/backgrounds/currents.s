; Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
;
; Moving water in the level (0x413E40 of the original): the small dots that show where a current pushes. River, Cent and MazeM.
; The original moves its picture 2 pixels in each of its 50 steps, also while the game stands still. We have a picture for
; every pixel, so at 60 steps it moves 1 2 2 1 2 2 pixels and never stops for a frame.
.include "platform.inc"
.include "fx.inc"
.include "backgrounds.inc"
.export current_px

.segment "GAMEIRAM"
current_px:	.res 2			; 0-15
.if STEPS = 60
current_part:	.res 2			; thirds
.export current_part
.endif

.segment "GAMECODE"
.a16
.i16
; currents_frame: every frame. In a room without them: 10 cycles.
	.align 2
currents_frame:
	ldy back_at
	ldx a:BACK_CURRENTS,y
	bne :+
	rtl
:
.if STEPS = 60
	lda current_part		; 5/3 pixels
	clc
	adc #2
	cmp #3
	bcc :+
	sbc #3
:
	sta current_part		; C = one pixel more
	lda current_px
	adc #1
.else
	lda current_px
	clc
	adc #2
.endif
	and #15
	sta current_px
	; One job for each row of tiles: a picture has both, 2 * size bytes
	sta MATH_1
	lda a:JOB_SIZE,x
	sta <up_size
	asl
	sta MATH_2
	lda a:JOB_DEST,x
	sta <up_dest
	lda a:JOB_BANK,x
	sta <up_bank
	lda MATH_RESULT
	clc
	adc a:JOB_SRC,x
	sta <up_src
	lda #UP_VRAM
	jsl fupload
	bcs :+				; no room for both: neither is more than one frame old
	lda <up_src
	adc <up_size
	sta <up_src
	lda <up_dest
	adc #16 * 16			; the row below, 16 tiles further
	sta <up_dest
	lda #UP_VRAM
	jsl fupload
:
	rtl
