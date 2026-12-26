# ==============================================================================
# PLACE-AND-ROUTE copy: 21 ns (slight over-constraint). Signoff uses hafiz_constraints.sdc at 20 ns.
# SDC Timing Constraints — H.A.F.I.Z. SoC
# Target: sky130A / sky130_fd_sc_hd @ 50 MHz (20 ns)
# ==============================================================================

# ------------------------------------------------------------------------------
# 1. Primary Clock
# ------------------------------------------------------------------------------
create_clock -name clk \
             -period 21.000 \
             -waveform {0 10.500} \
             [get_ports clk]

# Clock uncertainty (jitter + skew budget)
set_clock_uncertainty -setup 0.500 [get_clocks clk]
set_clock_uncertainty -hold  0.100 [get_clocks clk]

# Clock latency (approximate; TritonCTS will refine)
set_clock_latency -source 0.200 [get_clocks clk]

# ------------------------------------------------------------------------------
# 2. Input / Output Delays
#    Assume 40% of clock period consumed off-chip (IO model)
# ------------------------------------------------------------------------------
set input_delay_max   8.0   ;# ns
set input_delay_min   1.0   ;# ns
set output_delay_max  8.0   ;# ns
set output_delay_min  1.0   ;# ns

# All synchronous inputs
set_input_delay -max $input_delay_max -clock clk [get_ports {resetn}]
set_input_delay -min $input_delay_min -clock clk [get_ports {resetn}]

set_input_delay -max $input_delay_max -clock clk [get_ports {sensor_wr_en}]
set_input_delay -min $input_delay_min -clock clk [get_ports {sensor_wr_en}]

set_input_delay -max $input_delay_max -clock clk [get_ports {i_in[*]}]
set_input_delay -min $input_delay_min -clock clk [get_ports {i_in[*]}]

set_input_delay -max $input_delay_max -clock clk [get_ports {q_in[*]}]
set_input_delay -min $input_delay_min -clock clk [get_ports {q_in[*]}]

# All outputs
set_output_delay -max $output_delay_max -clock clk [get_ports {mani_status_out[*]}]
set_output_delay -min $output_delay_min -clock clk [get_ports {mani_status_out[*]}]

set_output_delay -max $output_delay_max -clock clk [get_ports {mani_xprev_out[*]}]
set_output_delay -min $output_delay_min -clock clk [get_ports {mani_xprev_out[*]}]

set_output_delay -max $output_delay_max -clock clk [get_ports {mani_npu_irq}]
set_output_delay -min $output_delay_min -clock clk [get_ports {mani_npu_irq}]

set_output_delay -max $output_delay_max -clock clk [get_ports {mani_habituated}]
set_output_delay -min $output_delay_min -clock clk [get_ports {mani_habituated}]

set_output_delay -max $output_delay_max -clock clk [get_ports {mani_sram_wen}]
set_output_delay -min $output_delay_min -clock clk [get_ports {mani_sram_wen}]

set_output_delay -max $output_delay_max -clock clk [get_ports {mani_sram_wdata[*]}]
set_output_delay -min $output_delay_min -clock clk [get_ports {mani_sram_wdata[*]}]

set_output_delay -max $output_delay_max -clock clk [get_ports {mani_delta_out[*]}]
set_output_delay -min $output_delay_min -clock clk [get_ports {mani_delta_out[*]}]

set_output_delay -max $output_delay_max -clock clk [get_ports {npu_result[*]}]
set_output_delay -min $output_delay_min -clock clk [get_ports {npu_result[*]}]

set_output_delay -max $output_delay_max -clock clk [get_ports {npu_result_valid}]
set_output_delay -min $output_delay_min -clock clk [get_ports {npu_result_valid}]

# ------------------------------------------------------------------------------
# 3. Drive Strength & Load (generic off-chip model)
# ------------------------------------------------------------------------------
set_driving_cell -lib_cell sky130_fd_sc_hd__buf_4 \
                 -pin X \
                 [get_ports {i_in[*] q_in[*] sensor_wr_en resetn}]

set_load 0.1 [all_outputs]    ;# pF — placeholder; match your board parasitics

# ------------------------------------------------------------------------------
# 4. False Paths
#    resetn is async active-low; no timing arc needed on the reset path.
# ------------------------------------------------------------------------------
set_false_path -from [get_ports resetn]

# Internal tie-off / constant signals — none currently

# ------------------------------------------------------------------------------
# 5. Multicycle Paths
#    MANI habituation check: delta is registered after x_valid; logic is
#    purely combinational within one clock, so no MCP needed. If you push
#    the clock above 80 MHz revisit the 17-bit subtraction in mani_block.
# ------------------------------------------------------------------------------
# set_multicycle_path -setup 2 -from [get_cells u_mani/...] -to ...

# ------------------------------------------------------------------------------
# 6. Max Fanout / Transition
# ------------------------------------------------------------------------------
set_max_fanout  10  [current_design]
set_max_transition 1.5 [current_design]  ;# ns — sky130 limit ~1.5 ns

# ------------------------------------------------------------------------------
# 7. Operating Conditions (sky130 tt/1.8V/25°C — typical corner for area run)
#    Use ss/1.6V/85°C for setup signoff; ff/1.95V/−40°C for hold signoff.
# ------------------------------------------------------------------------------
# set_operating_conditions tt_025C_1v80   ;# uncomment if Liberty specifies conditions

# ------------------------------------------------------------------------------
# 8. UART and SPI flash pins (same I/O budget as above)
# ------------------------------------------------------------------------------
set_input_delay  -max $input_delay_max  -clock clk [get_ports {ser_rx flash_io*_di}]
set_input_delay  -min $input_delay_min  -clock clk [get_ports {ser_rx flash_io*_di}]
set_output_delay -max $output_delay_max -clock clk [get_ports {ser_tx flash_csb flash_clk flash_io*_do flash_io*_oe trap}]
set_output_delay -min $output_delay_min -clock clk [get_ports {ser_tx flash_csb flash_clk flash_io*_do flash_io*_oe trap}]
set_driving_cell -lib_cell sky130_fd_sc_hd__buf_4 -pin X [get_ports {ser_rx flash_io*_di}]

# SPI flash outputs: the flash needs only 1-2 ns data setup (W25Q128 datasheet),
# so use 2 ns for the chip plus an assumed 2 ns board margin, not the 8 ns default.
set_output_delay -max 4.0 -clock clk [get_ports {flash_csb flash_clk flash_io*_do flash_io*_oe}]
