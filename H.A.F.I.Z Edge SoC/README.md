# H.A.F.I.Z. Edge SoC

A small RISC-V SoC that filters sensor data in hardware, so the CPU and NPU work only on samples that matter.

## Data path

```
ADC I/Q --> Energy filter --> MANI habituation --> Data RAM + IRQ
            I² + Q² > limit    |change| > threshold
                                                      |
SPI flash --> PicoRV32 (RV32IM) <---------------------+
                 |        |
            INT8 MAC     UART
```

| Block | File | What it does |
|---|---|---|
| Energy filter | `bouncer_buffer_energy.v` | 3-stage pipeline: drops weak samples, buffers the rest in two 16-deep banks |
| MANI | `mani.sv` | Passes an I sample only if it changed enough from the last accepted one |
| NPU | `npu_core.v`, `npu_pcpi_wrapper.v` | INT8 multiply-accumulate on the PicoRV32 coprocessor port |
| CPU | `picorv32.v` | PicoRV32 (open source) |
| Boot and serial | `spimemio.v`, `simpleuart.v` | PicoSoC blocks (open source) |

## Programmer's view

| Address | Use |
|---|---|
| `0x00000000` | Instruction RAM (16 words) |
| `0x00100000` | SPI flash, reset vector (IRQ vector `0x00100010`) |
| `0x10000000` | Data RAM (16 words) |
| `0x20000000` | Filter energy threshold (16 bit, reset 500) |
| `0x20000010` | MANI threshold |
| `0x20000014` - `0x20000018` | MANI status, last accepted sample |
| `0x20000020` - `0x2000002C` | Filter data, filter valid, MANI delta, MANI write pointer |
| `0x20000100` - `0x20000108` | UART divider, UART data, SPI config |

NPU instruction: opcode `0x0B`, `funct7` 0 = accumulate, 1 = clear and start again.
IRQ 3 = filter data ready. IRQ 4 = MANI event.

## Run it

Boot test (Icarus Verilog), from `tb/`:

```
sh run.sh
```

UVM (Vivado xsim), from `UVM/`: `run_xsim.bat` (Windows) or `sh run_xsim.sh`.

## Verification

UVM 1.2 environment with scoreboard, assertions and functional coverage. Result on xsim 2025.1:

| Check | Compared | Errors |
|---|---|---|
| Energy filter | 25,984 | 0 |
| MANI | 26,796 | 0 |
| NPU | 105 | 0 |

The defined functional coverage bins reached 100%. Code coverage was not measured.

## Physical design (sky130)

RTL to GDSII with LibreLane 3.1.0.dev6, `sky130_fd_sc_hd`, `config.json`.

| Result | Value |
|---|---|
| Clock | 50 MHz (20 ns) |
| Worst setup / hold slack, 9 corners | +0.53 ns / +0.40 ns |
| Max slew / max cap violations | 0 / 0 |
| DRC (Magic, KLayout), LVS, antenna | clean |
| Max fanout violations | 7 |
| Standard cell area | 0.34 mm² |
| Power (tool estimate) | 34 mW |

Place and route uses a 21 ns constraint (`constraints/hafiz_pnr.sdc`); timing was then signed off at 20 ns on the same layout with `constraints/hafiz_constraints.sdc`. Area and power are from the run's report.

## Pad ring (sky130)

`chip/hafiz_chip.v` wraps the unchanged core in SKY130 I/O pads: 44 signal pads, 14 supply pads, 1.8 mm x 1.8 mm die. LibreLane `Chip` flow, `config_chip.json`. The MANI and NPU debug outputs are not bonded out.

![H.A.F.I.Z with pad ring](docs/hafiz_chip.png)

| Check | Result |
|---|---|
| Timing, 50 MHz, flash DDR off (`config_chip.json`) | met: worst setup +0.11 ns, hold +0.41 ns |
| Timing, 33 ns (about 30 MHz), DDR on (`config_ddr.json`) | met: worst setup +0.26 ns, hold +0.41 ns |
| LVS, antenna, routing DRC | clean |
| Max slew violations | 8 (open) |
| KLayout DRC | 41 (open) |
| Magic illegal overlaps | 60 (open) |
| Magic DRC | about 2.18 million reported (open, not yet analysed) |

**This chip-level layout is not signoff clean.** The layout was placed and routed once; the two timing rows come from re-running static timing on it with the two constraint files. Flash DDR mode is `cfgreg` bit 22 and is off after reset.

## Limits

- I/O timing uses assumed board delays. The design has not been taped out.
- Instruction and data RAM are 64 bytes each, built from flip-flops.
- The MANI write pointer stops at the last RAM word and overwrites it.
- The pad ring layout still has open DRC and slew violations.
- No FPGA or silicon test.

## Who did what

Architecture by S. Rishi Kesavan. Bug fixes, boot/UART integration, the UVM environment and the pad ring wrapper and configuration were written with AI assistance. Simulation runs for the UVM results were done by the author.

## License

Apache-2.0 for the project's own files. PicoRV32 and PicoSoC files keep their ISC licence (see `NOTICE`).
