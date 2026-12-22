# EDSA: Event-Driven Spiking Attention

A predictive-gating sparse dot-product engine in SystemVerilog. It skips
predictable INT8 Query/Key tokens and multiplies only index-matched survivors.
A "spike" here is an emitted token event, not a spiking neuron.

## Results (threshold T = 24)

| Vector | MAC reduction | Error vs dense | Matches golden model |
|---|---|---|---|
| Synthetic (4094 tokens) | 96.3% | 95.5% | Yes, bit-exact |
| Llama-3.2-1B layer 0 (1602) | 73.8% | 37.0% | Yes, bit-exact |
| Llama-3.2-1B layer 15 (1602) | 79.7% | 69.5% | Yes, bit-exact |

## Physical design

- sky130, OpenLane, routed, 50 MHz: 9.90 mW, 2,537 synthesised cells
- Standard-cell area about 29,900 um^2 (die 1500 x 1500 um, about 1.36% used)
- 0 router, LVS and antenna violations; 1 Magic DRC violation (nwell.4)

## Folders

- `RTL/` design
- `UVM/` UVM testbench
- `tb/` standalone testbench (Vivado xsim)
- `sim_data/` test vectors, results, stimulus and extraction scripts
- `openlane/` config and reports
- `docs/` verification report

## Running

- Standalone: run `tb/run_full_hex_test.bat` (set your Vivado path first).
- UVM: file paths are relative, so run the simulation from this `EDSA/` folder.

## Limitations

- Error is measured against the dense dot product, not model quality.
- Each Llama token is a scalar mean of Q or K; the prompt is repeated.
- Sparse encoding costs more bytes than dense below about T = 32.
- Only directed vectors were run. Random and corner tests are not yet run.
- Functional coverage was 20.49%.
- Reset between inputs. Without a reset, the predictor state carries into the
  next input and the 12-bit token index keeps counting. Past 4096 tokens in total
  it wraps and the result can be wrong. The results above are single inputs from reset.

## License

Apache-2.0. See `LICENSE`.

## Test data

The `*_layer*.hex` vectors are small slices derived from Llama-3.2-1B activations.
Llama is from Meta and is under the Llama 3.2 Community License, not the Apache-2.0
license of this code. No model weights are included.
