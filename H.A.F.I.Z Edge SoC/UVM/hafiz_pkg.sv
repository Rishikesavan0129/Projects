`timescale 1ns/1ps
package hafiz_pkg;
  import uvm_pkg::*;
  `include "uvm_macros.svh"

  localparam int ENERGY_TH = 500;
  localparam int HAB_TH    = 32;
  localparam int UART_BIT  = 6;   // clocks per bit for divider = 4

  // ---------------------------------------------------------------- stimulus
  typedef enum {NOISE, BOUNDARY, SIGNAL, NEAR, SIGNCROSS, EXTREME} kind_e;

  class sensor_item extends uvm_sequence_item;
    rand kind_e               kind;
    rand logic signed [15:0]  i, q;
    rand int unsigned         gap;
    rand int                  step;
    logic signed [15:0]       last_i;

    constraint c_kind { kind dist {NOISE:=25, BOUNDARY:=10, SIGNAL:=25, NEAR:=25, SIGNCROSS:=10, EXTREME:=5}; }
    constraint c_gap  { gap inside {[0:7]}; }
    constraint c_step { step inside {[-40:40]}; }
    constraint c_iq {
      solve kind before i, q;
      (kind == NOISE)     -> { i inside {[-15:15]}; q inside {[-15:15]}; }
      (kind == SIGNCROSS) -> { i inside {[-40:40]}; q inside {-30, 30}; }
      (kind == EXTREME)   -> { i inside {16'sh8000, 16'sh7FFF}; q inside {16'sh8000, 16'sh7FFF, 16'sh0000}; }
    }
    `uvm_object_utils(sensor_item)
    function new(string name = "sensor_item"); super.new(name); endfunction

    function void post_randomize();
      int pick;
      if (kind == NEAR) begin i = last_i + step; q = 16'sd30; end
      if (kind == BOUNDARY) begin            // energies 500, 490, 505
        pick = $urandom_range(3);
        case (pick)
          0: begin i = 16'sd10;  q = 16'sd20; end
          1: begin i = -16'sd22; q = 16'sd4;  end
          2: begin i = 16'sd21;  q = 16'sd7;  end
          default: begin i = -16'sd21; q = -16'sd8; end
        endcase
      end
    endfunction
  endclass

  class sensor_seq extends uvm_sequence #(sensor_item);
    `uvm_object_utils(sensor_seq)
    bit stop;
    function new(string name = "sensor_seq"); super.new(name); endfunction
    task body();
      logic signed [15:0] last = 0;
      // directed corner first: largest possible energy (-32768, -32768)
      begin
        sensor_item it = sensor_item::type_id::create("corner");
        start_item(it);
        it.i = 16'sh8000; it.q = 16'sh8000; it.gap = 0;
        finish_item(it);
        last = it.i;
      end
      while (!stop) begin
        sensor_item it = sensor_item::type_id::create("it");
        start_item(it);
        it.last_i = last;
        if (!it.randomize()) `uvm_fatal("SEQ", "randomize failed")
        finish_item(it);
        last = it.i;
      end
    endtask
  endclass

  class sensor_driver extends uvm_driver #(sensor_item);
    `uvm_component_utils(sensor_driver)
    virtual hafiz_if vif;
    function new(string name, uvm_component parent); super.new(name, parent); endfunction
    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      if (!uvm_config_db#(virtual hafiz_if)::get(this, "", "vif", vif)) `uvm_fatal("DRV", "no vif")
    endfunction
    task run_phase(uvm_phase phase);
      vif.wr_en <= 0; vif.i_in <= 0; vif.q_in <= 0;
      wait (vif.rst_n === 1'b1);
      forever begin
        seq_item_port.get_next_item(req);
        @(negedge vif.clk);
        vif.wr_en <= 1; vif.i_in <= req.i; vif.q_in <= req.q;
        @(negedge vif.clk);
        vif.wr_en <= 0;
        repeat (req.gap) @(negedge vif.clk);
        seq_item_port.item_done();
      end
    endtask
  endclass

  // ---------------------------------------------------------------- monitor
  class cycle_obs extends uvm_sequence_item;
    bit wr_en, full, empty, rd_en, x_valid, sram_wen, habituated, pcpi_valid, pcpi_ready, dmem_stall;
    logic signed [15:0] i, q;
    logic [31:0] rd_data, insn, rs1, rs2, rd;
    logic [15:0] x_curr;
    logic [16:0] delta_out;
    `uvm_object_utils(cycle_obs)
    function new(string name = "cycle_obs"); super.new(name); endfunction
  endclass

  class hafiz_monitor extends uvm_monitor;
    `uvm_component_utils(hafiz_monitor)
    virtual hafiz_if vif;
    uvm_analysis_port #(cycle_obs) ap;
    string uart_text = "";
    function new(string name, uvm_component parent); super.new(name, parent); endfunction
    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      ap = new("ap", this);
      if (!uvm_config_db#(virtual hafiz_if)::get(this, "", "vif", vif)) `uvm_fatal("MON", "no vif")
    endfunction

    task run_phase(uvm_phase phase);
      fork
        watch_cycles();
        watch_uart();
      join
    endtask

    task watch_cycles();
      forever begin
        @(vif.mon);
        if (vif.mon.rst_n === 1'b1) begin
          cycle_obs o = cycle_obs::type_id::create("o");
          o.wr_en = vif.mon.wr_en;           o.i = vif.mon.i_in;          o.q = vif.mon.q_in;
          o.full = vif.mon.full;             o.empty = vif.mon.empty;     o.rd_en = vif.mon.rd_en;
          o.rd_data = vif.mon.rd_data;       o.x_valid = vif.mon.x_valid; o.x_curr = vif.mon.x_curr;
          o.sram_wen = vif.mon.sram_wen;     o.habituated = vif.mon.habituated;
          o.delta_out = vif.mon.delta_out;   o.pcpi_valid = vif.mon.pcpi_valid;
          o.pcpi_ready = vif.mon.pcpi_ready; o.insn = vif.mon.pcpi_insn;
          o.rs1 = vif.mon.pcpi_rs1;          o.rs2 = vif.mon.pcpi_rs2;    o.rd = vif.mon.pcpi_rd;
          o.dmem_stall = vif.mon.dmem_stall;
          ap.write(o);
        end
      end
    endtask

    task watch_uart();
      logic [7:0] ch;
      wait (vif.rst_n === 1'b1);
      repeat (200) @(vif.mon);
      forever begin
        do @(vif.mon); while (vif.mon.ser_tx !== 1'b0);      // start bit
        repeat (UART_BIT + UART_BIT/2) @(vif.mon);           // middle of bit 0
        for (int b = 0; b < 8; b++) begin
          ch[b] = vif.mon.ser_tx;
          repeat (UART_BIT) @(vif.mon);
        end
        uart_text = {uart_text, string'(ch)};
        `uvm_info("UART", $sformatf("received '%s'", string'(ch)), UVM_LOW)
      end
    endtask
  endclass

  // ---------------------------------------------------- scoreboard + coverage
  class hafiz_scoreboard extends uvm_subscriber #(cycle_obs);
    `uvm_component_utils(hafiz_scoreboard)

    // reference state
    logic [31:0] fifo[$];
    int  prev_x = 0, exp_delta = 0, acc = 0;
    bit  pending = 0, exp_event = 0;
    // counters
    int n_filter, n_mani, n_npu, n_pass, n_drop, n_stall;
    int e_filter, e_mani, e_npu;
    // sampled values for coverage
    longint cv_energy;
    int cv_delta, cv_a, cv_b;
    bit cv_event, cv_cross, cv_clear;

    covergroup cg_filter;
      cp_energy: coverpoint cv_energy {
        bins low       = {[0:489]};
        bins just_drop = {[490:500]};
        bins just_pass = {[501:510]};
        bins high      = {[511:64'h7FFF_FFFF]};
        bins max       = {64'h8000_0000};
      }
    endgroup

    covergroup cg_mani;
      cp_delta: coverpoint cv_delta {
        bins zero = {0};
        bins below = {[1:31]};
        bins at_th = {32};
        bins above_th = {33};
        bins large_d = {[34:32767]};
        bins over_signed = {[32768:65535]};
      }
      cp_event: coverpoint cv_event;
      cp_cross: coverpoint cv_cross;
      x_cross: cross cp_cross, cp_event;
    endgroup

    covergroup cg_npu;
      cp_clear: coverpoint cv_clear;
      cp_a: coverpoint cv_a { bins min = {-128}; bins neg = {[-127:-1]}; bins zero = {0}; bins pos = {[1:126]}; bins max = {127}; }
      cp_b: coverpoint cv_b { bins min = {-128}; bins neg = {[-127:-1]}; bins zero = {0}; bins pos = {[1:126]}; bins max = {127}; }
    endgroup

    function new(string name, uvm_component parent);
      super.new(name, parent);
      cg_filter = new(); cg_mani = new(); cg_npu = new();
    endfunction

    function void write(cycle_obs t);
      check_mani(t);
      check_filter(t);
      check_npu(t);
      if (t.dmem_stall) n_stall++;
    endfunction

    // MANI outputs are registered: compare against last cycle's expectation
    function void check_mani(cycle_obs t);
      int x;
      if (pending) begin
        n_mani++;
        if (t.delta_out !== exp_delta[16:0] || t.sram_wen !== exp_event || t.habituated === exp_event) begin
          e_mani++;
          `uvm_error("MANI", $sformatf("delta %0d exp %0d, event %0b exp %0b", t.delta_out, exp_delta, t.sram_wen, exp_event))
        end
      end
      pending = t.x_valid;
      if (t.x_valid) begin
        x = $signed(t.x_curr);
        exp_delta = (x > prev_x) ? x - prev_x : prev_x - x;
        exp_event = (exp_delta > HAB_TH);
        cv_delta = exp_delta; cv_event = exp_event; cv_cross = ((x < 0) != (prev_x < 0));
        cg_mani.sample();
        if (exp_event) prev_x = x;
      end
    endfunction

    // input pipeline of the filter: a sample is judged 2 cycles after it arrives
    bit wr_d[2];
    logic signed [15:0] i_d[2], q_d[2];

    // energy gate and ping-pong buffer: only passing samples come out, in order
    function void check_filter(cycle_obs t);
      longint e;
      if (t.rd_en && !t.empty) begin
        n_filter++;
        if (fifo.size() == 0) begin
          e_filter++;
          `uvm_error("FILTER", $sformatf("unexpected output %08h", t.rd_data))
        end else begin
          logic [31:0] exp = fifo.pop_front();
          if (t.rd_data !== exp) begin
            e_filter++;
            `uvm_error("FILTER", $sformatf("got %08h exp %08h", t.rd_data, exp))
          end
        end
      end
      if (wr_d[1] && !t.full) begin
        e = longint'(i_d[1]) * longint'(i_d[1]) + longint'(q_d[1]) * longint'(q_d[1]);
        cv_energy = e; cg_filter.sample();
        if (e > ENERGY_TH) begin fifo.push_back({i_d[1], q_d[1]}); n_pass++; end
        else n_drop++;
      end
      wr_d[1] = wr_d[0];  i_d[1] = i_d[0];  q_d[1] = q_d[0];
      wr_d[0] = t.wr_en;  i_d[0] = t.i;     q_d[0] = t.q;
    endfunction

    function void check_npu(cycle_obs t);
      if (t.pcpi_valid && t.pcpi_ready && t.insn[6:0] == 7'h0B) begin
        cv_clear = t.insn[25];
        cv_a = $signed(t.rs1[7:0]);
        cv_b = $signed(t.rs2[7:0]);
        acc = (cv_clear ? 0 : acc) + cv_a * cv_b;
        cg_npu.sample();
        n_npu++;
        if ($signed(t.rd) !== acc) begin
          e_npu++;
          `uvm_error("NPU", $sformatf("result %0d exp %0d (%0d x %0d clear=%0b)", $signed(t.rd), acc, cv_a, cv_b, cv_clear))
        end
      end
    endfunction

    function void report_phase(uvm_phase phase);
      `uvm_info("SCB", $sformatf("filter: %0d checked, %0d errors (%0d passed, %0d dropped)", n_filter, e_filter, n_pass, n_drop), UVM_NONE)
      `uvm_info("SCB", $sformatf("MANI:   %0d checked, %0d errors", n_mani, e_mani), UVM_NONE)
      `uvm_info("SCB", $sformatf("NPU:    %0d checked, %0d errors", n_npu, e_npu), UVM_NONE)
      `uvm_info("SCB", $sformatf("CPU stores held for MANI: %0d cycles", n_stall), UVM_NONE)
      `uvm_info("COV", $sformatf("filter %.1f%%  MANI %.1f%%  NPU %.1f%%", cg_filter.get_coverage(), cg_mani.get_coverage(), cg_npu.get_coverage()), UVM_NONE)
      if (n_filter == 0 || n_mani == 0 || n_npu == 0) `uvm_error("SCB", "a checker never ran")
    endfunction
  endclass

  // ---------------------------------------------------------------- env, test
  class hafiz_env extends uvm_env;
    `uvm_component_utils(hafiz_env)
    uvm_sequencer #(sensor_item) sqr;
    sensor_driver    drv;
    hafiz_monitor    mon;
    hafiz_scoreboard scb;
    function new(string name, uvm_component parent); super.new(name, parent); endfunction
    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      sqr = uvm_sequencer#(sensor_item)::type_id::create("sqr", this);
      drv = sensor_driver::type_id::create("drv", this);
      mon = hafiz_monitor::type_id::create("mon", this);
      scb = hafiz_scoreboard::type_id::create("scb", this);
    endfunction
    function void connect_phase(uvm_phase phase);
      drv.seq_item_port.connect(sqr.seq_item_export);
      mon.ap.connect(scb.analysis_export);
    endfunction
  endclass

  class hafiz_test extends uvm_test;
    `uvm_component_utils(hafiz_test)
    hafiz_env env;
    function new(string name, uvm_component parent); super.new(name, parent); endfunction
    function void build_phase(uvm_phase phase);
      super.build_phase(phase);
      env = hafiz_env::type_id::create("env", this);
    endfunction

    function bit firmware_finished();
      int n = env.mon.uart_text.len();
      if (n == 0) return 0;
      return env.mon.uart_text[n-1] == "D" || env.mon.uart_text[n-1] == "E";
    endfunction

    task run_phase(uvm_phase phase);
      sensor_seq seq = sensor_seq::type_id::create("seq");
      phase.raise_objection(this);
      fork seq.start(env.sqr); join_none
      fork
        while (!firmware_finished()) #1us;   // poll: wait() cannot watch a function
        begin #60ms; `uvm_error("TEST", "timeout: firmware did not finish") end
      join_any
      disable fork;
      if (env.mon.uart_text != "OKD")
        `uvm_error("TEST", $sformatf("firmware output '%s', expected 'OKD'", env.mon.uart_text))
      phase.drop_objection(this);
    endtask

    function void report_phase(uvm_phase phase);
      uvm_report_server rs = uvm_report_server::get_server();
      if (rs.get_severity_count(UVM_ERROR) + rs.get_severity_count(UVM_FATAL) == 0)
        `uvm_info("RESULT", "*** TEST PASSED ***", UVM_NONE)
      else
        `uvm_info("RESULT", "*** TEST FAILED ***", UVM_NONE)
    endfunction
  endclass
endpackage
