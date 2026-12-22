// =============================================================================
// Module   : edsa_tb_top
// Project  : EDSA UVM Verification  -  Vivado 2025.1 / sim_1
//
// PROBE-FIX: Added hierarchical $monitor/$fwrite probes tapping directly into
//            dut internals (u_q_squelch, u_k_squelch, u_sparse_mac) to capture
//            every spike emission and every MAC accumulate/EOS event with full
//            index/data/cycle info, written to sim_data/edsa_probe.csv.
//            This gives ground truth from the actual xsim run instead of any
//            external model, so we can diff it directly against the Python
//            golden trace and find exactly where the two diverge.
// =============================================================================

`timescale 1ns/1ps

`include "uvm_macros.svh"
import uvm_pkg::*;
import edsa_tb_pkg::*;

`default_nettype none

module edsa_tb_top;

    // -------------------------------------------------------------------------
    // Clock & Reset
    // -------------------------------------------------------------------------
    localparam real CLK_NS = 10.0;  // 100 MHz

    logic clk, rst_n;
    initial  clk  = 1'b0;
    always #(CLK_NS / 2.0) clk = ~clk;

    initial begin
        rst_n = 1'b0;
        repeat (8) @(posedge clk);
        @(negedge clk);
        rst_n = 1'b1;
        `uvm_info("TOP","Reset released", UVM_NONE)
    end

    // -------------------------------------------------------------------------
    // Threshold signals (overridden by tests via cfg, driven here at default)
    // -------------------------------------------------------------------------
    logic signed [DATA_WIDTH-1:0] q_threshold = 8'sh18;
    logic signed [DATA_WIDTH-1:0] k_threshold = 8'sh18;

    // -------------------------------------------------------------------------
    // Interface instantiation
    // -------------------------------------------------------------------------
    edsa_stream_if #(.DATA_WIDTH(DATA_WIDTH),.INDEX_WIDTH(INDEX_WIDTH))
        q_if(.clk(clk));

    edsa_stream_if #(.DATA_WIDTH(DATA_WIDTH),.INDEX_WIDTH(INDEX_WIDTH))
        k_if(.clk(clk));

    edsa_mac_if mac_if(.clk(clk));

    // -------------------------------------------------------------------------
    // DUT
    // -------------------------------------------------------------------------
    edsa_top #(
        .DATA_WIDTH  (DATA_WIDTH),
        .INDEX_WIDTH (INDEX_WIDTH),
        .EOS_DELAY   (EOS_DELAY)
    ) dut (
        .clk             (clk),
        .rst_n           (rst_n),
        .q_threshold_in  (q_threshold),
        .k_threshold_in  (k_threshold),
        .q_valid_in      (q_if.valid),
        .q_data_in       (q_if.data),
        .q_eos_in        (q_if.eos),
        .q_ready_out     (q_if.ready),
        .k_valid_in      (k_if.valid),
        .k_data_in       (k_if.data),
        .k_eos_in        (k_if.eos),
        .k_ready_out     (k_if.ready),
        .mac_valid_out   (mac_if.mac_valid),
        .mac_accum_out   (mac_if.mac_accum)
    );

    // -------------------------------------------------------------------------
    // PROBE: tap directly into DUT internals
    // -------------------------------------------------------------------------
    integer probe_fd;
    longint unsigned cyc_count;

    initial begin
        probe_fd = $fopen("sim_data/edsa_probe.csv", "w");
        $fwrite(probe_fd, "cyc,event,stream,index,data,accum,q_valid,k_valid,q_idx,k_idx,q_data,k_data,q_eos,k_eos\n");
        cyc_count = 0;
    end

    always @(posedge clk) begin
        if (rst_n) cyc_count <= cyc_count + 1;
    end

    // Probe: log every time the packer ACCEPTS a spike from the squelch (push event)
    always @(posedge clk) begin
        if (rst_n) begin
            if (dut.u_q_squelch.rx_valid_out && dut.u_q_squelch.rx_ready_in) begin
                $fwrite(probe_fd, "%0d,Q_SQUELCH_EMIT,Q,%0d,%0d,,,,,,,,,\n",
                    cyc_count, dut.u_q_squelch.rx_index_out, dut.u_q_squelch.rx_data_out);
            end
            if (dut.u_k_squelch.rx_valid_out && dut.u_k_squelch.rx_ready_in) begin
                $fwrite(probe_fd, "%0d,K_SQUELCH_EMIT,K,%0d,%0d,,,,,,,,,\n",
                    cyc_count, dut.u_k_squelch.rx_index_out, dut.u_k_squelch.rx_data_out);
            end
        end
    end

    // Probe: log every time the packer's COO output is accepted by the MAC
    always @(posedge clk) begin
        if (rst_n) begin
            if (dut.u_q_packer.coo_valid_out && dut.u_sparse_mac.q_ready_out) begin
                $fwrite(probe_fd, "%0d,Q_MAC_CONSUME,Q,%0d,%0d,,,,,,,,,\n",
                    cyc_count, dut.u_q_packer.coo_index_out, dut.u_q_packer.coo_data_out);
            end
            if (dut.u_k_packer.coo_valid_out && dut.u_sparse_mac.k_ready_out) begin
                $fwrite(probe_fd, "%0d,K_MAC_CONSUME,K,%0d,%0d,,,,,,,,,\n",
                    cyc_count, dut.u_k_packer.coo_index_out, dut.u_k_packer.coo_data_out);
            end
        end
    end

    // Probe: log every MAC accumulate event (index match) and EOS/drain event
    always @(posedge clk) begin
        if (rst_n) begin
            if (dut.u_sparse_mac.q_valid_in && dut.u_sparse_mac.k_valid_in &&
                (dut.u_sparse_mac.q_index_in == dut.u_sparse_mac.k_index_in)) begin
                $fwrite(probe_fd, "%0d,MAC_ACCUM,MATCH,%0d,,%0d,1,1,%0d,%0d,%0d,%0d,%0d,%0d\n",
                    cyc_count, dut.u_sparse_mac.q_index_in,
                    dut.u_sparse_mac.accumulator + dut.u_sparse_mac.mac_product,
                    dut.u_sparse_mac.q_index_in, dut.u_sparse_mac.k_index_in,
                    dut.u_sparse_mac.q_data_in, dut.u_sparse_mac.k_data_in,
                    dut.u_sparse_mac.q_eos_in, dut.u_sparse_mac.k_eos_in);
            end
            if (dut.u_sparse_mac.q_eos_active && dut.u_sparse_mac.k_eos_active &&
                !dut.u_sparse_mac.q_valid_in && !dut.u_sparse_mac.k_valid_in) begin
                $fwrite(probe_fd, "%0d,MAC_DRAIN_FIRE,EOS,,,%0d,0,0,,,,,,\n",
                    cyc_count, dut.u_sparse_mac.accumulator);
            end
            if (mac_if.mac_valid) begin
                $fwrite(probe_fd, "%0d,MAC_VALID_OUT,FINAL,,,%0d,,,,,,,,\n",
                    cyc_count, mac_if.mac_accum);
                $fflush(probe_fd);
            end
        end
    end

    final begin
        $fclose(probe_fd);
    end

    // -------------------------------------------------------------------------
    // Register interfaces in UVM config DB
    // -------------------------------------------------------------------------
    initial begin
        uvm_config_db #(virtual edsa_stream_if #(
            .DATA_WIDTH(DATA_WIDTH), .INDEX_WIDTH(INDEX_WIDTH)))
            ::set(null, "*", "q_vif", q_if);

        uvm_config_db #(virtual edsa_stream_if #(
            .DATA_WIDTH(DATA_WIDTH), .INDEX_WIDTH(INDEX_WIDTH)))
            ::set(null, "*", "k_vif", k_if);

        uvm_config_db #(virtual edsa_mac_if)
            ::set(null, "*", "mac_vif", mac_if);
    end

    initial run_test("edsa_hex_test");

    initial begin
        #50_000_000;
        `uvm_fatal("TIMEOUT","Simulation exceeded 50 ms")
    end

endmodule : edsa_tb_top

`default_nettype wire