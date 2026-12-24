`timescale 1ns/1ps
module tb_top;
  import uvm_pkg::*;
  import hafiz_pkg::*;

  logic clk = 0;
  always #5 clk = ~clk;
  hafiz_if vif (clk);

  wire       csb, sck;
  wire [3:0] oe, dout, din, io;
  for (genvar g = 0; g < 4; g++) begin : pad
    assign io[g]  = oe[g] ? dout[g] : 1'bz;
    assign din[g] = io[g];
  end

  hafiz_soc_top dut (
    .clk(clk), .resetn(vif.rst_n),
    .sensor_wr_en(vif.wr_en), .i_in(vif.i_in), .q_in(vif.q_in),
    .trap(vif.trap), .ser_tx(vif.ser_tx), .ser_rx(1'b1),
    .flash_csb(csb), .flash_clk(sck),
    .flash_io0_oe(oe[0]), .flash_io1_oe(oe[1]), .flash_io2_oe(oe[2]), .flash_io3_oe(oe[3]),
    .flash_io0_do(dout[0]), .flash_io1_do(dout[1]), .flash_io2_do(dout[2]), .flash_io3_do(dout[3]),
    .flash_io0_di(din[0]), .flash_io1_di(din[1]), .flash_io2_di(din[2]), .flash_io3_di(din[3]),
    .mani_status_out(), .mani_xprev_out(), .mani_npu_irq(), .mani_habituated(),
    .mani_sram_wen(), .mani_sram_wdata(), .mani_delta_out(),
    .npu_result(), .npu_result_valid()
  );

  spiflash flash (.csb(csb), .clk(sck), .io0(io[0]), .io1(io[1]), .io2(io[2]), .io3(io[3]));

  // observation taps
  assign vif.full       = dut.ednmp_full;
  assign vif.empty      = dut.ednmp_empty;
  assign vif.rd_en      = dut.ednmp_rd_en_r;
  assign vif.rd_data    = dut.ednmp_rd_data;
  assign vif.x_valid    = dut.mani_x_valid_wire;
  assign vif.x_curr     = dut.mani_x_curr_wire;
  assign vif.sram_wen   = dut.mani_sram_wen;
  assign vif.habituated = dut.mani_habituated;
  assign vif.npu_irq    = dut.mani_npu_irq;
  assign vif.delta_out  = dut.mani_delta_out;
  assign vif.pcpi_valid = dut.pcpi_valid;
  assign vif.pcpi_ready = dut.pcpi_ready;
  assign vif.pcpi_insn  = dut.pcpi_insn;
  assign vif.pcpi_rs1   = dut.pcpi_rs1;
  assign vif.pcpi_rs2   = dut.pcpi_rs2;
  assign vif.pcpi_rd    = dut.pcpi_rd;
  assign vif.dmem_stall = dut.dmem_stall;
  assign vif.mem_ready  = dut.mem_ready;
  assign vif.mem_wstrb  = dut.mem_wstrb;
  assign vif.mem_addr   = dut.mem_addr;

  hafiz_sva sva (vif);

  initial begin
    vif.rst_n = 0;
    repeat (10) @(negedge clk);
    vif.rst_n = 1;
  end

  initial begin
    uvm_config_db#(virtual hafiz_if)::set(null, "*", "vif", vif);
    run_test("hafiz_test");
  end
endmodule
