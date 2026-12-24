# H.A.F.I.Z. boot test
.section .text
.globl _start
_start:
  li   s0, 0x20000000        # peripherals
  li   t1, 4
  sw   t1, 0x100(s0)         # UART divider
  li   t1, 2000
  sw   t1, 0(s0)             # filter threshold
  li   a0, 'O';  sw a0, 0x104(s0)
  li   a0, 'K';  sw a0, 0x104(s0)
  li   a0, 10;   sw a0, 0x104(s0)
  # NPU: clear then 7*3, add 5*2  -> 31
  li   t0, 7;  li t1, 3
  .insn r 0x0B, 0, 1, a0, t0, t1
  li   t0, 5;  li t1, 2
  .insn r 0x0B, 0, 0, a0, t0, t1
  sw   a0, 0x104(s0)
  # data RAM write and read back
  li   t2, 0x10000020
  li   t0, 0x5A
  sw   t0, 0(t2)
  lw   a0, 0(t2)
  sw   a0, 0x104(s0)
  # sleep until MANI reports an event (IRQ 4)
1:.insn r 0x0B, 0, 4, a0, x0, x0
  andi a0, a0, 16
  beqz a0, 1b
  lw   t0, 0x18(s0)          # MANI accepted sample
  li   t1, 1
  .insn r 0x0B, 0, 1, a0, t0, t1
  sw   a0, 0x104(s0)
2:j    2b
