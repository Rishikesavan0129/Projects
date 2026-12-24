`timescale 1ns / 1ps

module mani_block #( 
   parameter int DATA_W  = 16,
   parameter int ACCUM_W = 2*DATA_W + 1,
   parameter int DELTA_W = DATA_W   + 1
)(
   input  logic                 clk,
   input  logic                 rst_n,
   // From EDNMP
   input  logic [DATA_W-1:0]    x_curr,
   input  logic                 x_valid,
   //Config(CSR bus)
   input  logic [DATA_W-1:0]    th_hab, // habituation threshold
   // SRAM write-back interface
   output logic [DATA_W-1:0]    sram_wdata,
   output logic                 sram_wen, // write enable
   //NPU interrupt
   output logic                 npu_irq,  // async IRQ to INT8 NPU
   // Diagnostics
   output logic [DATA_W-1:0]    x_prev_r, //expose for debug/readback
   output logic [DELTA_W-1:0]   delta_out,
   output logic                 habituated //pulse: sample habituated
);

   // --- State register: prev valid data point ---------------------------------
   logic [DATA_W-1:0]  x_prev;
   
   // --- Combinational delta ---------------------------------------------------
   logic [DELTA_W-1:0] diff;
   logic [DELTA_W-1:0] delta;
   logic               event_flag;
   
   always_comb begin
      // I/Q samples are two's complement: sign-extend before subtracting
      diff  = {x_curr[DATA_W-1], x_curr} - {x_prev[DATA_W-1], x_prev};
      delta = diff[DELTA_W-1] ? (~diff + 1'b1) : diff;
      
      event_flag = (delta > th_hab);
   end

   // --- Sequential: update prev, drive outputs --------------------------------
   always_ff @(posedge clk or negedge rst_n) begin
      if (!rst_n) begin
         x_prev     <= '0;
         sram_wdata <= '0;
         sram_wen   <= 1'b0;
         npu_irq    <= 1'b0;
         habituated <= 1'b0;
         delta_out  <= '0;
      end else begin
         // Defaults - single-cycle pulses
         sram_wen   <= 1'b0;
         npu_irq    <= 1'b0;
         habituated <= 1'b0;

         if (x_valid) begin
            delta_out <= delta;
            if (event_flag) begin
               // --- Condition B: genuine event ---
               x_prev     <= x_curr;       // update habituation register
               sram_wdata <= x_curr;
               sram_wen   <= 1'b1;         // allow SRAM write
               npu_irq    <= 1'b1;         // wake INT8 NPU
            end else begin
               // --- Condition A: habituated, stay silent ---
               habituated <= 1'b1;
            end
         end
      end
   end

   // Expose prev register for CSR readback (PicoRV32 debug)
   assign x_prev_r = x_prev;

endmodule