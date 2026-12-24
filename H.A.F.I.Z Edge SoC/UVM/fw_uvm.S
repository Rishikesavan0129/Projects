# Firmware for the UVM test. Sends "OK", runs NPU and RAM tests, then 'D' (done) or 'E' (error)
.section .text
.globl _start
.macro MAC_CLR a, b
  .insn r 0x0B, 0, 1, a0, \a, \b
.endm
.macro MAC a, b
  .insn r 0x0B, 0, 0, a0, \a, \b
.endm
_start:
  li   s0, 0x20000000
  li   t1, 4
  sw   t1, 0x100(s0)
  li   a0, 'O';  sw a0, 0x104(s0)
  li   a0, 'K';  sw a0, 0x104(s0)
  # corner operands
  li   t0, -128; li t1, 127
  MAC_CLR t0, t0
  MAC     t0, t1
  MAC     t1, t1
  MAC     t1, t0
  MAC     x0, x0        # zero operands
  # pseudo-random operands (xorshift32), clear about 1 in 8
  li   s1, 0x1234ABCD
  li   s2, 100
1:slli t0, s1, 13;  xor s1, s1, t0
  srli t0, s1, 17;  xor s1, s1, t0
  slli t0, s1, 5;   xor s1, s1, t0
  srli t1, s1, 8
  srli t2, s1, 16
  andi t2, t2, 7
  bnez t2, 2f
  MAC_CLR s1, t1
  j    3f
2:MAC  s1, t1
3:addi s2, s2, -1
  bnez s2, 1b
  # wait until MANI has filled its area of data RAM (write pointer = 15)
  li   t1, 15
4:lw   t0, 0x2C(s0)
  bne  t0, t1, 4b
  # store/load while MANI keeps writing: no store may be lost
  li   t2, 0x10000020
  li   s2, 200
5:sw   s2, 0(t2)
  lw   t0, 0(t2)
  bne  t0, s2, 9f
  addi s2, s2, -1
  bnez s2, 5b
  li   a0, 'D';  sw a0, 0x104(s0)
6:j    6b
9:li   a0, 'E';  sw a0, 0x104(s0)
  j    6b
