* Receive routine of the serial test programs (coco.bas and dragon.bas), which
* carry it as DATA. After a change, run "make" here to put it in them.
*
* Waits up to about 3 minutes for a first character, then receives until there
* are 240, nothing comes for about 1.3 s, or a key is pressed. Spaces and control
* characters are left out, as copying and pasting may add or lose them.
 org $3e00
start pshs cc
 orcc #$50
 clr count
 clr errors
 ldx #buffer
 ldu #136
 ifdef DRAGON
 lda $ff04          drop anything old
 endc
wait ldy #0
poll equ *
 ifdef DRAGON
 lda $ff05
 bita #8            a character?
 bne got
 else
 lda $ff22
 lsra               start bit?
 bcc got
 endc
 leay -1,y
 bne poll
 clr $ff02          any key?
 lda $ff00
 coma
 anda #$7f
 bne done
 leau -1,u
 cmpu #0
 bne wait
done puls cc,pc

got equ *
 ifdef DRAGON
 anda #7            parity, framing, overrun
 ora errors
 sta errors
 ldb $ff04
 else
 ldy half
half1 leay -1,y
 bne half1
 lda #8
 pshs a
bits ldy bit        one bit: 8 * n + 29 cycles
bit1 leay -1,y
 bne bit1
 nop
 nop
 lda $ff22
 lsra
 rorb
 dec ,s
 bne bits
 leas 1,s
 ldy #0
stop lda $ff22      wait for the stop bit
 lsra
 bcs stopped
 leay -1,y
 bne stop
stopped equ *
 endc
 ldu #1
 cmpb #32
 bls wait
 stb ,x+
 inc count
 lda count
 cmpa #240
 bne wait
 bra done

half equ $3ef0
bit equ $3ef2
count equ $3ef4
errors equ $3ef5
buffer equ $3f00
 end start
