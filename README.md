# Projects
**Rishikesavan S.**

Silicon Design & Architecture

Silicon engineer focused on low-power computer architecture, Domain-Specific Architectures (DSA), and ASIC physical design. Primary objective: neutralizing the memory wall and dynamic power bottlenecks in AI workloads via neuromorphic spatial and temporal sparsity.

**Technical Profile**

**Languages:** SystemVerilog, Verilog, Python, C, Tcl

**Architecture:** RISC-V (PicoRV32), PCPI, AXI4/AXI4-Lite, INT8 NPUs, NoC, Datapath Pipelining

**Verification:** UVM, SystemVerilog Assertions (SVA), Cycle-Accurate Modeling

**Physical Design:** RTL-to-GDSII, LibreLane, OpenLane, Yosys, OpenROAD, Magic, KLayout, Netgen, OpenSTA, IIC-OSIC-TOOLS (Sky130, ASAP7)

**Core Architectures**

**H.A.F.I.Z. Edge SoC (Hardware Architecture for In-Phase and Quadrature-Phase Zeroes)**

Neuromorphic-Inspired RISC-V SoC

Integrated PicoRV32 with custom spatial sparsity filters and an INT8 NPU.


**Event-Driven Spiking Attention (EDSA)**

Dynamic Activation Sparsity IP for LLMs.

Predictive gating of INT8 Query/Key tokens with a sparse dot-product engine.


**Hardware FlashAttention Engine (FAE)**

Single-Pass LLM Attention Accelerator.

**Fast Adaptive Tensor Translation & Assembly Hardware(F.A.T.T.A.H)**
A Near memory processing IP Block.

**Multicast Universal Junction for Event Exchange Bus(M.U.J.E.E.B)**
NoC router (Crossbar + Direct Memory Access(DMA) ) IP Block.

**Methodology**

Mathematical Modeling $\rightarrow$ RTL Prototyping $\rightarrow$ UVM Verification $\rightarrow$ RTL-to-GDSII

Verification status, coverage and physical-check results differ by project. See each project folder for details.
