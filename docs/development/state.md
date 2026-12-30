# anukulana — Current State

> **Last refresh**: 2026-12-30 (1.10.4) | **Cadence**: every release.
> `CLAUDE.md` is preferences/process; this file is volatile state.

## Version

**1.10.4 — 2026-12-30 (prompts in half the time).**
- **What changed:** `anuk_greedy` feeds every prompt token but the last without computing its logits
  (`ru_model_fwd_row_kv_s`). rupantara 1.1.0, rosnet 1.5.0, akshara 1.3.4.
- **Speed:** 69 → 34 ms per prompt token for GPT-2 small, 69 → 44 ms for SmolLM2-135M.
- **Same results:** 16 commands on the real checkpoints print what 1.10.3 prints.
- **Suite:** **1,136** on x86_64, with `--bounds`, and under qemu-aarch64 (+7).

**1.10.3 — 2026-12-22 (malformed files, safe outputs, a faster training step).**
- **Refused now:** GGUF files with duplicate names or nested arrays, files of any format holding more
  blocks than they declare, a GPT-2 safetensors file that disagrees with its `config.json`'s `n_layer`,
  and outputs that would replace an input or the operator key.
- **`convert`** names the reason, and the tensor or path, for every failure.
- **Training step:** 20.3–20.8 ms → 17.0–17.6 ms, bit-identical (`docs/benchmarks.md`).
- **Same results:** real-checkpoint output is byte-identical to 1.10.2's on x86_64. Signed files
  differ only in the version they record and the signature over it.
- **Suite:** **1,129** on x86_64, with `--bounds`, and under qemu-aarch64 (+135).

**1.10.2 — 2026-12-21 (rupantara 1.0.0, malformed-file fixes).**
- **What changed:** `[deps.rupantara]` 0.7.1 → 1.0.0. `anuk_tula_import` refuses a converted GPT-2
  file whose `cfg` has no biases or `nkv != nh`.
- **Closed:** a read past the 64-byte config and a crash on a bias of 0, both from a signed file's
  `cfg` tensor (`SECURITY.md`, item 6).
- **Same results:** real-checkpoint output is byte-identical to 1.10.1's on x86_64. Signed files
  differ only in the version they record and the signature over it.
- **Suite:** **994** on x86_64, with `--bounds`, and under qemu-aarch64 (+8).

**1.10.1 — 2026-12-21 (cyrius 6.7.24, sigil 3.14.10).** No source change. Real-checkpoint output is
byte-identical to 1.10.0's on x86_64, the signed files included. Suite: **986**, unchanged.

**1.10.0 — 2026-12-16 (quantization drift on text).**
- **What changed:** `gpt2-qgguf` / `llama-qgguf --text <fixture.tsv>` (`anuk_text_drift`,
  `anuk_text_fixture`).
  - **Teacher-forced, per continuation position:** top-1 agreement and KL(reference ‖ quantized),
    with the agreement bucketed by the reference's top-2 margin.
  - **Free-running:** the quantized model's own greedy continuations.
  - **Refused:** a fixture the reference does not reproduce.
  - **Reported, not gated.**
- **Found, over GPT-2's and SmolLM2's ten quantized files each:**
  - **The quantizer matters as much as the bit width:** GPT-2's single-type gguf-py Q4_0 drifts
    2.15 nats, its llama-quantize Q4_K_M 0.079.
  - **Agreement rises with the reference's margin:** 45 / 77 / 94 % for GPT-2, and 69 / 92 /
    100 % for SmolLM2.
- **Same results for GPT-2:** the 14 outputs and the files they write are 1.9.0's.
- **Suite:** **986** on x86_64 and under qemu-aarch64 (+43, all in the `text` suite).

**1.9.0 — 2026-12-15 (packed 4-bit `convert`).**
- **What changed:** `convert` keeps Q4_0 (INT4 + F16 `.scale`) and Q4_1 (UINT4 + F16 `.scale` and
  `.min`) packed, for GPT-2 and llama, as it keeps Q8_0 (1.6.1); the reader decodes them with the
  GGUF door's arithmetic. Q5_x and the K-quants stay exact F32.
- **Proven:**
  - GPT-2's and SmolLM2's Q4_0 / Q4_1 files reload bit-identical to their GGUF imports (0 of
    124.4M / 134.7M params differing);
  - the 14 GPT-2 outputs and the files they write are 1.8.3's;
  - 16 injected bugs, each caught.
- **Smaller and faster:** a Q4_0 GPT-2 is 73.1 MB (497.8 MB at 1.8.3), converted in 7.6 s (20.3)
  and loaded in 4.3 s (8.0).
- **Suite:** **943** on x86_64 and under qemu-aarch64 (+55: `convert` +34, `llama` +21).

**1.8.3 — 2026-12-15 (the dependency catch-up).**
- **What changed:** tula 1.6.1 → 1.13.0 and sigil 3.13.15 → 3.14.6, the newest sigil on cyrius
  6.7.18 (3.14.7 needs 6.7.21, so it moves with the pin). No code changed.
- **Proven:** the 14 GPT-2 real-checkpoint outputs and the files anukulana writes are byte for byte
  1.8.2's, checked after each move; the GPT-2 and SmolLM2 real-weights targets pass.
- **Faster:** signed writes and verified loads 2.6–3.8× (GPT-2's `convert` 78.1 → 20.5 s,
  `gpt2-load` 26.2 → 8.1 s), from sigil's SHA-512.
- **Builds warn** that `lib/sigil.cyr` (3.14.6) shadows the sigil cyrius 6.7.18 bundles (3.13.15):
  the declared tag in use. `cyrius lib sync --full` would undo it.
- **Suite:** **888** on x86_64 and under qemu-aarch64, unchanged.

**1.8.2 — 2026-12-15 (text in, text out for llama).**
- **What changed:** `llama-text` (`src/text.cyr`, `src/main.cyr`): SmolLM2's `tokenizer.json`,
  checked to be the byte-level BPE with the digit-splitting pre-tokenizer akshara runs
  (`anuk_tok_json_load`, refusing any other shape and naming what differs), then `gpt2-text`'s
  greedy generation. akshara 1.3.2 → 1.3.3 for `gpt2_tok_encode_digits` and
  `gpt2_tok_load_partial`.
- **Proven:** HF transformers' greedy SmolLM2-135M continuations of six prompts
  (`tests/fixtures/llama_text_v1.tsv`), id for id, through both doors. The prompt ids come from HF
  tokenizers on `tokenizer.json`: transformers 5.27.1's `AutoTokenizer` drops SmolLM2's `Digits`
  step.
- **Same results for GPT-2:** `gpt2-text`'s gate 4/4; the GPT-2 commands below re-run at the cut.
- **Suite:** **888** on x86_64 and under qemu-aarch64 (+20, all in the `text` suite).

**1.8.1 — 2026-12-15 (quantized llama GGUF, LoRA / QLoRA over llama, llama persistence).**
- **What changed:** `llama-qgguf`, `llama-lora`, `llama-qlora`, `llama-load`, and `convert` for a
  llama source (layout `hf-llama`; the descriptor stored additively as `cfg` F64 [8] plus `cfg.ext`
  F64 [16]).
- **Proven:**
  - every quantized llama GGUF (SmolLM2's ten types, TinyLlama's Q2_K and Q4_K_M) imports with
    0 params differing from ggml's own dequantization;
  - the head adapter adapts 8/8 over SmolLM2 and TinyLlama, frozen and NF4, after the frozen
    features x head equal rupantara's forward bit for bit;
  - every converted file (SmolLM2 from four sources, TinyLlama) reloads bit-identical to its
    direct import.
- **Same results for GPT-2:** all 14 real-checkpoint commands match 1.6.2.
- **Suite:** **868** on x86_64 and under qemu-aarch64 (+55, all in the `llama` suite).

**1.8.0 — 2026-12-15 (the llama architecture, both doors).**
- **What changed:** `llama`, `llama-oracle`, `llama-gguf` and `llama-cross` (`src/llama.cyr`). A
  `LlamaForCausalLM` checkpoint imports onto rupantara 0.7's extended descriptor from HF safetensors
  (config from `config.json`; Wq/Wk rows permuted from HF's half-split RoPE form) or from a llama.cpp
  GGUF (config from `llama.*`; no permutation).
- **Proven on SmolLM2-135M and TinyLlama-1.1B** (untied head, 1.1 B params, 13 GB at peak):
  - argmax exact at all 48 positions of each HF fixture;
  - last-row maxrel 1.69e-5 / 1.93e-5 against HF in float32 (gate 1e-4), and 6.1e-14 / 1.9e-13
    against HF in float64 throughout (gate 1e-11);
  - the two doors bit-identical, with the GGUF from llama.cpp's own converter.
- **Same results for GPT-2:** all 14 real-checkpoint commands match 1.6.2.
- **Suite:** **813** on x86_64 and under qemu-aarch64 (+122: the `llama` suite, 116, and the config
  fuzz, 6).

**1.7.0 — 2026-12-15 (onto rupantara 0.7.1).**
- **What changed:** `[deps.rupantara]` 0.6.1 → 0.7.1, and all 233 calls to rupantara's 29 underscore
  layout helpers now use its public names (rupantara ADR 0006). The descriptor and the allocating
  entries need no change (ADRs 0005 and 0007).
- **Same results:** all 14 real-checkpoint commands on GPT-2 match 1.6.2 on rupantara 0.6.1 (the
  HF-fidelity gate included). The tula files they write differ only in the signed
  `anukulana.version` value: built at 10602, the 1.7.0 tree writes them byte-identical to 1.6.2's.
  `make text-gate`: 4 of 4.
- **Suite:** **691** on x86_64 and under qemu-aarch64, unchanged.

**1.6.2 — 2026-12-12 (text in, text out).** `gpt2-text` continues a text prompt greedily
with GPT-2's own tokenizer (akshara 1.3.2's GPT-2 profile, wired as `[deps.akshara]`), and
reproduces HF transformers' greedy continuations id for id (`make text-gate`, four prompts,
both doors). Suite **691** (`tests/tcyr/text.tcyr`, 39). The tokenizer files (`vocab.json`,
`merges.txt`) are staged beside the checkpoint in `~/models/gpt2`; `realweights.yml` fetches
them pinned and sha256-checked.

**1.6.1 — 2026-11-09 (the K-quants; packed Q8_0; the GGUF door in CI).**
- **What changed:** the GGUF door reads Q2_K, Q3_K, Q4_K, Q5_K and Q6_K, so llama.cpp's standard
  mixes (`Q2_K`, `Q3_K_M`, `Q4_K_M`, `Q5_K_M`, `Q6_K`) import.
- **Checked against ggml itself:** `tests/oracle/gen_kquants.sh` builds llama.cpp's `llama-quantize`
  at tag `b12242` at test time. Its F32 dequantization of all ten quantized GPT-2 files (legacy and
  K) matches anukulana's import with 0 of 124,439,808 params differing.
- **Drift on the demo input:** Q4_K_M agrees with the F32 import at 6/8 argmax positions, with a
  weight relative RMS of 0.049 (Q4_0: 0.089, 3/8). Over the fixture's 48 positions
  (`gpt2-qgguf --fixture`) it matches HF's argmax at 39/48, against Q8_0's 41/48. Those positions are
  near-ties too: 38 have a top-2 margin under 1 logit.
- **Packed Q8_0 in `convert`:** INT8 codes plus F16 `<name>.scale` sidecars, lossless. The real
  file is 134.9 MB instead of 497.8 MB; `convert` 25.4 s, `gpt2-load` 10.6 s.
- **CI:** a manual `gguf` job in `realweights.yml` builds the GGUF files (venv and `llama-quantize`)
  and runs the GGUF door's gates, the ggml check included. Its loop was run locally as written;
  it has not run on GitHub yet.
- **Suite:** **652**.

**1.6.0 — 2026-11-09 (the GGUF legacy block types).**
- **What changed:** the GGUF door reads Q4_0, Q4_1, Q5_0, Q5_1 and Q8_0 and dequantizes them
  exactly as ggml does. That holds bit for bit against gguf-py's `dequantize`, both on a committed
  fixture of random blocks and on all 124,439,808 params of a real GPT-2 in each type.
- **New:** `gpt2-qgguf` gates batch == decode and reports the drift against the F32 import, and
  `convert` writes a quantized GGUF as exact F32 (`anukulana.source.quant`).
- **Drift on the demo input:** Q8_0 agrees with the F32 import at 8/8 argmax positions; the 4- and
  5-bit types at 1–3/8, because the input's top-2 margins are small.
- **Suite:** **482** (aarch64 under qemu for the GGUF, fuzz and convert suites).

**1.5.1 — 2026-11-09 (onto rupantara 0.6.1; no repack per run length).**
- **What changed:** `T_run = 0` imports at the file's full context through all three doors. One
  import then serves every run length through rupantara's `ru_model_fwd_n`, and
  `anuk_decode_check_n` checks the first `n` positions.
- **The real-model commands now import once at the full context.** `gpt2-cross` and `convert`
  compare all 1,024 position rows.
- **Real weights:** all nine real-checkpoint commands pass on GPT-2 through rupantara 0.6.1. The
  worst fidelity maxrel is **1.049e-6**, unchanged since 1.3.0.
- **Suite:** **297**.

**1.5.0 — 2026-11-09 (`convert` at source precision).** `convert` writes a foreign GPT-2 as a signed tula
file in HF GPT-2's names and shapes at its source dtype (GGUF weights transposed back), with metadata and
provenance, and self-checks: the reload is bit-identical to a direct import. `gpt2-load` runs from the
file. On the real checkpoint both doors reload bit-identical and their files hold byte-identical tensors
(148, 497.8 MB). `convert` ~86 s and `gpt2-load` ~29 s, nearly all Ed25519 over sigil's 18.4 MB/s
SHA-512 (upstream). Suite **286**.

**1.4.0 — 2026-11-09 (the tula 1.2–1.6 surface).** Every checkpoint and adapter carries signed metadata
(`anukulana.*`: kind, version, layout, config, and with the `_src` savers the source model's or base
checkpoint's SHA-256); same inputs → byte-identical files. `inspect --pk` verifies signatures (an unsigned
file fails), prints the metadata and reads any size. Saves use tula's checked adds and its streaming,
crash-safe signed writer; loaders look up by full name. Suite **257**.

**1.3.0 — 2026-11-09 (re-proven on real weights).** All seven real-checkpoint commands pass on HF GPT-2
small (now pinned by revision and sha256) at cyrius 6.7.18: fidelity argmax exact 48/48, worst maxrel
1.049e-6; `gpt2-cross` bit-identical; LoRA/QLoRA 8/8; the signed NF4 round trip bit-identical. Real-weights
import is 2.3× (safetensors) and 1.7× (GGUF) faster than 1.2.1, measured. New CI: `realweights.yml`
(manual), `bounds`, `aarch64`. The 1.2.2 helpers are frozen or made internal. `gpt2-lora` is slower than
at 1.0 (26.6 s; training steps cost about 30 ms, upstream math), tracked in the roadmap.

**1.2.2 — 2026-11-09 (the P(-1) hardening, optimization and repair sweep).**
[`docs/audit/2026-11-09-audit.md`](../audit/2026-11-09-audit.md): two HIGH
hostile-file crashes fixed (a safetensors shape never compared with its payload;
a GGUF weight overflowing a heap scratch), six MEDIUM (GGUF dim wrap and KV
width, unchecked tensors in signed files, count-not-shape mapping checks, the
operator-key file, the per-token decode allocation), LOW hygiene, CI hardening.
Import hot paths 1.4–2.4× faster, bit-identical. Suite **219** (was 139), green
plain, `--bounds` and `--aarch64`; 15/15 mutants killed.

**1.1.2 → 1.2.1 (2026-08-18 → 2026-11-09): toolchain and dependency realigns.**
6.3.31 → 6.5.27 → 6.6.2 → 6.6.20 → 6.7.9 (git-first deps) → 6.7.18 → 6.7.24, each with
its dependency set; 1.2.1 added rupantara's `ru_cfg_check` at every config built
from a file (a `head_count = 0` GGUF crashed with SIGFPE through 1.2.0). See the
CHANGELOG for each step.

**1.1.1 — RELEASED 2026-07-05 (`--sk` operator-key signing — ifran Lane 2
closes).** `gpt2-tula … --sk <operator.sk>` signs the NF4 checkpoint + adapter
with a real 64 B seed||pk key file (ifran's `keys init` layout) instead of the
ephemeral demo key; `anuk_sk_load` is the loader (pk = sk+32). **End-to-end
proof with ifran 2.0.0**: fresh `keys init` → `gpt2-tula --sk` on the real
124M checkpoint → `ifran store add` records **`verified`** for both artifacts
(was `signed-unknown-key`) → `store verify` sig-verified. Suite **121→129**
(nf4_store 13→21). Behavior without the flag unchanged.

**1.1.0 — RELEASED 2026-07-05 (GGUF import — the named post-1.0 headline).**
`src/gguf.cyr` (sovereign GGUF v2/v3 parser — typed-KV structural skip,
ne-order dims, alignment handling, F32/F16 widen, quantized GGML rejects
cleanly; wrap-safe + null-checked per the audit's standing guidance) +
`src/gpt2_gguf.cyr` (GPT-2 `blk.N.*` mapping — ggml `[out,in]` **transposed
back** to rosnet's `[in,out]`, fused-qkv split, config from KV metadata) + CLI
`gpt2-gguf` / `gpt2-cross`. **Proof on the real 124M checkpoint: `gpt2-gguf`
batch==decode 0 diffs; `gpt2-cross` — both foreign doors BIT-IDENTICAL
(123,659,520 params / 402,056 logits, 0 diffs).** +38 asserts
(`tests/tcyr/gguf.tcyr`, in-test GGUF writer over exact-in-f32 seeds) + 35k
GGUF fuzz rounds (`fuzz.tcyr`); suite **80→121**. GGUF proof file generated
once by `tests/oracle/gen_gguf.py` (disposable venv: gguf+numpy+safetensors,
no torch). Next lanes: quantized GGML payloads · llama-arch (TinyLlama)
mapping.

**1.0.0 — RELEASED 2026-07-04 (STABLE — the Type-3 reference, frozen).** API
frozen (`docs/api.md` + `STABILITY.md`); parsers fuzz-gated
(`tests/tcyr/fuzz.tcyr`, 38k+ rounds, suite **80**); audit **PASS after 2
fixes** (both hostile-input DoS in `st_open`: header bounds-check integer-wrap
+ unchecked entry-table alloc — `docs/audit/2026-07-04-audit.md` +
`SECURITY.md`); benchmarks captured (`docs/benchmarks.md`). All seven v1.0
criteria met. **Post-1.0 headline: GGUF import.** Same-day prior releases:

**0.5.0 — RELEASED 2026-07-04 (M4 tail: signed NF4 persistence — the charter is
FULLY built).** `src/nf4.cyr` base codec reconciled to **delegate to tula's
shipped NF4** (the 0.4.0 hand-roll duplicated tula 1.0.0's frozen surface — the
"know the ecosystem" catch; only superblock-256 double-quant stays local) +
`src/nf4_store.cyr` (signed checkpoint/adapter save/load, Ed25519-verified,
wrong-key/tamper REJECTED) + `gpt2-tula` (real checkpoint: **63.8 MB signed NF4
file**, base + adapter both round-trip **bit-identical**, adapter trains over
the LOADED base, 8/8). Suite **75**. Cyrius gotcha: `match` is a reserved
keyword. Prior same-day releases:

**0.4.0 — RELEASED 2026-07-04 (M3 LoRA + M4 QLoRA/NF4 — the adapt arc).**
`src/lora.cyr` (FD-gated fwd/bwd/merge + xent + SGD/Adam) + `gpt2-lora` (head
adapter: xent 10.79→0.0000, argmax 8/8, base bit-frozen) + `src/nf4.cyr` (NF4
codec: blockwise-64, double-quant scales, 8-test exactness gate) + `gpt2-qlora`
(whole 124M base at 4 bits; adapter recovers 8/8 over it, codes bit-frozen;
honest 124M-scale drift reported). Suite **62**. Same-day prior releases:

**0.3.0 — RELEASED 2026-07-04 (M2 COMPLETE — the imported model matches HF
exactly).** The M2 arc landed across 0.2.0 + 0.3.0:

- **0.2.0 (2026-07-02)** — the foreign importer works on a real model: `st_open`
  safetensors parser (bayan JSON DOM, bounds-checked, untrusted-input safe) +
  IEEE-754 f32/f16/bf16→f64 wideners + the GPT-2→rupantara mapping (fused-QKV
  split, NO transpose — rosnet `linear_fwd` is Conv1D `[in,out]`) + mmap past the
  256 MB alloc cap. Real 124M checkpoint: config inferred (V=50257/C=768/NL=12),
  0 NaN in 123.6 M widened params, batch fwd == KV-cache decode bit-identical.
  Surfaced + fixed `ganita_f64_tanh` NaN-overflow (ganita 1.0.2 → cyrius 6.3.31
  re-fold → pin bump).
- **0.3.0 (2026-07-04)** — the exact HF-fidelity gate: `gpt2-oracle` +
  `src/oracle.cyr` vs a **committed HF-logits fixture**
  (`tests/fixtures/gpt2_oracle_v1.bin`; generated once by
  `tests/oracle/gen_fixture.py` in a disposable torch venv — Python/torch never a
  dependency). Result: **argmax exact at all 48 positions; last-row maxrel
  1.05e-6** (fp32-rounding scale); gate frozen at **maxrel ≤ 1e-5** + exact
  argmax + NaN-free. `make fidelity`.

Suite **219** (1.2.2); lint/fmt/vet/doc clean. Every version since 0.1.0 is in the CHANGELOG.

## Toolchain

Cyrius pin and dependency tags: see `cyrius.cyml` (1.10.4: cyrius 6.7.24 with sigil
3.14.10, rupantara 1.1.0 and rosnet 1.5.0; 1.2.2: cyrius 6.7.18 with sigil
3.13.15, tula 1.6.1, rosnet 1.4.1, rupantara 0.5.3; tyche 1.2.2 transitively;
1.5.1 moves rupantara to 0.6.1).
Since 6.7.6 every build resolves the tags (git first); the `path = "../x"` lines
are dev overrides used only under `CYRIUS_LOCAL=1`. The history of each pin move,
including the 6.5.27 bump that took the suite from 0/9 to 9/9, is in the
CHANGELOG.

## Build artifacts

- `src/main.cyr` → `build/anukulana` (the reference binary; no distlib).
- CI + release workflows in `.github/workflows/`. `cyrius.lock` gitignored.
- `tests/fixtures/gpt2_oracle_v1.bin` (1.2 MB) — committed HF-oracle fixture
  (test data; regenerate only on format/sequence-set change).

## Cross-repo status

- **tula 1.13.0** (since 1.8.3; format v1 frozen) — anukulana **M1 DONE** (consumed); 1.2.2 uses
  its strict validator on every signed file it reads. Its INT4 (ADR 0011) and UINT4 (ADR 0015)
  answer anukulana's sidecar request; 1.9.0's packed 4-bit `convert` uses them.
- **rupantara 1.1.0** (1.10.4; 1.0.0 from 1.10.2, 0.7.1 from 1.7.0, 0.6.1 from 1.5.1, 0.5.3 through 1.5.0) (forward + KV-cache
  decode, validated entries) — consumed by the import path; **M2 DONE** on it. 1.7.0 calls only
  its public layout names. 1.2.2
  decodes on its allocation-free `_s` entries, closing the cross-repo item its
  2026-11-09 audit filed. 1.5.1 imports at the full context (`T_run = 0`)
  and runs short windows on its variable-length `ru_model_fwd_n`, so nothing is
  repacked per run length.
- **rosnet 1.5.0 / sigil 3.14.10** (sigil 3.14.6 from 1.8.3) — consumed (tensors / Ed25519 and SHA-512).
- **akshara 1.3.4** — wired since 1.6.2 (its GPT-2 profile, `dist/akshara-gpt2.cyr`) for
  `gpt2-text`; 1.3.3 (since 1.8.2) adds SmolLM2's tokenizer for `llama-text`. The logits
  oracles still use integer token patterns.

## Next

1.8.0 imports the llama architecture through both doors; 1.8.1 adds quantized llama GGUF, LoRA /
QLoRA over llama, and persistence; 1.8.2 adds text through SmolLM2's tokenizer, which closes the
planned 1.8.x bites; 1.8.3 catches the dependencies up; 1.9.0 keeps Q4_0 and Q4_1 packed in
`convert`; 1.10.0 measures quantization drift on text; 1.10.2 moves onto rupantara 1.0.0, which
closes **1.7.x**; 1.10.3 has GGUF files with duplicate names or nested arrays refused, files holding
more blocks than they declare refused, outputs that would replace an input refused, `convert`'s reasons,
and a packed training step. Every request filed with other repos on 2026-11-09 is resolved: rupantara's
two (the softmax `exp` cost, the 29 layout helpers), akshara's (a pretrained GPT-2 vocabulary), sigil's
(SHA-512 speed, sigil 3.14.0, taken in 1.8.3) and tula's (the INT8 scale sidecar, answered by its ADRs
0011 and 0015). See [`roadmap.md`](roadmap.md).
