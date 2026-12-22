// =============================================================================
// Full-scale standalone validator: drives the REAL q_tokens.hex / k_tokens.hex
// (4094 tokens each) through edsa_top, with random per-token stalls matching
// the real UVM driver, completely OUTSIDE UVM. Expected accum = 372482.
// =============================================================================
`timescale 1ns/1ps

module full_hex_tb;

    localparam int DATA_WIDTH  = 8;
    localparam int INDEX_WIDTH = 12;
    localparam int W_WIDTH     = 16;
    localparam int EOS_DELAY   = 4;
    localparam int N_TOKENS    = 4094;
    localparam int MAX_STALL   = 4;

    logic clk = 0, rst_n = 0;
    always #5 clk = ~clk;

    logic signed [DATA_WIDTH-1:0] q_threshold = 8'sd24;
    logic signed [DATA_WIDTH-1:0] k_threshold = 8'sd24;

    logic q_valid_in, k_valid_in;
    logic signed [DATA_WIDTH-1:0] q_data_in, k_data_in;
    logic q_eos_in, k_eos_in;
    logic q_ready_out, k_ready_out;

    logic mac_valid_out;
    logic signed [31:0] mac_accum_out;

    edsa_top #(
        .DATA_WIDTH(DATA_WIDTH), .INDEX_WIDTH(INDEX_WIDTH),
        .W_WIDTH(W_WIDTH), .EOS_DELAY(EOS_DELAY)
    ) dut (
        .clk(clk), .rst_n(rst_n),
        .q_valid_in(q_valid_in), .q_data_in(q_data_in),
        .q_threshold_in(q_threshold), .q_eos_in(q_eos_in), .q_ready_out(q_ready_out),
        .k_valid_in(k_valid_in), .k_data_in(k_data_in),
        .k_threshold_in(k_threshold), .k_eos_in(k_eos_in), .k_ready_out(k_ready_out),
        .mac_valid_out(mac_valid_out), .mac_accum_out(mac_accum_out)
    );

    logic signed [7:0] q_tokens [0:N_TOKENS-1];
    logic signed [7:0] k_tokens [0:N_TOKENS-1];

    initial begin
        $readmemh("q_tokens.hex", q_tokens);
        $readmemh("k_tokens.hex", k_tokens);
    end

    task automatic drive_q(input logic signed [7:0] d, input bit eos);
        automatic int stall;
        @(posedge clk);
        q_valid_in <= 1'b1;
        q_data_in  <= d;
        q_eos_in   <= eos;
        do @(posedge clk); while (!q_ready_out);
        q_valid_in <= 1'b0;
        q_eos_in   <= 1'b0;
        if (!eos) begin
            stall = $urandom_range(0, MAX_STALL);
            repeat (stall) @(posedge clk);
        end
    endtask

    task automatic drive_k(input logic signed [7:0] d, input bit eos);
        automatic int stall;
        @(posedge clk);
        k_valid_in <= 1'b1;
        k_data_in  <= d;
        k_eos_in   <= eos;
        do @(posedge clk); while (!k_ready_out);
        k_valid_in <= 1'b0;
        k_eos_in   <= 1'b0;
        if (!eos) begin
            stall = $urandom_range(0, MAX_STALL);
            repeat (stall) @(posedge clk);
        end
    endtask

    integer qi;
    initial begin
        q_valid_in = 0; q_data_in = 0; q_eos_in = 0;
        wait(rst_n);
        @(posedge clk);
        for (qi = 0; qi < N_TOKENS; qi = qi + 1)
            drive_q(q_tokens[qi], (qi == N_TOKENS-1));
    end

    integer ki;
    initial begin
        k_valid_in = 0; k_data_in = 0; k_eos_in = 0;
        wait(rst_n);
        @(posedge clk);
        for (ki = 0; ki < N_TOKENS; ki = ki + 1)
            drive_k(k_tokens[ki], (ki == N_TOKENS-1));
    end

    initial begin
        rst_n = 0;
        repeat(5) @(posedge clk);
        rst_n = 1;
    end

    longint cyc_count = 0;
    always @(posedge clk) if (rst_n) cyc_count <= cyc_count + 1;

    always @(posedge clk) begin
        if (mac_valid_out) begin
            $display("[FINAL] t=%0t cycles=%0d mac_accum_out=%0d  (expected 372482)",
                $time, cyc_count, mac_accum_out);
            if (mac_accum_out == 32'sd372482)
                $display("=== PASS ===");
            else
                $display("=== FAIL  diff=%0d ===", 32'sd372482 - mac_accum_out);
            $finish;
        end
    end

    initial begin
        #50_000_000;
        $display("=== TIMEOUT - simulation did not complete ===");
        $finish;
    end

endmodule
