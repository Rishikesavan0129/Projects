`timescale 1ns/1ps
// All DUT signals the testbench drives or observes
interface hafiz_if (input logic clk);
  logic               rst_n;
  // driven by the sensor driver
  logic               wr_en;
  logic signed [15:0] i_in, q_in;
  // observed (connected to DUT internals in tb_top)
  logic               full, empty, rd_en;
  logic [31:0]        rd_data;
  logic               x_valid, sram_wen, habituated, npu_irq;
  logic [15:0]        x_curr;
  logic [16:0]        delta_out;
  logic               pcpi_valid, pcpi_ready;
  logic [31:0]        pcpi_insn, pcpi_rs1, pcpi_rs2, pcpi_rd;
  logic               dmem_stall, mem_ready, trap, ser_tx;
  logic [3:0]         mem_wstrb;
  logic [31:0]        mem_addr;

  // monitor samples the values present just before each rising edge
  clocking mon @(posedge clk);
    default input #1step;
    input rst_n, wr_en, i_in, q_in, full, empty, rd_en, rd_data, x_valid, sram_wen,
          habituated, npu_irq, x_curr, delta_out, pcpi_valid, pcpi_ready, pcpi_insn,
          pcpi_rs1, pcpi_rs2, pcpi_rd, dmem_stall, mem_ready, trap, ser_tx;
  endclocking
endinterface
