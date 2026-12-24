// =============================================================================
// hafiz_soc_top.v  -  Complete H.A.F.I.Z. SoC Integration Top
// =============================================================================
`default_nettype none

module hafiz_soc_top #(
  parameter integer MEM_WORDS     = 16,     // REDUCED: 64 Bytes to prevent ABC Optimizer hang
  parameter integer DATA_WORDS    = 16,     // REDUCED: 64 Bytes to prevent ABC Optimizer hang
  parameter integer FIFO_DEPTH    = 64,     // EDNMP bank depth
  parameter integer EDNMP_THRESH  = 500,    // I²+Q² energy threshold
  parameter integer MANI_TH_INIT  = 32      // MANI default th_hab (0x20)
)(
  input  wire        clk,
  input  wire        resetn,               

  // --- Sensor front-end (ADC) -----------------------------------------------
  input  wire        sensor_wr_en,
  input  wire        [15:0] i_in,
  input  wire        [15:0] q_in,

  // --- Debug / verification outputs -----------------------------------------
  output wire [31:0] mani_status_out,      
  output wire [15:0] mani_xprev_out,
  output wire        mani_npu_irq,
  output wire        mani_habituated,
  output wire        mani_sram_wen,
  output wire [15:0] mani_sram_wdata,
  output wire [16:0] mani_delta_out,
  output wire        trap,                 

  // --- NPU result (for testbench verification) ------------------------------
  output wire [31:0] npu_result,
  output wire        npu_result_valid,

  // --- UART ------------------------------------------------------------------
  output wire        ser_tx,
  input  wire        ser_rx,

  // --- SPI boot flash (split in/out/enable, ready for IO pads) ---------------
  output wire        flash_csb,
  output wire        flash_clk,
  output wire        flash_io0_oe, flash_io1_oe, flash_io2_oe, flash_io3_oe,
  output wire        flash_io0_do, flash_io1_do, flash_io2_do, flash_io3_do,
  input  wire        flash_io0_di, flash_io1_di, flash_io2_di, flash_io3_di
);

  // ==========================================================================
  // 1. CLOCKS, RESETS & LOCALPARAMS
  // ==========================================================================
  wire rst_n = resetn;

  localparam integer IMEM_AW = $clog2(MEM_WORDS);
  localparam integer DMEM_AW = $clog2(DATA_WORDS);

  // ==========================================================================
  // 2. PicoRV32 CPU signals
  // ==========================================================================
  wire        mem_valid, mem_instr, mem_ready;
  wire [31:0] mem_addr,  mem_wdata, mem_rdata;
  wire [ 3:0] mem_wstrb;

  wire        pcpi_valid, pcpi_wr, pcpi_ready, pcpi_wait;
  wire [31:0] pcpi_insn,  pcpi_rs1, pcpi_rs2, pcpi_rd;
  wire [31:0] irq;
  wire [31:0] eoi;

  wire        mem_la_read, mem_la_write;
  wire [31:0] mem_la_addr, mem_la_wdata;
  wire [ 3:0] mem_la_wstrb;
  wire        trace_valid;
  wire [35:0] trace_data;

  // ==========================================================================
  // 3. PicoRV32 INSTANTIATION
  // ==========================================================================
  picorv32 #(
    .ENABLE_MUL     (1),
    .ENABLE_DIV     (1),
    .ENABLE_PCPI    (1),
    .REGS_INIT_ZERO (1),
    .ENABLE_IRQ     (1),
    .ENABLE_IRQ_QREGS(0),
    .PROGADDR_RESET (32'h0010_0000),   // boot from SPI flash
    .PROGADDR_IRQ   (32'h0010_0010)
  ) cpu (
    .clk         (clk),
    .resetn      (rst_n),
    .trap        (trap),
    .mem_valid   (mem_valid),
    .mem_instr   (mem_instr),
    .mem_ready   (mem_ready),
    .mem_addr    (mem_addr),
    .mem_rdata   (mem_rdata),
    .mem_wdata   (mem_wdata),
    .mem_wstrb   (mem_wstrb),
    .mem_la_read (mem_la_read),
    .mem_la_write(mem_la_write),
    .mem_la_addr (mem_la_addr),
    .mem_la_wdata(mem_la_wdata),
    .mem_la_wstrb(mem_la_wstrb),
    .pcpi_valid  (pcpi_valid),
    .pcpi_insn   (pcpi_insn),
    .pcpi_rs1    (pcpi_rs1),
    .pcpi_rs2    (pcpi_rs2),
    .pcpi_wr     (pcpi_wr),
    .pcpi_rd     (pcpi_rd),
    .pcpi_wait   (pcpi_wait),
    .pcpi_ready  (pcpi_ready),
    .irq         (irq),
    .eoi         (eoi),
    .trace_valid (trace_valid),
    .trace_data  (trace_data)
  );

  // ==========================================================================
  // 4. NPU PCPI WRAPPER
  // ==========================================================================
  wire [31:0] npu_rd_wire;
  wire        npu_wr_wire, npu_ready_wire, npu_wait_wire;

  npu_pcpi_wrapper npu_wrapper (
    .clk         (clk),
    .rst_n       (rst_n),
    .pcpi_valid  (pcpi_valid),
    .pcpi_insn   (pcpi_insn),
    .pcpi_rs1    (pcpi_rs1),
    .pcpi_rs2    (pcpi_rs2),
    .pcpi_wr     (npu_wr_wire),
    .pcpi_rd     (npu_rd_wire),
    .pcpi_wait   (npu_wait_wire),
    .pcpi_ready  (npu_ready_wire)
  );

  assign pcpi_wr    = npu_wr_wire;
  assign pcpi_rd    = npu_rd_wire;
  assign pcpi_wait  = npu_wait_wire;
  assign pcpi_ready = npu_ready_wire;
  assign npu_result       = npu_rd_wire;
  assign npu_result_valid = npu_wr_wire;

  // ==========================================================================
  // 5. EDNMP - BOUNCER BUFFER ENERGY
  // ==========================================================================
  wire [31:0] ednmp_rd_data;
  wire        ednmp_valid_out;
  wire        ednmp_empty;
  wire        ednmp_full;
  wire        ednmp_active_bank;
  reg  [15:0] reg_ednmp_thresh;   // CSR 0x2000_0000
  reg         ednmp_rd_en_r;

  bouncer_buffer_energy #(
    .D_WIDTH   (16),
    .DEPTH     (FIFO_DEPTH)
  ) u_ednmp (
    .clk         (clk),
    .rst_n       (rst_n),
    .wr_en       (sensor_wr_en),
    .i_in        (i_in),
    .q_in        (q_in),
    .threshold   (reg_ednmp_thresh),
    .full        (ednmp_full),
    .rd_en       (ednmp_rd_en_r),
    .rd_data     (ednmp_rd_data),
    .empty       (ednmp_empty),
    .valid_out   (ednmp_valid_out),
    .active_bank (ednmp_active_bank)
  );

  // ==========================================================================
  // 6. MANI BLOCK - TEMPORAL HABITUATION UNIT
  // ==========================================================================
  wire [15:0] mani_th_hab_csr;   
  wire        mani_x_valid_wire;
  wire [15:0] mani_x_curr_wire;

  localparam integer I_CHAN_OFFSET = 16;
  assign mani_x_curr_wire  = ednmp_rd_data[I_CHAN_OFFSET +: 16];
  assign mani_x_valid_wire = ednmp_valid_out & ~ednmp_empty;

  always @(posedge clk or negedge rst_n) begin
    if (!rst_n) ednmp_rd_en_r <= 1'b0;
    else        ednmp_rd_en_r <= mani_x_valid_wire & (mani_sram_wen | mani_habituated);
  end

  mani_block #(
    .DATA_W  (16),
    .DELTA_W (17)
  ) u_mani (
    .clk        (clk),
    .rst_n      (rst_n),
    .x_curr     (mani_x_curr_wire),
    .x_valid    (mani_x_valid_wire),
    .th_hab     (mani_th_hab_csr),
    .sram_wdata (mani_sram_wdata),
    .sram_wen   (mani_sram_wen),
    .npu_irq    (mani_npu_irq),
    .x_prev_r   (mani_xprev_out),
    .delta_out  (mani_delta_out),
    .habituated (mani_habituated)
  );

  assign mani_status_out = {13'b0, mani_delta_out, mani_sram_wen, mani_habituated};
  // IRQ 0-2 are used inside PicoRV32; IRQ3 = filter bank ready, IRQ4 = MANI event
  assign irq = {27'b0, mani_npu_irq, ednmp_valid_out, 3'b000};

  // ==========================================================================
  // 7. MEMORY CONTROL LOGIC & REGISTERS
  // ==========================================================================
  reg        mem_ready_r;
  reg [31:0] mem_rdata_r;
  reg [15:0] reg_mani_th_hab;   
  reg [DMEM_AW-1:0] mani_write_ptr;

  assign mani_th_hab_csr = reg_mani_th_hab;

  wire cpu_imem_wen = (mem_valid && !mem_ready_r && (mem_addr < 32'h00004000) && |mem_wstrb);
  wire cpu_dmem_wen = (mem_valid && !mem_ready_r && (mem_addr >= 32'h10000000 && mem_addr < 32'h10001000) && |mem_wstrb);

  // ==========================================================================
  // SPI FLASH (XIP) AND UART  - blocks from PicoSoC (ISC licence)
  // ==========================================================================
  wire flash_sel    = mem_valid && (mem_addr >= 32'h0010_0000 && mem_addr < 32'h0100_0000);
  wire uart_div_sel = mem_valid && (mem_addr == 32'h2000_0100);
  wire uart_dat_sel = mem_valid && (mem_addr == 32'h2000_0104);
  wire spi_cfg_sel  = mem_valid && (mem_addr == 32'h2000_0108);

  wire        flash_ready, uart_wait;
  wire [31:0] flash_rdata, uart_div_do, uart_dat_do, spi_cfg_do;

  // A CPU store to DMEM waits while MANI is writing, so it is never dropped
  wire dmem_stall = mem_valid && |mem_wstrb && mani_sram_wen &&
                    (mem_addr >= 32'h1000_0000 && mem_addr < 32'h1000_1000);

  spimemio u_spimemio (
    .clk(clk), .resetn(rst_n),
    .valid(flash_sel), .ready(flash_ready), .addr(mem_addr[23:0]), .rdata(flash_rdata),
    .flash_csb(flash_csb), .flash_clk(flash_clk),
    .flash_io0_oe(flash_io0_oe), .flash_io1_oe(flash_io1_oe),
    .flash_io2_oe(flash_io2_oe), .flash_io3_oe(flash_io3_oe),
    .flash_io0_do(flash_io0_do), .flash_io1_do(flash_io1_do),
    .flash_io2_do(flash_io2_do), .flash_io3_do(flash_io3_do),
    .flash_io0_di(flash_io0_di), .flash_io1_di(flash_io1_di),
    .flash_io2_di(flash_io2_di), .flash_io3_di(flash_io3_di),
    .cfgreg_we((spi_cfg_sel && !mem_ready_r) ? mem_wstrb : 4'b0000),
    .cfgreg_di(mem_wdata), .cfgreg_do(spi_cfg_do)
  );

  simpleuart u_uart (
    .clk(clk), .resetn(rst_n), .ser_tx(ser_tx), .ser_rx(ser_rx),
    .reg_div_we((uart_div_sel && !mem_ready_r) ? mem_wstrb : 4'b0000),
    .reg_div_di(mem_wdata), .reg_div_do(uart_div_do),
    .reg_dat_we(uart_dat_sel && !mem_ready_r && mem_wstrb[0]),
    .reg_dat_re(uart_dat_sel && !mem_ready_r && !(|mem_wstrb)),
    .reg_dat_di(mem_wdata), .reg_dat_do(uart_dat_do), .reg_dat_wait(uart_wait)
  );

  // ==========================================================================
  // 8. SYNCHRONOUS SRAM ARRAYS (Forced to Standard Cells via 1D Flattening)
  // ==========================================================================
  reg [(MEM_WORDS*32)-1:0] imem_flat;
  reg [(DATA_WORDS*32)-1:0] dmem_flat;

  // IMEM Write Port
  always @(posedge clk) begin
    if (cpu_imem_wen) begin
      if (mem_wstrb[0]) imem_flat[(mem_addr[2 +: IMEM_AW]*32) + 0  +: 8] <= mem_wdata[ 7: 0];
      if (mem_wstrb[1]) imem_flat[(mem_addr[2 +: IMEM_AW]*32) + 8  +: 8] <= mem_wdata[15: 8];
      if (mem_wstrb[2]) imem_flat[(mem_addr[2 +: IMEM_AW]*32) + 16 +: 8] <= mem_wdata[23:16];
      if (mem_wstrb[3]) imem_flat[(mem_addr[2 +: IMEM_AW]*32) + 24 +: 8] <= mem_wdata[31:24];
    end
  end

  // DMEM Write Port (Arbiter)
  always @(posedge clk) begin
    if (mani_sram_wen) begin
      dmem_flat[(mani_write_ptr*32) +: 32] <= {16'b0, mani_sram_wdata};
    end 
    else if (cpu_dmem_wen) begin
      if (mem_wstrb[0]) dmem_flat[(mem_addr[2 +: DMEM_AW]*32) + 0  +: 8] <= mem_wdata[ 7: 0];
      if (mem_wstrb[1]) dmem_flat[(mem_addr[2 +: DMEM_AW]*32) + 8  +: 8] <= mem_wdata[15: 8];
      if (mem_wstrb[2]) dmem_flat[(mem_addr[2 +: DMEM_AW]*32) + 16 +: 8] <= mem_wdata[23:16];
      if (mem_wstrb[3]) dmem_flat[(mem_addr[2 +: DMEM_AW]*32) + 24 +: 8] <= mem_wdata[31:24];
    end
  end

  // Pulling read ports OUTSIDE the async block to guarantee pure combinatorial MUX mapping
  wire [31:0] imem_read_comb = imem_flat[(mem_addr[2 +: IMEM_AW]*32) +: 32];
  wire [31:0] dmem_read_comb = dmem_flat[(mem_addr[2 +: DMEM_AW]*32) +: 32];

  // ==========================================================================
  // 9. MMIO CSR REGISTERS & READ DECODER
  // ==========================================================================
  always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      mem_ready_r      <= 1'b0;
      mem_rdata_r      <= 32'b0;
      reg_mani_th_hab  <= MANI_TH_INIT[15:0];
      reg_ednmp_thresh <= EDNMP_THRESH[15:0];
      mani_write_ptr   <= {DMEM_AW{1'b0}};
    end else begin
      mem_ready_r <= 1'b0;
      mem_rdata_r <= 32'b0;

      // Pointer Increment
      if (mani_sram_wen && mani_write_ptr < (DATA_WORDS - 1)) begin
        mani_write_ptr <= mani_write_ptr + 1'b1;
      end

      // Memory Read & CSR Bus
      if (mem_valid && !mem_ready_r && !flash_sel && !uart_wait && !dmem_stall) begin
        mem_ready_r <= 1'b1;

        if (mem_addr < 32'h00004000) begin
          mem_rdata_r <= imem_read_comb;
        end
        else if (mem_addr >= 32'h10000000 && mem_addr < 32'h10001000) begin
          mem_rdata_r <= dmem_read_comb;
        end
        else if (mem_addr == 32'h20000100) begin
          mem_rdata_r <= uart_div_do;
        end
        else if (mem_addr == 32'h20000104) begin
          mem_rdata_r <= uart_dat_do;
        end
        else if (mem_addr == 32'h20000108) begin
          mem_rdata_r <= spi_cfg_do;
        end
        else if (mem_addr == 32'h20000000) begin
          if (|mem_wstrb) reg_ednmp_thresh <= mem_wdata[15:0];
          mem_rdata_r <= {16'b0, reg_ednmp_thresh};
        end
        else if (mem_addr == 32'h20000010) begin
          if (|mem_wstrb) reg_mani_th_hab <= mem_wdata[15:0];
          mem_rdata_r <= {16'b0, reg_mani_th_hab};
        end
        else if (mem_addr == 32'h20000014) begin
          mem_rdata_r <= mani_status_out;
        end
        else if (mem_addr == 32'h20000018) begin
          mem_rdata_r <= {16'b0, mani_xprev_out};
        end
        else if (mem_addr == 32'h20000020) begin
          mem_rdata_r <= ednmp_rd_data;
        end
        else if (mem_addr == 32'h20000024) begin
          mem_rdata_r <= {31'b0, ednmp_valid_out};
        end
        else if (mem_addr == 32'h20000028) begin
          mem_rdata_r <= {15'b0, mani_delta_out};
        end
        else if (mem_addr == 32'h2000002C) begin
          mem_rdata_r <= { {(32-DMEM_AW){1'b0}}, mani_write_ptr };
        end
      end
    end
  end

  // ==========================================================================
  // 10. OUTPUT DRIVERS
  // ==========================================================================
  assign mem_ready = mem_ready_r | flash_ready;
  assign mem_rdata = flash_sel ? flash_rdata : mem_rdata_r;

endmodule
`default_nettype wire