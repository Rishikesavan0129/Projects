# Chip-level constraints with flash DDR mode enabled (all paths, 33 ns).
# The I/O delays are ASSUMED board budgets; revisit them for a real board.
create_clock -name clk -period 33.000 [get_ports clk_pad]
set_clock_uncertainty -setup 0.500 [get_clocks clk]
set_clock_uncertainty -hold  0.100 [get_clocks clk]

set in_pads  [get_ports {ser_rx_pad wr_en_pad i_pad[*] q_pad[*] flash_io_pad[*]}]
set out_pads [get_ports {ser_tx_pad trap_pad flash_csb_pad flash_clk_pad flash_io_pad[*]}]
set_input_delay  -max 4.0 -clock clk $in_pads
set_input_delay  -min 1.0 -clock clk $in_pads
set_output_delay -max 2.0 -clock clk $out_pads
set_output_delay -min 0.0 -clock clk $out_pads
set_input_transition 1.0 [get_ports {clk_pad resetn_pad ser_rx_pad wr_en_pad i_pad[*] q_pad[*] flash_io_pad[*]}]
set_load 10.0 $out_pads
set_false_path -from [get_ports resetn_pad]
set_max_fanout 10 [current_design]
