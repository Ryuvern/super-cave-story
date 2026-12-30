; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; SNES and SA-1 hardware registers, by their usual names.

; Picture unit
INIDISP	= $2100
OBSEL	= $2101
OAMADDL	= $2102
BGMODE	= $2105
BG1SC	= $2107
BG2SC	= $2108
BG3SC	= $2109
BG12NBA	= $210B
BG34NBA	= $210C
BG1HOFS	= $210D
BG1VOFS	= $210E
BG2HOFS	= $210F
BG2VOFS	= $2110
BG3HOFS	= $2111
BG3VOFS	= $2112
BG4HOFS	= $2113
VMAIN	= $2115
VMADDL	= $2116
VMDATAL	= $2118
VMDATAH	= $2119
CGADD	= $2121
CGDATA	= $2122
W12SEL	= $2123		; windows: which layers they cut
W34SEL	= $2124
WOBJSEL	= $2125
WH0	= $2126		; edges of window 1 and 2
TM	= $212C
TS	= $212D		; layers on the sub screen
TMW	= $212E		; layers of the main screen that the windows cut
CGWSEL	= $2130		; colour math: where, and with the sub screen or the fixed colour
CGADSUB	= $2131		; ... on which layers, add or subtract
COLDATA	= $2132		; fixed colour
SLHV	= $2137		; reading it latches the beam position
RDVRAML	= $2139		; reading: a word of video memory
RDCGRAM	= $213B		; ... a byte of the colours
OPVCT	= $213D		; latched scanline, low byte then high bit
STAT77	= $213E		; sprite limits passed (bits 6 and 7), cleared after the vertical blank
STAT78	= $213F		; reading it resets the low/high order of OPVCT
WMDATA	= $2180		; work RAM through a port: DMA from the cartridge ends here
WMADDL	= $2181
WMADDH	= $2183

; Main CPU
JOYWR	= $4016		; the controllers by hand: writing 1, 0 makes them keep their buttons, each reading brings the next one of controller 1
NMITIMEN = $4200
MDMAEN	= $420B
HDMAEN	= $420C
VTIME	= $4209		; line of the interrupt
RDNMI	= $4210
TIMEUP	= $4211		; reading it ends the interrupt
HVBJOY	= $4212
JOY1L	= $4218
JOY2L	= $421A

; DMA channel registers as direct page offsets; vblank.s sets D to $4300.
; Channel 0 fills VRAM, channel 1 the sprite table, channel 2 the colours and work RAM.
DMAREGS	= $4300
DMAP0	= $00		; mode; the target register is the next byte
A1T0L	= $02
A1B0	= $04
DAS0L	= $05
A2A0L	= $08		; HDMA's place in its table. Channel 0 never does HDMA: free for a word
DMAP1	= $10
A1T1L	= $12
A1B1	= $14
DAS1L	= $15
DMAP2	= $20
BBAD2	= $21
A1T2L	= $22
A1B2	= $24
DAS2L	= $25
DMAP3	= $30		; HDMA channels 3 and 4
A1T3L	= $32
A1B3	= $34
DMAP4	= $40
A1T4L	= $42
A1B4	= $44

; SA-1, written by the main CPU
CCNT	= $2200		; SA-1 control: bit 5 = hold in reset
SIE	= $2201		; interrupts from the SA-1 to the main CPU
SIC	= $2202
CRV	= $2203		; SA-1 reset vector
CNV	= $2205		; SA-1 NMI vector
CIV	= $2207		; SA-1 IRQ vector
CXB	= $2220		; ROM megabyte seen at banks $C0-$CF / $00-$1F, then DXB, EXB, FXB
BMAPS	= $2224		; BW-RAM block the main CPU sees at $6000-$7FFF
SBWE	= $2226		; bit 7: main CPU may write BW-RAM
BWPA	= $2228		; size of the BW-RAM area that SBWE and CBWE protect
SIWP	= $2229		; one bit per 256-byte I-RAM page the main CPU may write

; SA-1, written by the SA-1
SCNT	= $2209		; bit 4: main CPU takes its NMI vector from SNV, bit 6: its IRQ vector from SIV
CIE	= $220A		; interrupts to the SA-1
CIC	= $220B
SNV	= $220C		; main CPU NMI vector
SIV	= $220E		; main CPU IRQ vector
BMAP	= $2225		; BW-RAM block the SA-1 sees at $6000-$7FFF
CBWE	= $2227		; bit 7: SA-1 may write BW-RAM
CIWP	= $222A		; one bit per 256-byte I-RAM page the SA-1 may write
DCNT	= $2230		; SA-1 DMA control
SDA	= $2232		; DMA source, 24 bits
DDA	= $2235		; DMA destination, 24 bits; writing the last byte starts a copy to BW-RAM
DTC	= $2238		; DMA length
CFR	= $2301		; SA-1 flags: bit 5 = DMA finished
