// =============================================================================
//  bouncer_buffer_energy
//  Sparsity Squelch Engine — Dual Ping-Pong Bank IQ Buffer
//
//  Input energy filter of the H.A.F.I.Z. SoC.
//
//  Operation:
//    Each incoming IQ sample has its energy computed as E = I^2 + Q^2.
//    If E > threshold the sample is written into the active ping-pong bank
//    and counted as a valid write.
//    If E <= threshold the sample is squelched (dropped) and counted in
//    squelched_cnt. No memory write occurs, saving dynamic power.
//
//  Dual-bank ping-pong:
//    bank_0 and bank_1 each hold DEPTH entries of width 2*D_WIDTH.
//    wr_bank fills; when full it swaps and signals bank_ready.
//    rd_bank drains independently.
//
//  Target Board : Digilent Nexys A7-100T (xc7a100tcsg324-1)
// =============================================================================

module bouncer_buffer_energy #(
    parameter D_WIDTH   = 16,
    parameter DEPTH     = 64
)(
    input  wire                         clk,
    input  wire                         rst_n,

    // ------------------------------------------------------------------ Write
    input  wire                         wr_en,
    input  wire        [D_WIDTH-1:0]    i_in,
    input  wire        [D_WIDTH-1:0]    q_in,
    input  wire        [15:0]           threshold,
    output wire                         full,

    // ------------------------------------------------------------------ Read
    input  wire                         rd_en,
    output wire [2*D_WIDTH-1:0]         rd_data,
    output wire                         empty,
    output wire                         valid_out,

    // ---------------------------------------------------------------- Metrics
    output wire                         active_bank,
    output reg  [31:0]                  total_writes,
    output reg  [31:0]                  squelched_cnt
);

    // -------------------------------------------------------------------------
    //  Local parameters
    // -------------------------------------------------------------------------
    localparam PTR_WIDTH = $clog2(DEPTH);

    // -------------------------------------------------------------------------
    //  Dual ping-pong memory banks
    //  Each slot stores concatenated {I[D_WIDTH-1:0], Q[D_WIDTH-1:0]}
    // -------------------------------------------------------------------------
    reg [2*D_WIDTH-1:0] bank_0 [0:DEPTH-1];
    reg [2*D_WIDTH-1:0] bank_1 [0:DEPTH-1];

    // -------------------------------------------------------------------------
    //  Control registers
    // -------------------------------------------------------------------------
    reg [PTR_WIDTH-1:0] wr_ptr, rd_ptr;
    reg                 wr_bank, rd_bank;
    reg [1:0]           bank_ready;

    // -------------------------------------------------------------------------
    //  Sparsity Engine - 3-stage pipeline
    //    1: register the sample   2: E = I^2 + Q^2   3: compare and write
    // -------------------------------------------------------------------------
    reg                 s1_valid, s2_valid;
    reg [D_WIDTH-1:0]   s1_i, s1_q, s2_i, s2_q;
    reg [2*D_WIDTH:0]   s2_energy;
    wire                valid_event;

    always @(posedge clk) begin
        if (!rst_n) begin
            s1_valid <= 1'b0;
            s2_valid <= 1'b0;
        end else begin
            s1_valid <= wr_en;
            s2_valid <= s1_valid;
        end
        s1_i      <= i_in;
        s1_q      <= q_in;
        s2_i      <= s1_i;
        s2_q      <= s1_q;
        s2_energy <= ($signed(s1_i) * $signed(s1_i)) +
                     ($signed(s1_q) * $signed(s1_q));
    end

    // Keep the sample when its energy is above the programmed threshold
    assign valid_event = (s2_energy > {{(2*D_WIDTH-15){1'b0}}, threshold});

    // -------------------------------------------------------------------------
    //  Sequential core
    // -------------------------------------------------------------------------
    always @(posedge clk) begin
        if (!rst_n) begin
            wr_ptr        <= {PTR_WIDTH{1'b0}};
            rd_ptr        <= {PTR_WIDTH{1'b0}};
            wr_bank       <= 1'b0;
            rd_bank       <= 1'b0;
            bank_ready    <= 2'b00;
            total_writes  <= 32'd0;
            squelched_cnt <= 32'd0;
        end else begin

            // ------------------------------------------------------------------
            //  WRITE PATH — sparsity gated
            // ------------------------------------------------------------------
            if (s2_valid && !full) begin
                if (valid_event) begin
                    // Above threshold: write to active bank
                    if (wr_bank == 1'b0)
                        bank_0[wr_ptr] <= {s2_i, s2_q};
                    else
                        bank_1[wr_ptr] <= {s2_i, s2_q};

                    total_writes <= total_writes + 1'b1;

                    if (wr_ptr == DEPTH - 1) begin
                        bank_ready[wr_bank] <= 1'b1;
                        wr_bank             <= ~wr_bank;
                        wr_ptr              <= {PTR_WIDTH{1'b0}};
                    end else begin
                        wr_ptr <= wr_ptr + 1'b1;
                    end

                end else begin
                    // Below threshold: squelch — count only, no write
                    squelched_cnt <= squelched_cnt + 1'b1;
                end
            end

            // ------------------------------------------------------------------
            //  READ PATH
            // ------------------------------------------------------------------
            if (rd_en && !empty) begin
                if (rd_ptr == DEPTH - 1) begin
                    bank_ready[rd_bank] <= 1'b0;
                    rd_bank             <= ~rd_bank;
                    rd_ptr              <= {PTR_WIDTH{1'b0}};
                end else begin
                    rd_ptr <= rd_ptr + 1'b1;
                end
            end

        end
    end

    // -------------------------------------------------------------------------
    //  Output assignments
    // -------------------------------------------------------------------------
    assign full        = bank_ready[wr_bank];
    assign empty       = !bank_ready[rd_bank];
    assign rd_data     = (rd_bank == 1'b0) ? bank_0[rd_ptr] : bank_1[rd_ptr];
    assign valid_out   = !empty;
    assign active_bank = wr_bank;

endmodule
