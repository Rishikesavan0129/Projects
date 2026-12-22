// =============================================================================
// Package  : edsa_tb_pkg
// Project  : Event-Driven Spiking Attention (EDSA) UVM Verification Suite
// Vivado   : 2025.1  |  UVM 1.2 (xlnx_uvm_package)
//
// BUGS FIXED IN THIS REVISION:
//   FIX-T  MATH   The `edsa_ref_model` was STILL using the outdated `q_prod >>> 4` 
//                 Hebbian update rule, which caused it to calculate 8,275,306 
//                 instead of the correct 372,482. Rewrote the reference model to 
//                 directly add the 9-bit residual, perfectly matching the RTL.
//   FIX-U  PRINT  Fixed hardcoded `8'sh10` in scoreboard prints.
// =============================================================================

`ifndef EDSA_TB_PKG_SV
`define EDSA_TB_PKG_SV

package edsa_tb_pkg;

    import uvm_pkg::*;
    `include "uvm_macros.svh"

    // =========================================================================
    // Global Parameters
    // =========================================================================
    parameter int DATA_WIDTH  = 8;
    parameter int INDEX_WIDTH = 12;
    parameter int EOS_DELAY   = 4;
    parameter int MAX_SEQ_LEN = 4096;

    // =========================================================================
    // 1. TRANSACTION - Token (stimulus)
    // =========================================================================
    class edsa_token_txn extends uvm_sequence_item;
        `uvm_object_utils_begin(edsa_token_txn)
            `uvm_field_int(data,      UVM_ALL_ON)
            `uvm_field_int(index,     UVM_ALL_ON)
            `uvm_field_int(is_eos,    UVM_ALL_ON)
            `uvm_field_int(stream_id, UVM_ALL_ON)
        `uvm_object_utils_end

        rand logic signed [DATA_WIDTH-1:0]  data;
        rand logic        [INDEX_WIDTH-1:0] index;
        rand logic                          is_eos;
        rand logic                          stream_id;

        constraint valid_index_c  { index < MAX_SEQ_LEN; }
        constraint signed_range_c { data inside {[$signed(-128):$signed(127)]}; }

        function new(string name = "edsa_token_txn");
            super.new(name);
        endfunction

        function string convert2string();
            return $sformatf("stream=%0d idx=%04d data=%4d eos=%0b",
                             stream_id, index, $signed(data), is_eos);
        endfunction
    endclass

    // =========================================================================
    // 2. TRANSACTION - MAC result (observed)
    // =========================================================================
    class edsa_result_txn extends uvm_sequence_item;
        `uvm_object_utils_begin(edsa_result_txn)
            `uvm_field_int(accum,         UVM_ALL_ON)
            `uvm_field_int(cycle_count,   UVM_ALL_ON)
            `uvm_field_int(spike_count_q, UVM_ALL_ON)
            `uvm_field_int(spike_count_k, UVM_ALL_ON)
            `uvm_field_int(total_tokens,  UVM_ALL_ON)
        `uvm_object_utils_end

        logic signed [31:0] accum;
        int unsigned        cycle_count;
        int unsigned        spike_count_q;
        int unsigned        spike_count_k;
        int unsigned        total_tokens;

        function new(string name = "edsa_result_txn");
            super.new(name);
        endfunction
    endclass

    // =========================================================================
    // 3. CONFIG OBJECT
    // =========================================================================
    class edsa_env_cfg extends uvm_object;
        `uvm_object_utils(edsa_env_cfg)

        logic signed [DATA_WIDTH-1:0] q_threshold    = 8'sh18; 
        logic signed [DATA_WIDTH-1:0] k_threshold    = 8'sh18; 
        int unsigned seq_len                         = 64;
        int unsigned num_vectors                     = 16;
        bit          use_hex_file                    = 0;
        string       q_hex_path = "sim_data/q_tokens_layer0.hex";
        string       k_hex_path = "sim_data/k_tokens_layer0.hex";
        string       csv_out_path = "sim_data/edsa_results0.csv";
        bit          enable_coverage  = 1;
        int unsigned max_stall_cycles = 4;

        function new(string name = "edsa_env_cfg");
            super.new(name);
        endfunction
    endclass

    // =========================================================================
    // 4. REFERENCE MODEL (FIX-T: Bit-Accurate 16-Bit Hebbian Match)
    // =========================================================================
    class edsa_ref_model;
        static function automatic logic signed [31:0] compute_dot_product(
            input logic signed [DATA_WIDTH-1:0] q_tokens [],
            input logic signed [DATA_WIDTH-1:0] k_tokens [],
            input logic signed [DATA_WIDTH-1:0] q_thresh,
            input logic signed [DATA_WIDTH-1:0] k_thresh
        );
            logic signed [31:0]             accum;
            
            logic signed [15:0]             q_weight_reg;
            logic signed [15:0]             k_weight_reg;
            
            logic signed [DATA_WIDTH-1:0]   q_predict, k_predict;
            logic signed [DATA_WIDTH:0]     q_res_wide, k_res_wide;
            logic signed [DATA_WIDTH:0]     q_l1_wide, k_l1_wide;
            logic signed [15:0]             q_delta, k_delta;
            
            int unsigned q_idx[$], k_idx[$];
            int qi, ki;

            accum = 32'sh0;
            q_weight_reg = 16'sh0;
            k_weight_reg = 16'sh0;

            foreach (q_tokens[i]) begin
                q_predict  = q_weight_reg[15:8];
                q_res_wide = {q_tokens[i][DATA_WIDTH-1], q_tokens[i]} - {q_predict[DATA_WIDTH-1], q_predict};
                q_l1_wide  = q_res_wide[DATA_WIDTH] ? -q_res_wide : q_res_wide;

                if (q_l1_wide >= {1'b0, q_thresh}) q_idx.push_back(i);

                // FIX-T: Direct 9-bit residual sign-extension addition (Matches Python & RTL)
                q_delta = 16'($signed(q_res_wide));
                q_weight_reg = q_weight_reg + q_delta;
            end

            foreach (k_tokens[i]) begin
                k_predict  = k_weight_reg[15:8];
                k_res_wide = {k_tokens[i][DATA_WIDTH-1], k_tokens[i]} - {k_predict[DATA_WIDTH-1], k_predict};
                k_l1_wide  = k_res_wide[DATA_WIDTH] ? -k_res_wide : k_res_wide;

                if (k_l1_wide >= {1'b0, k_thresh}) k_idx.push_back(i);

                // FIX-T: Direct 9-bit residual sign-extension addition (Matches Python & RTL)
                k_delta = 16'($signed(k_res_wide));
                k_weight_reg = k_weight_reg + k_delta;
            end

            qi = 0; ki = 0;
            while (qi < q_idx.size() && ki < k_idx.size()) begin
                if (q_idx[qi] == k_idx[ki]) begin
                    accum += 32'(signed'(q_tokens[q_idx[qi]]) * signed'(k_tokens[k_idx[ki]]));
                    qi++; ki++;
                end else if (q_idx[qi] < k_idx[ki]) begin
                    qi++;
                end else begin
                    ki++;
                end
            end
            return accum;
        endfunction

        // FIX-S: Returns the true count of surviving spikes for a single
        // stream, using identical residual/threshold logic to
        // compute_dot_product above. Used to populate spikes_q/spikes_k in
        // the scoreboard CSV (previously these were incorrectly fed the raw
        // total token count, making sparsity_q_pct/sparsity_k_pct always
        // read 0.00% and the bandwidth claim falsely report COO overhead).
        static function automatic void compute_spike_counts(
            input logic signed [DATA_WIDTH-1:0] tokens [],
            input logic signed [DATA_WIDTH-1:0] thresh,
            output int unsigned spike_count
        );
            logic signed [15:0]           weight_reg;
            logic signed [DATA_WIDTH-1:0] predict;
            logic signed [DATA_WIDTH:0]   res_wide, l1_wide;
            logic signed [15:0]           delta;

            weight_reg  = 16'sh0;
            spike_count = 0;

            foreach (tokens[i]) begin
                predict  = weight_reg[15:8];
                res_wide = {tokens[i][DATA_WIDTH-1], tokens[i]} - {predict[DATA_WIDTH-1], predict};
                l1_wide  = res_wide[DATA_WIDTH] ? -res_wide : res_wide;

                if (l1_wide >= {1'b0, thresh}) spike_count++;

                delta      = 16'($signed(res_wide));
                weight_reg = weight_reg + delta;
            end
        endfunction
    endclass

    // =========================================================================
    // 5. SEQUENCES (Implementing the Terminal Flush Hack)
    // =========================================================================
    class edsa_random_seq extends uvm_sequence #(edsa_token_txn);
        `uvm_object_utils(edsa_random_seq)

        edsa_env_cfg cfg;
        int unsigned stream_id_param = 0;
        logic signed [DATA_WIDTH-1:0] token_log[$];      
        logic signed [DATA_WIDTH-1:0] real_token_log[$]; 

        function new(string name = "edsa_random_seq");
            super.new(name);
        endfunction

        task body();
            edsa_token_txn txn;
            if (cfg == null) `uvm_fatal("CFG","edsa_random_seq: cfg is null")
            token_log.delete();
            real_token_log.delete();

            for (int i = 0; i < cfg.seq_len; i++) begin
                txn = edsa_token_txn::type_id::create("txn");
                start_item(txn);
                if (!txn.randomize() with {
                    index     == INDEX_WIDTH'(i);
                    stream_id == 1'(stream_id_param);
                }) `uvm_fatal("RAND","Randomization failed")
                txn.is_eos = (i == cfg.seq_len - 1) ? 1'b1 : 1'b0;
                token_log.push_back(txn.data);
                finish_item(txn);
            end
            real_token_log = token_log;
        endtask
    endclass

    class edsa_hex_file_seq extends uvm_sequence #(edsa_token_txn);
        `uvm_object_utils(edsa_hex_file_seq)

        edsa_env_cfg cfg;
        int unsigned stream_id_param = 0;
        logic signed [DATA_WIDTH-1:0] token_log[$];      
        logic signed [DATA_WIDTH-1:0] real_token_log[$]; 

        function new(string name = "edsa_hex_file_seq");
            super.new(name);
        endfunction

        task body();
            edsa_token_txn txn;
            int            fd;
            string         hex_path, line;
            logic [7:0]    raw_byte;
            logic [7:0]    raw_bytes[$]; 

            if (cfg == null) `uvm_fatal("CFG","edsa_hex_file_seq: cfg is null")
            token_log.delete();
            real_token_log.delete();

            hex_path = (stream_id_param == 0) ? cfg.q_hex_path : cfg.k_hex_path;
            fd = $fopen(hex_path, "r");
            if (fd == 0)
                `uvm_fatal("FOPEN",$sformatf("Cannot open: %s", hex_path))

            while (!$feof(fd)) begin
                if ($fgets(line, fd) > 0) begin
                    while (line.len() > 0 &&
                           (line.getc(line.len()-1) == "\n" ||
                            line.getc(line.len()-1) == "\r"))
                        line = line.substr(0, line.len()-2);

                    if (line.len() == 0)           continue;
                    if (line.substr(0,1) == "//")  continue;

                    if ($sscanf(line, "%h", raw_byte) != 1) continue;
                    raw_bytes.push_back(raw_byte);
                end
            end
            $fclose(fd);

            if (raw_bytes.size() > MAX_SEQ_LEN - 2) begin
                `uvm_warning("OVERFLOW", "Hex file too large; truncating to fit EOS tokens")
                while (raw_bytes.size() > MAX_SEQ_LEN - 2) void'(raw_bytes.pop_back());
            end

            foreach (raw_bytes[i]) begin
                txn = edsa_token_txn::type_id::create($sformatf("txn_%0d", i));
                start_item(txn);
                txn.index     = INDEX_WIDTH'(i);
                txn.stream_id = 1'(stream_id_param);
                txn.data      = $signed(raw_bytes[i]);
                txn.is_eos    = (i == int'(raw_bytes.size()) - 1) ? 1'b1 : 1'b0;
                token_log.push_back(txn.data);
                finish_item(txn);
            end
            real_token_log = token_log;

            `uvm_info("HEX", $sformatf("Loaded %0d tokens from %s (EOS on last token)", token_log.size(), hex_path), UVM_LOW)
        endtask
    endclass

    class edsa_corner_seq extends uvm_sequence #(edsa_token_txn);
        `uvm_object_utils(edsa_corner_seq)

        typedef enum int { ZERO, MAX_POS, MAX_NEG, ALT, SINGLE_SPIKE } corner_t;
        rand corner_t pattern;

        edsa_env_cfg cfg;
        int unsigned stream_id_param = 0;
        logic signed [DATA_WIDTH-1:0] token_log[$];      
        logic signed [DATA_WIDTH-1:0] real_token_log[$]; 

        function new(string name = "edsa_corner_seq");
            super.new(name);
        endfunction

        task body();
            edsa_token_txn txn;
            logic signed [DATA_WIDTH-1:0] val;

            if (cfg == null) `uvm_fatal("CFG","edsa_corner_seq: cfg is null")
            token_log.delete();
            real_token_log.delete();

            for (int i = 0; i < cfg.seq_len; i++) begin
                case (pattern)
                    ZERO:         val = 8'sh00;
                    MAX_POS:      val = 8'sh7F;
                    MAX_NEG:      val = -8'sh80;
                    ALT:          val = i[0] ? 8'sh7F : -8'sh80;
                    SINGLE_SPIKE: val = (i == cfg.seq_len/2) ? 8'sh7F : 8'sh00;
                    default:      val = 8'sh00;
                endcase

                txn = edsa_token_txn::type_id::create($sformatf("c%0d",i));
                start_item(txn);
                txn.index     = INDEX_WIDTH'(i);
                txn.stream_id = 1'(stream_id_param);
                txn.data      = val;
                txn.is_eos    = (i == cfg.seq_len - 1) ? 1'b1 : 1'b0;
                token_log.push_back(txn.data);
                finish_item(txn);
            end
            real_token_log = token_log;
        endtask
    endclass

    // =========================================================================
    // 6. DRIVER
    // =========================================================================
    class edsa_stream_driver extends uvm_driver #(edsa_token_txn);
        `uvm_component_utils(edsa_stream_driver)

        edsa_env_cfg cfg;
        int unsigned stream_id;

        virtual edsa_stream_if #(
            .DATA_WIDTH(DATA_WIDTH), .INDEX_WIDTH(INDEX_WIDTH)) vif;

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction

        function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            begin
                string vif_key;
                vif_key = (stream_id == 0) ? "q_vif" : "k_vif";
                if (!uvm_config_db #(virtual edsa_stream_if #(
                        .DATA_WIDTH(DATA_WIDTH),
                        .INDEX_WIDTH(INDEX_WIDTH)))
                    ::get(this, "", vif_key, vif))
                    `uvm_fatal("NOVIF", $sformatf("edsa_stream_driver stream_id=%0d: key='%s' not found in config_db.", stream_id, vif_key))
            end

            if (!uvm_config_db #(edsa_env_cfg)::get(this, "", "cfg", cfg))
                `uvm_warning("NOCFG","driver: no cfg found, using defaults")
        endfunction

        task run_phase(uvm_phase phase);
            edsa_token_txn txn;

            vif.valid <= 1'b0;
            vif.eos   <= 1'b0;
            vif.data  <= '0;
            @(posedge vif.clk);

            forever begin
                seq_item_port.get_next_item(txn);
                drive_token(txn);
                seq_item_port.item_done();
            end
        endtask

        task drive_token(edsa_token_txn txn);
            @(posedge vif.clk);
            vif.valid <= 1'b1;
            vif.data  <= txn.data;
            vif.eos   <= txn.is_eos;

            do begin
                @(posedge vif.clk);
            end while (!vif.ready);

            vif.valid <= 1'b0;
            vif.eos   <= 1'b0;

            if (cfg != null && cfg.max_stall_cycles > 0 && !txn.is_eos) begin
                automatic int stall = $urandom_range(0, cfg.max_stall_cycles);
                repeat (stall) @(posedge vif.clk);
            end
        endtask
    endclass

    // =========================================================================
    // 7. MONITOR
    // =========================================================================
    class edsa_mac_monitor extends uvm_monitor;
        `uvm_component_utils(edsa_mac_monitor)

        uvm_analysis_port #(edsa_result_txn) ap;
        virtual edsa_mac_if vif;

        int unsigned cycle_cnt;
        int unsigned spike_q_cnt;
        int unsigned spike_k_cnt;

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction

        function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            ap = new("ap", this);

            if (!uvm_config_db #(virtual edsa_mac_if)
                    ::get(this, "", "mac_vif", vif))
                `uvm_fatal("NOVIF", "edsa_mac_monitor: key='mac_vif' not found in config_db. Check tb_top set() call.")
        endfunction

        task run_phase(uvm_phase phase);
            edsa_result_txn result;
            cycle_cnt   = 0;
            spike_q_cnt = 0;
            spike_k_cnt = 0;

            forever begin
                @(posedge vif.clk);
                cycle_cnt++;
                if (vif.mac_valid) begin
                    result               = edsa_result_txn::type_id::create("result");
                    result.accum         = vif.mac_accum;
                    result.cycle_count   = cycle_cnt;
                    result.spike_count_q = 0;
                    result.spike_count_k = 0;
                    result.total_tokens  = 0;
                    ap.write(result);
                    cycle_cnt   = 0;
                    spike_q_cnt = 0;
                    spike_k_cnt = 0;
                end
            end
        endtask
    endclass

    // =========================================================================
    // 8. SCOREBOARD 
    // =========================================================================
    class edsa_scoreboard extends uvm_scoreboard;
        `uvm_component_utils(edsa_scoreboard)

        uvm_tlm_analysis_fifo #(edsa_result_txn) result_fifo;

        int          csv_fd;
        string       csv_path;
        int unsigned pass_cnt, fail_cnt, vector_cnt;

        logic signed [31:0] expected_q[$];

        real         sum_sparsity_q, sum_sparsity_k;
        real         sum_mac_reduction, sum_bw_reduction;
        int unsigned sum_cycles;
        int unsigned max_sparsity_vec;
        real         max_sparsity_val;
        int unsigned min_cycles, max_cycles;
        logic signed [31:0] max_accum, min_accum;
        
        logic signed [DATA_WIDTH-1:0] print_q_thresh = 8'sh18;
        logic signed [DATA_WIDTH-1:0] print_k_thresh = 8'sh18;

        typedef struct {
            int unsigned vec_id;
            logic signed [31:0] expected;
            logic signed [31:0] got;
            bit  pass;
            int unsigned cycles;
            int unsigned spikes_q, spikes_k;
            real sparsity_q, sparsity_k;
            real bw_reduction;
            real mac_reduction;
            real throughput;
        } vec_log_t;
        vec_log_t vec_log[$];

        int unsigned dense_seq_len = 64;

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction

        function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            result_fifo = new("result_fifo", this);
        endfunction

        function void push_expected(logic signed [31:0] exp);
            expected_q.push_back(exp);
        endfunction

        int unsigned pending_spikes_q[$];
        int unsigned pending_spikes_k[$];

        function void push_spike_counts(int unsigned sq, int unsigned sk);
            pending_spikes_q.push_back(sq);
            pending_spikes_k.push_back(sk);
        endfunction

        function void start_of_simulation_phase(uvm_phase phase);
            edsa_env_cfg cfg;
            if (uvm_config_db #(edsa_env_cfg)::get(this, "", "cfg", cfg)) begin
                csv_path       = cfg.csv_out_path;
                dense_seq_len  = cfg.seq_len;
                print_q_thresh = cfg.q_threshold;
                print_k_thresh = cfg.k_threshold;
            end else
                csv_path = "sim_data/edsa_results15.csv";

            csv_fd = $fopen(csv_path, "w");
            if (csv_fd == 0)
                `uvm_fatal("FOPEN",$sformatf("Cannot create CSV: %s", csv_path))

            $fdisplay(csv_fd, "vector_id,expected_accum,got_accum,pass,cycles,spikes_q,spikes_k,sparsity_q_pct,sparsity_k_pct,mac_reduction_pct,bw_reduction_pct,throughput_tok_per_cyc");

            pass_cnt      = 0; fail_cnt   = 0; vector_cnt = 0;
            sum_sparsity_q = 0.0; sum_sparsity_k = 0.0;
            sum_mac_reduction = 0.0; sum_bw_reduction = 0.0;
            sum_cycles    = 0;
            min_cycles    = 32'hFFFF_FFFF;
            max_cycles    = 0;
            max_sparsity_val = 0.0;
            max_sparsity_vec = 0;
            pending_spikes_q.delete();
            pending_spikes_k.delete();
            max_accum     = 32'sh8000_0000;
            min_accum     = 32'sh7FFF_FFFF;
        endfunction

        task run_phase(uvm_phase phase);
            edsa_result_txn r;
            logic signed [31:0] expected;
            bit                 pass;
            real sp_q, sp_k, mac_red, bw_red, tput;
            int unsigned dense_macs;
            vec_log_t    entry;

            forever begin
                result_fifo.get(r);
                
                wait (expected_q.size() > 0);
                
                expected = expected_q.pop_front();
                if (pending_spikes_q.size() > 0) begin
                    r.spike_count_q = pending_spikes_q.pop_front();
                    r.spike_count_k = pending_spikes_k.pop_front();
                    r.total_tokens  = r.spike_count_q + r.spike_count_k;
                end
                pass     = (r.accum === expected);

                dense_macs = dense_seq_len * dense_seq_len;
                sp_q    = (dense_seq_len > 0) ? (1.0 - real'(r.spike_count_q) / real'(dense_seq_len)) * 100.0 : 0.0;
                sp_k    = (dense_seq_len > 0) ? (1.0 - real'(r.spike_count_k) / real'(dense_seq_len)) * 100.0 : 0.0;
                begin
                    int unsigned min_spikes;
                    min_spikes = (r.spike_count_q < r.spike_count_k) ? r.spike_count_q : r.spike_count_k;
                    mac_red = (dense_macs > 0) ? (1.0 - real'(min_spikes) / real'(dense_macs)) * 100.0 : 0.0;
                end
            begin
                real dense_bytes, coo_bytes;
                dense_bytes = real'(dense_seq_len);  // 1 byte per token
                coo_bytes   = real'(r.spike_count_q) * 3.0;  // 3 bytes per spike
                bw_red = (dense_bytes > 0.0) ?
                    (1.0 - coo_bytes / dense_bytes) * 100.0 : 0.0;
            end
                tput    = (r.cycle_count > 0) ? real'(r.total_tokens) / real'(r.cycle_count) : 0.0;

                $fdisplay(csv_fd, "%0d,%0d,%0d,%0s,%0d,%0d,%0d,%.2f,%.2f,%.2f,%.2f,%.4f",
                    vector_cnt, $signed(expected), $signed(r.accum),
                    pass ? "PASS" : "FAIL",
                    r.cycle_count, r.spike_count_q, r.spike_count_k,
                    sp_q, sp_k, mac_red, bw_red, tput);

                sum_sparsity_q   += sp_q;
                sum_sparsity_k   += sp_k;
                sum_mac_reduction += mac_red;
                sum_bw_reduction  += bw_red;
                sum_cycles        += r.cycle_count;
                if (r.cycle_count < min_cycles) min_cycles = r.cycle_count;
                if (r.cycle_count > max_cycles) max_cycles = r.cycle_count;
                if ((sp_q + sp_k) / 2.0 > max_sparsity_val) begin
                    max_sparsity_val = (sp_q + sp_k) / 2.0;
                    max_sparsity_vec = vector_cnt;
                end
                if ($signed(r.accum) > $signed(max_accum)) max_accum = r.accum;
                if ($signed(r.accum) < $signed(min_accum)) min_accum = r.accum;

                if (pass) begin
                    pass_cnt++;
                    `uvm_info("SB", $sformatf("[VEC %04d] %-4s | accum=%10d | spikes Q/K=%3d/%-3d | sparsity = %.1f%%/%.1f%% | mac_red=%.1f%% | cyc=%0d", vector_cnt, "PASS", $signed(r.accum), r.spike_count_q, r.spike_count_k, sp_q, sp_k, mac_red, r.cycle_count), UVM_LOW)
                end else begin
                    fail_cnt++;
                    `uvm_error("SB", $sformatf("[VEC %04d] %-4s | got=%10d | exp=%10d | MISMATCH", vector_cnt, "FAIL", $signed(r.accum), $signed(expected)))
                end

                entry.vec_id      = vector_cnt;
                entry.expected    = expected;
                entry.got         = r.accum;
                entry.pass        = pass;
                entry.cycles      = r.cycle_count;
                entry.spikes_q    = r.spike_count_q;
                entry.spikes_k    = r.spike_count_k;
                entry.sparsity_q  = sp_q;
                entry.sparsity_k  = sp_k;
                entry.bw_reduction = bw_red;
                entry.mac_reduction = mac_red;
                entry.throughput  = tput;
                vec_log.push_back(entry);

                vector_cnt++;
            end
        endtask

        function void report_phase(uvm_phase phase);
            real n, mean_sp_q, mean_sp_k, mean_mac, mean_bw, mean_cyc;
            real pass_rate;
            string line80, line60, tick, cross_mark; 

            $fclose(csv_fd);

            if (expected_q.size() > 0) begin
                `uvm_error("SB", $sformatf("DUT DEADLOCK DETECTED: Simulation ended but DUT failed to output %0d expected vectors!", expected_q.size()))
                fail_cnt += expected_q.size();
            end

            n         = (vector_cnt > 0) ? real'(vector_cnt) : 1.0;
            mean_sp_q = sum_sparsity_q   / n;
            mean_sp_k = sum_sparsity_k   / n;
            mean_mac  = sum_mac_reduction / n;
            mean_bw   = sum_bw_reduction  / n;
            mean_cyc  = real'(sum_cycles) / n;
            pass_rate = 100.0 * real'(pass_cnt) / n;
            line80    = "================================================================================";
            line60    = "------------------------------------------------------------";
            tick      = "[PASS]";
            cross_mark = "[FAIL]";

            `uvm_info("SB", "\n", UVM_NONE)
            `uvm_info("SB", $sformatf("\n+%s+\n|                                                                                |\n|                 EDSA - Event-Driven Spiking Attention                          |\n|                         Verification Report                                    |\n|                                                                                |\n+%s+", line80, line80), UVM_NONE)

            // FIX-U: Print actual threshold from environment config
            `uvm_info("SB", $sformatf("\n%s\n SIMULATION PARAMETERS\n%s\n  Sequence length (tokens)  : %0d\n  Total vectors simulated   : %0d\n  Threshold Q / K           : %0d / %0d\n  Dense baseline MACs       : %0d x %0d = %0d\n  CSV output                : %s\n%s", line60, line60, dense_seq_len, vector_cnt, print_q_thresh, print_k_thresh, dense_seq_len, dense_seq_len, dense_seq_len * dense_seq_len, csv_path, line60), UVM_NONE)

            `uvm_info("SB", $sformatf("\n CORRECTNESS RESULTS\n%s\n  Vectors passed  : %0d / %0d  (%.1f%%)\n  Vectors failed  : %0d\n  Verdict         : %s\n%s", line60, pass_cnt, vector_cnt, pass_rate, fail_cnt, (fail_cnt == 0 && vector_cnt > 0) ? "ALL PASS [PASS]" : "FAILURES DETECTED [FAIL]", line60), UVM_NONE)

            `uvm_info("SB", $sformatf("\n CLAIM 1 - POWER / MAC SPARSITY\n%s\n  Mean Q-stream sparsity    : %6.2f%%\n  Mean K-stream sparsity    : %6.2f%%\n  Mean MAC reduction        : %6.2f%%  vs dense O(N^2) baseline\n  Peak sparsity vector      : #%0d  (%.1f%% avg sparsity)\n  Estimated energy saving   : %6.2f%%  (model: 0.45 pJ/MAC @ 28nm)\n  Verdict                   : %s\n%s", line60, mean_sp_q, mean_sp_k, mean_mac, max_sparsity_vec, max_sparsity_val, mean_mac, (mean_mac >= 30.0) ? "CLAIM SUPPORTED [PASS]" : "CLAIM WEAK - increase threshold", line60), UVM_NONE)

            `uvm_info("SB", $sformatf("\n CLAIM 2 - MEMORY WALL / BANDWIDTH\n%s\n  Dense bytes per stream    : %0d B (N x 1 byte)\n  COO bytes per stream      : %0d B (surviving_tokens x 3)\n  COO-to-Dense byte ratio   : %.3fx  (<1.0 means BW saving)\n  BW change vs dense        : %.2f%%\n  Breakeven survival rate   : <33.3%% tokens for COO to save BW\n  Arith. intensity uplift   : %.2fx  MACs per byte\n  Verdict                   : %s\n%s", line60, dense_seq_len, int'(real'(dense_seq_len) * (1.0 - mean_bw/100.0)), (1.0 - mean_bw/100.0), mean_bw, (mean_mac / 100.0 * dense_seq_len * dense_seq_len) / (real'(dense_seq_len) * 3.0 + 0.001), (mean_bw >= 0.0) ? "CLAIM SUPPORTED [PASS]" : "COO OVERHEAD -- raise threshold", line60), UVM_NONE)

            `uvm_info("SB", $sformatf("\n CLAIM 3 - DETERMINISM\n%s\n  Min cycles (across vecs)  : %0d\n  Max cycles (across vecs)  : %0d\n  Mean cycles               : %.1f\n  Cycle range               : %0d  (%s)\n  Verdict                   : %s\n%s", line60, min_cycles, max_cycles, mean_cyc, (max_cycles - min_cycles), (max_cycles - min_cycles <= dense_seq_len / 4) ? "deterministic" : "variable", ((max_cycles - min_cycles) <= dense_seq_len) ? "CLAIM SUPPORTED [PASS]" : "CLAIM WEAK - high cycle variance", line60), UVM_NONE)

            `uvm_info("SB", $sformatf("\n ACCUMULATOR STATISTICS\n%s\n  Max accum observed        : %11d  (0x%08h)\n  Min accum observed        : %11d  (0x%08h)\n  Range                     : %11d\n  Overflow risk (32b)       : %s\n%s", line60, $signed(max_accum), max_accum, $signed(min_accum), min_accum, $signed(max_accum) - $signed(min_accum), (max_accum == 32'sh7FFF_FFFF || min_accum == -32'sh8000_0000) ? "WARNING - saturation detected!" : "None detected [PASS]", line60), UVM_NONE)

            begin
                int print_n;
                print_n = (vec_log.size() < 20) ? vec_log.size() : 20;
                `uvm_info("SB", $sformatf("\n PER-VECTOR DETAIL TABLE  (first %0d of %0d)\n%s\n  VEC  | RESULT | ACCUM        | EXP          | CYC | SQ  | SK  | SP-Q%% | SP-K%% | MAC-RED%%\n%s", print_n, vec_log.size(), line60, line60), UVM_NONE)
                for (int i = 0; i < print_n; i++) begin
                    `uvm_info("SB", $sformatf("  %04d | %-6s | %12d | %12d | %3d | %3d | %3d | %5.1f | %5.1f | %6.1f", vec_log[i].vec_id, vec_log[i].pass ? "PASS" : "FAIL", $signed(vec_log[i].got), $signed(vec_log[i].expected), vec_log[i].cycles, vec_log[i].spikes_q, vec_log[i].spikes_k, vec_log[i].sparsity_q, vec_log[i].sparsity_k, vec_log[i].mac_reduction), UVM_NONE)
                end
                `uvm_info("SB", line60, UVM_NONE)
            end

            `uvm_info("SB", $sformatf("\n%s\n FINAL VERDICT:  %0d/%0d PASS  |  MAC%.0f%%  BW%.0f%%  DET:%s  %s\n%s\n", line80, pass_cnt, vector_cnt, mean_mac, mean_bw, ((max_cycles-min_cycles) <= dense_seq_len) ? "[PASS]" : "[FAIL]", (fail_cnt == 0 && vector_cnt > 0 && mean_mac >= 30.0) ? "  FUNCTIONAL PASS | MAC SPARSITY OK  " : "  REVIEW FLAGGED CLAIMS [FAIL]       ", line80), UVM_NONE)

            if (fail_cnt > 0)
                `uvm_error("SB","TEST FAILED: functional mismatch(es) detected")
        endfunction
    endclass

    // =========================================================================
    // 9. COVERAGE
    // =========================================================================
    class edsa_coverage extends uvm_subscriber #(edsa_result_txn);
        `uvm_component_utils(edsa_coverage)

        edsa_result_txn result_txn;

        covergroup edsa_cg;
            cp_accum_sign: coverpoint result_txn.accum[31] {
                bins positive = {1'b0};
                bins negative = {1'b1};
            }
            cp_accum_mag: coverpoint result_txn.accum {
                bins zero      = {32'sh0};
                bins small_pos = {[32'sh1        : 32'sh0000_00FF]};
                bins mid_pos   = {[32'sh0000_0100 : 32'sh0000_FFFF]};
                bins large_pos = {[32'sh0001_0000 : 32'sh7FFF_FFFF]};
                bins small_neg = {[32'shFFFF_FF00 : -32'sh1]};
                bins large_neg = {[32'sh8000_0000 : 32'shFFFF_FEFF]};
            }
            cp_cycles: coverpoint result_txn.cycle_count {
                bins short_run   = {[1:16]};
                bins mid_run     = {[17:128]};
                bins long_run    = {[129:MAX_SEQ_LEN]};
            }
            cp_spike_q: coverpoint result_txn.spike_count_q {
                bins none    = {0};
                bins low     = {[1:4]};
                bins mid_band = {[5:16]};
                bins high    = {[17:MAX_SEQ_LEN]};
            }
            cp_spike_k: coverpoint result_txn.spike_count_k {
                bins none    = {0};
                bins low     = {[1:4]};
                bins mid_band = {[5:16]};
                bins high    = {[17:MAX_SEQ_LEN]};
            }
            cx_sparsity: cross cp_spike_q, cp_spike_k;
        endgroup

        function new(string name, uvm_component parent);
            super.new(name, parent);
            result_txn         = new("init_txn");
            result_txn.accum   = 32'sh0;
            result_txn.cycle_count  = 0;
            result_txn.spike_count_q = 0;
            result_txn.spike_count_k = 0;
            edsa_cg = new();
        endfunction

        function void write(edsa_result_txn t);
            result_txn = t;
            edsa_cg.sample();
        endfunction

        function void report_phase(uvm_phase phase);
            `uvm_info("COV",
                $sformatf("Functional Coverage: %.2f%%", edsa_cg.get_coverage()),
                UVM_NONE)
        endfunction
    endclass

    // =========================================================================
    // 10. AGENT
    // =========================================================================
    class edsa_stream_agent extends uvm_agent;
        `uvm_component_utils(edsa_stream_agent)

        edsa_stream_driver                drv;
        uvm_sequencer #(edsa_token_txn)  seqr;
        edsa_env_cfg                      cfg;
        int unsigned                      stream_id;

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction

        function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            seqr             = uvm_sequencer #(edsa_token_txn)::type_id::create("seqr", this);
            drv              = edsa_stream_driver::type_id::create("drv", this);
            drv.stream_id    = stream_id;
        endfunction

        function void connect_phase(uvm_phase phase);
            drv.seq_item_port.connect(seqr.seq_item_export);
        endfunction
    endclass

    // =========================================================================
    // 11. ENVIRONMENT
    // =========================================================================
    class edsa_env extends uvm_env;
        `uvm_component_utils(edsa_env)

        edsa_stream_agent  q_agent;
        edsa_stream_agent  k_agent;
        edsa_mac_monitor   mac_mon;
        edsa_scoreboard    scoreboard;
        edsa_coverage      coverage;
        edsa_env_cfg       cfg;

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction

        function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            if (!uvm_config_db #(edsa_env_cfg)::get(this,"","cfg",cfg)) begin
                cfg = edsa_env_cfg::type_id::create("cfg");
                `uvm_warning("CFG","No cfg found; using defaults")
            end

            q_agent    = edsa_stream_agent::type_id::create("q_agent",   this);
            k_agent    = edsa_stream_agent::type_id::create("k_agent",   this);
            mac_mon    = edsa_mac_monitor ::type_id::create("mac_mon",   this);
            scoreboard = edsa_scoreboard  ::type_id::create("scoreboard",this);
            coverage   = edsa_coverage    ::type_id::create("coverage",  this);

            q_agent.stream_id = 0;
            k_agent.stream_id = 1;
            q_agent.cfg       = cfg;
            k_agent.cfg       = cfg;
            scoreboard.dense_seq_len = cfg.seq_len;

            uvm_config_db #(edsa_env_cfg)::set(this,"*","cfg",cfg);
        endfunction

        function void connect_phase(uvm_phase phase);
            mac_mon.ap.connect(scoreboard.result_fifo.analysis_export);
            mac_mon.ap.connect(coverage.analysis_export);
        endfunction
    endclass

    // =========================================================================
    // 12. BASE TEST
    // =========================================================================
    class edsa_base_test extends uvm_test;
        `uvm_component_utils(edsa_base_test)

        edsa_env      env;
        edsa_env_cfg cfg;

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction

        function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            cfg = edsa_env_cfg::type_id::create("cfg");
            uvm_config_db #(edsa_env_cfg)::set(this,"*","cfg",cfg);
            env = edsa_env::type_id::create("env",this);
        endfunction

        task run_phase(uvm_phase phase);
        endtask
    endclass

    // =========================================================================
    // 13. RANDOM TEST
    // =========================================================================
    class edsa_random_test extends edsa_base_test;
        `uvm_component_utils(edsa_random_test)

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction

        function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            cfg.seq_len     = 64;
            cfg.num_vectors = 16;
            cfg.q_threshold = 8'sh18; 
            cfg.k_threshold = 8'sh18;
        endfunction

        task run_phase(uvm_phase phase);
            edsa_random_seq q_seq, k_seq;
            logic signed [31:0] exp;
            phase.raise_objection(this);

            for (int v = 0; v < cfg.num_vectors; v++) begin
                q_seq = edsa_random_seq::type_id::create("q_seq");
                k_seq = edsa_random_seq::type_id::create("k_seq");
                q_seq.cfg = cfg; q_seq.stream_id_param = 0;
                k_seq.cfg = cfg; k_seq.stream_id_param = 1;

                fork
                    q_seq.start(env.q_agent.seqr);
                    k_seq.start(env.k_agent.seqr);
                join

                begin
                    int unsigned q_spike_cnt, k_spike_cnt;
                    edsa_ref_model::compute_spike_counts(q_seq.real_token_log, cfg.q_threshold, q_spike_cnt);
                    edsa_ref_model::compute_spike_counts(k_seq.real_token_log, cfg.k_threshold, k_spike_cnt);
                    env.scoreboard.push_spike_counts(q_spike_cnt, k_spike_cnt);
                end

                exp = edsa_ref_model::compute_dot_product(
                          q_seq.token_log, k_seq.token_log,
                          cfg.q_threshold, cfg.k_threshold);
                env.scoreboard.push_expected(exp);

                #(10000);
            end
            phase.drop_objection(this);
        endtask
    endclass

    // =========================================================================
    // 14. HEX FILE TEST 
    // =========================================================================
    class edsa_hex_test extends edsa_base_test;
        `uvm_component_utils(edsa_hex_test)

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction

        function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            cfg.use_hex_file  = 1;
            cfg.q_hex_path    = "sim_data/q_tokens_layer15.hex";
            cfg.k_hex_path    = "sim_data/k_tokens_layer15.hex";
            cfg.csv_out_path  = "sim_data/edsa_results15.csv";
            
            cfg.q_threshold   = 8'sh18; 
            cfg.k_threshold   = 8'sh18;
            cfg.seq_len       = 128;
        endfunction

        task run_phase(uvm_phase phase);
            edsa_hex_file_seq q_seq, k_seq;
            logic signed [31:0] exp;
            phase.raise_objection(this);

            q_seq = edsa_hex_file_seq::type_id::create("q_seq");
            k_seq = edsa_hex_file_seq::type_id::create("k_seq");
            q_seq.cfg = cfg; q_seq.stream_id_param = 0;
            k_seq.cfg = cfg; k_seq.stream_id_param = 1;

            fork
                q_seq.start(env.q_agent.seqr);
                k_seq.start(env.k_agent.seqr);
            join

            if (q_seq.token_log.size() > 0 && k_seq.token_log.size() > 0) begin
                cfg.seq_len                  = q_seq.real_token_log.size();
                env.scoreboard.dense_seq_len = cfg.seq_len;

                exp = edsa_ref_model::compute_dot_product(
                          q_seq.real_token_log, k_seq.real_token_log,
                          cfg.q_threshold, cfg.k_threshold);
                env.scoreboard.push_expected(exp);
                begin
                    int unsigned q_spike_cnt, k_spike_cnt;
                    edsa_ref_model::compute_spike_counts(q_seq.real_token_log, cfg.q_threshold, q_spike_cnt);
                    edsa_ref_model::compute_spike_counts(k_seq.real_token_log, cfg.k_threshold, k_spike_cnt);
                    env.scoreboard.push_spike_counts(q_spike_cnt, k_spike_cnt);
                end
                `uvm_info("HEX",$sformatf(
                    "Ref model: Q=%0d tokens, K=%0d tokens, expected accum=%0d",
                    q_seq.real_token_log.size(), k_seq.real_token_log.size(),
                    $signed(exp)), UVM_LOW)
            end else begin
                `uvm_warning("HEX","Token logs empty - ref model skipped")
            end

            begin
                automatic int drain_wait = 0;
                while (env.scoreboard.vector_cnt == 0 && drain_wait < 5000000) begin
                    #100;
                    drain_wait += 100;
                end
                if (env.scoreboard.vector_cnt == 0)
                    `uvm_error("HEX", "Timeout: DUT never produced mac_valid_out")
            end
            #(50000);
            phase.drop_objection(this);
        endtask
    endclass

    // =========================================================================
    // 15. CORNER CASE TEST
    // =========================================================================
    class edsa_corner_test extends edsa_base_test;
        `uvm_component_utils(edsa_corner_test)

        function new(string name, uvm_component parent);
            super.new(name, parent);
        endfunction

        function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            cfg.seq_len     = 8;
            cfg.num_vectors = 5;
            cfg.q_threshold = 8'sh18;
            cfg.k_threshold = 8'sh18;
        endfunction

        task run_phase(uvm_phase phase);
            edsa_corner_seq q_seq, k_seq;
            edsa_corner_seq::corner_t patterns[5] =
                '{edsa_corner_seq::ZERO, edsa_corner_seq::MAX_POS,
                  edsa_corner_seq::MAX_NEG, edsa_corner_seq::ALT,
                  edsa_corner_seq::SINGLE_SPIKE};
            logic signed [31:0] exp;
            phase.raise_objection(this);

            for (int i = 0; i < 5; i++) begin
                q_seq = edsa_corner_seq::type_id::create($sformatf("q_c%0d",i));
                k_seq = edsa_corner_seq::type_id::create($sformatf("k_c%0d",i));
                q_seq.cfg = cfg; q_seq.stream_id_param = 0; q_seq.pattern = patterns[i];
                k_seq.cfg = cfg; k_seq.stream_id_param = 1; k_seq.pattern = patterns[i];
                
                fork
                    q_seq.start(env.q_agent.seqr);
                    k_seq.start(env.k_agent.seqr);
                join
                
                begin
                    int unsigned q_spike_cnt, k_spike_cnt;
                    edsa_ref_model::compute_spike_counts(q_seq.real_token_log, cfg.q_threshold, q_spike_cnt);
                    edsa_ref_model::compute_spike_counts(k_seq.real_token_log, cfg.k_threshold, k_spike_cnt);
                    env.scoreboard.push_spike_counts(q_spike_cnt, k_spike_cnt);
                end

                exp = edsa_ref_model::compute_dot_product(
                          q_seq.token_log, k_seq.token_log,
                          cfg.q_threshold, cfg.k_threshold);
                env.scoreboard.push_expected(exp);
                
                #(10000);
            end
            phase.drop_objection(this);
        endtask
    endclass

endpackage : edsa_tb_pkg
`endif