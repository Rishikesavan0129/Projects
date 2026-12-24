`timescale 1ns/1ps
module hafiz_sva (hafiz_if v);
  wire dmem_write = v.mem_ready && (|v.mem_wstrb) &&
                    (v.mem_addr >= 32'h1000_0000) && (v.mem_addr < 32'h1000_1000);

  a_reset_quiet: assert property (@(posedge v.clk)
      (!v.rst_n && $past(!v.rst_n, 2)) |-> (!v.sram_wen && !v.habituated && !v.npu_irq && v.ser_tx))
    else $error("outputs active during reset");

  a_event_or_habituated: assert property (@(posedge v.clk) disable iff (!v.rst_n)
      !(v.sram_wen && v.habituated))
    else $error("MANI reported event and habituated together");

  a_eval_has_result: assert property (@(posedge v.clk) disable iff (!v.rst_n)
      v.x_valid |=> (v.sram_wen ^ v.habituated))
    else $error("MANI gave no decision for a valid sample");

  a_irq_is_event: assert property (@(posedge v.clk) disable iff (!v.rst_n)
      v.npu_irq == v.sram_wen)
    else $error("NPU interrupt and SRAM write disagree");

  a_no_lost_store: assert property (@(posedge v.clk) disable iff (!v.rst_n)
      dmem_write |-> !$past(v.sram_wen))
    else $error("CPU store acknowledged while MANI owned the data RAM");

  a_no_trap: assert property (@(posedge v.clk) disable iff (!v.rst_n) !v.trap)
    else $error("CPU trapped");

  c_store_stalled: cover property (@(posedge v.clk) v.dmem_stall);
  c_fifo_full:     cover property (@(posedge v.clk) v.full);
endmodule
