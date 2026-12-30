# Changelog

All notable changes to `anukulana` are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/); SemVer, with the API frozen since 1.0.0
([`STABILITY.md`](STABILITY.md)).

## [Unreleased]

## [1.10.4] - 2026-12-30

`gpt2-text` and `llama-text` read a prompt in about half the time. Every output is the same, byte for
byte.

### Changed

- **A prompt computes only the predictions that are read.** `anuk_greedy` fed each prompt token through a
  full decode step, and used the last one's logits alone. It now feeds the others through rupantara
  1.1.0's `ru_model_fwd_row_kv_s`, which fills the KV cache and stops. Time per prompt token, the median
  of five runs in turn on the same machine (Ryzen 7 5800H, 2026-12-30):

  | Model | Prompt | 1.10.3 | 1.10.4 | |
  |---|---:|---:|---:|---:|
  | GPT-2 small | 179 tokens | 69 ms | 34 ms | 2.0× |
  | SmolLM2-135M | 174 tokens | 69 ms | 44 ms | 1.6× |

  A generated token costs what it did.
- **rupantara 1.0.0 → 1.1.0, rosnet 1.4.1 → 1.5.0, akshara 1.3.3 → 1.3.4.** None moves a bit. Building
  against them needs cyrius 6.7.23 or later; the pin is 6.7.24.

### Tests

- `text.tcyr`: a prompt of one id, a prompt as long as the context, and a bad id as the last one of a
  prompt (+7, 1,136 in all, on x86_64, with `--bounds` and on aarch64).
- Sixteen commands on the real GPT-2 and SmolLM2 checkpoints print what 1.10.3 prints, apart from the
  measured speed, and the text gates still match Hugging Face id for id.

## [1.10.3] - 2026-12-22

Hostile and mis-declared model files are refused, no command replaces its own input, `convert` says why it
failed, and head-adapter training is faster. Files that load give the same output as in 1.10.2, byte for
byte.

### Security

Both are in the GGUF reader (`gg_open`), which reads untrusted files, and both are how ggml's own reader
behaves.

- **An array nested inside an array is refused.** Each level was one level of recursion, so a 720 KB file
  with 60,000 of them overflowed the stack and crashed every GGUF command, 1.1.0 through 1.10.2.
- **Two tensors, or two metadata keys, of one name are refused.** Before, the first one won, silently: a
  GPT-2 file with a second `blk.0.ffn_up.weight` placed first loaded another tensor's weights, and a
  second `gpt2.attention.head_count` placed first set the head count. Another reader can take the other
  copy, so one file could be two models. The names are sorted, so the reader's cap of 65,536 costs
  n log n comparisons.
- **Safetensors headers were already covered, and now have a test.** The JSON parser refuses a repeated
  key, at any depth and through escapes (bayan 1.11.1, in the cyrius stdlib since 6.7.18, so here since
  1.2.1). The roadmap still listed it as open.

### Fixed

- **A command could replace its own input.** An output is renamed over its path, and nothing compared the
  paths. Each of these is now refused with nothing written, however the paths are spelled:
  - `convert <model> <model>` replaced the model with the converted file.
  - `gpt2-tula` with the model as either output did too, with a 4-bit checkpoint or an adapter, and
    reported PASS.
  - `--sk <key>` with the key file as an output destroyed the operator's secret key (`convert` and
    `gpt2-tula`).
  - `convert` onto the `config.json` beside the model, which it reads.
  - `gpt2-tula` with one path for both outputs kept only the adapter.
- **A file holding more blocks than the importer counted loaded as a shorter model.** The rest were dropped
  without a word, and `convert` signed the result. Each of these is now refused, by every command that reads
  the format; llama.cpp refuses such a GGUF too:
  - a GPT-2 safetensors file missing a block's `ln_1.weight`, the tensor blocks are counted by;
  - a GPT-2 or llama GGUF whose `block_count` is lower than the blocks it holds;
  - a llama safetensors file whose `config.json` gives a lower `num_hidden_layers`;
  - a GPT-2 safetensors file whose blocks are not the `n_layer` of a `config.json` beside it, which also
    catches a file that lost its last blocks whole;
  - a converted file whose `cfg` gives fewer layers than it holds (`gpt2-load`, `llama-load`).
- **`convert` says why it failed.** Every failure printed "a tensor missing or misshapen, or the write
  failed". Now each has its own line, with the tensor or the path it is about, for example
  `convert: a tensor is missing: h.0.ln_2.bias` or
  `convert: cannot write: /x/out.tula (no such file or directory)`. The converters still return 0 or -1.

### Performance

- **Head-adapter training is faster, with every output bit the same.** `lora_adam` and `lora_xent_bwd` use
  packed arithmetic. At GPT-2's real sizes (T=8, C=768, V=50257, r=8), 1.10.2 → now, both built with
  cyrius 6.7.24 on the same machine:

  | | 1.10.2 | now |
  |---|---|---|
  | `lora_adam`, A and B (408k params) | 4.6–4.7 ms | 2.4–2.5 ms |
  | `lora_xent_bwd` (402k logits) | 1.08–1.12 ms | 0.21–0.22 ms |
  | one training step | 20.3–20.8 ms | 17.0–17.6 ms |
  | `gpt2-lora`, start to finish | 17.6–17.8 s | 15.2–15.3 s |

## [1.10.2] - 2026-12-21

Onto rupantara 1.0.0, whose surface is frozen, with three malformed-file fixes in the converted-model
loader.

### Security

The file must be signed by the key the reader checks. Without `--pk`, `gpt2-load` checks the demo key,
whose seed is in the source, so anyone could sign such a file.

- **A `cfg` tensor could make the loaders read up to 128 bytes past a 64-byte config.** A bias slot
  carrying rupantara's extended-form marker turned the descriptor into the 192-byte form. Affected:
  `gpt2-load` (`anuk_tula_import`) and the library's `anuk_nf4_load`, 1.7.0 through 1.10.1. No command
  loads a foreign NF4 checkpoint, and the llama loader was not affected. rupantara 1.0.0 stores such a
  value as one its check rejects.
- **A `cfg` bias of 0 crashed `gpt2-load`** (SIGSEGV), 1.5.0 through 1.10.1. It is a config rupantara
  can run, but the GPT-2 mapping then wrote the file's biases to address 0. `anuk_tula_import` now
  requires them, as every converted file declares.

### Fixed

- **`nkv != nh` in a converted file's `cfg` loaded silently wrong weights:** K and V overlapped.
  `anuk_tula_import` now refuses it.

### Changed

- **`[deps.rupantara]` 0.7.1 → 1.0.0.** Real-checkpoint output is byte-identical to 1.10.1's on x86_64.
  Signed files differ only in the version they record and the signature over it.

### Tests

- Both loaders refuse the marker and leave the caller's config in its plain form, and `convert` rebuilds
  a complete signed model to check each refusal (+8 assertions, 994).

## [1.10.1] - 2026-12-21

### Changed

- **Toolchain: cyrius `6.7.18` → `6.7.24`**, the last 6.7.x release, and **sigil `3.14.6` → `3.14.10`**,
  its latest release. No source change; `cyrius.lock` is regenerated. The binary is 471,984 bytes
  (1,016,400).
  - **Real-checkpoint output is byte-identical on x86_64**, 6.7.18 against 6.7.24: `fidelity`,
    `text-gate`, `llama-fidelity`, `llama-cross`, `llama-text`, `llama-persist` with the five signed
    files it writes, and `llama-adapt`. `tinyllama-fidelity` passes on 6.7.24.
  - The suites pass on x86_64, with `--bounds`, and under qemu-aarch64.
  - ⚠ On aarch64, logits can move in their last bits: cyrius 6.7.21 made its `f64_exp` more accurate.

## [1.10.0] - 2026-12-16

Quantization drift on text: `gpt2-qgguf` and `llama-qgguf` take `--text <fixture.tsv>` and measure
a quantized file against its unquantized model on real prompts, not integer patterns.

### Added

- **`--text <fixture.tsv>` on `gpt2-qgguf` and `llama-qgguf`**, beside `--fixture`.
  - **The input:** a text fixture's prompts and HF's greedy continuations (`gpt2_text_v1.tsv`,
    `llama_text_v1.tsv`). The reference must reproduce every continuation first, or the run is
    refused as not this model's fixture.
  - **Teacher-forced, at each continuation position:**
    - top-1 agreement;
    - KL(reference ‖ quantized) in nats, softmax in f64;
    - the agreement bucketed by the reference's own top-2 margin: under 0.5, 0.5 to 2, and 2 or
      more.
  - **Free-running:** the quantized model's own greedy continuation, as the tokens before each
    prompt's first divergence and the prompts matched in full.
  - **Reported, not gated.**
- **`anuk_text_drift(cfgR, pR, cfgQ, pQ, recs, n, out)`** (`src/oracle.cyr`) and
  **`anuk_text_fixture(path, out, cap)`** (`src/text.cyr`).
- **`make llama-qgguf`** reports the text drift of all ten SmolLM2 files, and the realweights
  GGUF job reports GPT-2's.

### Results

Every quantized file was measured against its safetensors reference: GPT-2 over 4 prompts and 80
positions, SmolLM2 over 6 prompts and 120 positions.

  | File | GPT-2: top-1 / 80 | mean KL (nats) | free-running | SmolLM2: top-1 / 120 | mean KL | free-running |
  |---|---:|---:|---:|---:|---:|---:|
  | Q8_0 | 74 | 0.0085 | 46 | 119 | 0.0009 | 112 |
  | Q6_K | 73 | 0.0430 | 39 | 118 | 0.0045 | 108 |
  | Q5_K_M | 71 | 0.0440 | 36 | 114 | 0.0156 | 70 |
  | Q5_1 | 57 | 0.4562 | 21 | 113 | 0.0266 | 73 |
  | Q5_0 | 50 | 0.5943 | 22 | 111 | 0.0332 | 70 |
  | Q4_K_M | 72 | 0.0787 | 33 | 113 | 0.0284 | 60 |
  | Q4_1 | 42 | 1.6041 | 21 | 103 | 0.1618 | 37 |
  | Q4_0 | 45 | 2.1478 | 24 | 107 | 0.1327 | 47 |
  | Q3_K_M | 70 | 0.1069 | 31 | 104 | 0.1478 | 48 |
  | Q2_K | 69 | 0.3762 | 34 | 101 | 0.2543 | 47 |

- **The quantizer matters as much as the bit width.**
  - **GPT-2's legacy-type files** (gguf-py) store all 49 matrices in one type. They drift far
    more than llama-quantize's mixes, which vary the type per tensor: Q4_0's mean KL is 2.15
    nats, Q4_K_M's 0.079.
  - **SmolLM2's files** all come from llama-quantize: its Q4_0 drifts 0.13 nats.
- **The reference's own margin predicts where quantization flips a token.** Agreement by the
  reference's top-2 margin, over all ten files of each model:

  | Reference's top-2 margin | < 0.5 | 0.5 to 2 | ≥ 2 |
  |---|---:|---:|---:|
  | GPT-2, all ten files | 45 % (63 / 140) | 77 % (286 / 370) | 94 % (274 / 290) |
  | SmolLM2, all ten files | 69 % (144 / 210) | 92 % (331 / 360) | **100 %** (628 / 630) |

  Nearly every flip falls where the unquantized model was itself unsure. That is the first result
  for the landscape review's "knowing when it does not know" direction (agnosticos
  `ml-landscape-review.md` §8).
- **Free-running is the harshest view.** One early flip changes everything after it, so even
  GPT-2's Q8_0 keeps only 46 of 80 tokens before the first divergence, and 2 of 4 prompts in full.

### Tests

- **`text.tcyr` (+43, 102):**
  - **The fixture reader:** records, comments, CRLF, both real fixtures, and every malformed
    line.
  - **The measure on the small random model:**
    - against itself, every position agrees and every KL is exactly 0;
    - a scaled copy drifts;
    - a copy with shifted embeddings disagrees.
  - **The refusals:** a continuation the reference does not make, a sequence past the context, an
    id outside the vocabulary, two vocabularies.
  - **The KL against a hand-computed value**: KL(uniform ‖ (¼, ¾)) = ½ ln(4/3).
  - **The margin buckets against margins recomputed in the test.**
- **Mutation:** 8 injected bugs, each caught. Two survived the first draft of the tests: a bucket
  threshold swap, and a second-largest margin update that a 2-element row never exercises. Both
  now fail.
- **986 tests** pass on x86_64 and under qemu-aarch64; lint, fmt, vet and doc pass.
- **`make llama-qgguf`**: all ten SmolLM2 files equal ggml's dequantization, each with its text
  report.
- **GPT-2 unchanged:** the 14 real-checkpoint outputs and the files they write are byte-identical
  to 1.9.0's.

## [1.9.0] - 2026-12-15

Packed 4-bit `convert`: Q4_0 and Q4_1 are kept packed on tula's INT4 and UINT4, as Q8_0 has been
since 1.6.1. A Q4_0 GPT-2 converts to a 73.1 MB signed file instead of 497.8 MB, and every
converted file still loads bit-identical to its GGUF import.

### Added

- **Q4_0 and Q4_1 kept packed by `convert`**, for GPT-2 and llama, on tula 1.13.0's INT4 (ADR
  0011) and UINT4 (ADR 0015).
  - **Q4_0:** INT4 codes (`q − 8`) with an F16 `<name>.scale`.
  - **Q4_1:** UINT4 codes (`q`) with an F16 `<name>.scale` and an F16 `<name>.min` of the same
    shape.
  - **The layout:** codes in HF's element order and tula's layout, two to a byte (element `2k`
    in byte `k`'s low nibble). A ggml block's byte-j pairing of elements j and j + 16 is laid
    out again. The sidecars take Q8_0's shapes: `[d0/32, d1]` for a transposed Conv1D weight,
    `[d0, d1/32]` for a row-major matrix, `[d0/32]` for a vector.
  - **Scales and minimums stay F16**, as the GGUF stores them: anukulana's Q8_0 convention,
    which ADR 0011 allows.
  - **Decoding:** `anuk_tula_read_f64_range` decodes them with the GGUF door's arithmetic: Q4_0
    `c × d`, Q4_1 `q × d + m` rounded to f32 as ggml rounds it.
  - **Refused:** a 4-bit tensor without its F16 sidecars of a valid shape, and a UINT4 whose
    `.min` is on a different axis from its `.scale`.
  - **Still exact F32:** Q5_0 / Q5_1 (tula has no 5-bit dtype) and the K-quants (two-level
    scales).
- **`anuk_packed_types()`**: the mask of the block types `convert` keeps packed.
- **`inspect`** names tula 1.7–1.12's dtypes: `i16`, `i32`, `i64`, `u8`, `bool`, `f8_e4m3`,
  `f8_e5m2`, `int4`, `uint4`. They printed as `?` before.

### Changed

- **`convert`'s "source: GGUF" line** names every packed type: "Q4_0 kept packed (4- or 8-bit
  codes + F16 block scales)". It used to say Q4_0 and Q4_1 were dequantized to F32.
- **`make llama-persist`** converts and loads SmolLM2's Q8_0, Q4_0 and Q4_1 GGUFs when present
  (`LLAMA_PACKED`). The realweights GGUF job converts and loads GPT-2's Q8_0, Q4_0 and Q4_1.
- **The builders and buffer lists** have room for three tensors per weight (codes, `.scale`,
  `.min`).

### Performance

- **Packed 4-bit files, 1.8.3 → now.** Min of three, the two binaries run in rotation in one
  session. Every reload is bit-identical to the GGUF import (0 of 124,439,808 params differing
  for GPT-2, 0 of 134,659,584 for SmolLM2).

  | Source | File size | `convert` | load (`gpt2-load` / `llama-load`) |
  |---|---:|---:|---:|
  | GPT-2 Q4_0 (GGUF 73.1 MB) | 497.8 → **73.1 MB** | 20.3 → **7.6 s** | 8.0 → **4.3 s** |
  | GPT-2 Q4_1 (GGUF 80.8 MB) | 497.8 → **80.9 MB** | 21.8 → **9.3 s** | 8.2 → **5.5 s** |
  | SmolLM2 Q4_0 (GGUF 91.7 MB) | 454.9 → **90.0 MB** | 20.3 → **7.7 s** | 8.3 → **4.2 s** |
  | SmolLM2 Q4_1 (GGUF 98.4 MB) | 454.9 → **96.7 MB** | 20.9 → **8.6 s** | 8.2 → **4.5 s** |

  SmolLM2's files are smaller than their GGUFs because llama.cpp's GGUF also holds 1.77 MB of
  tokenizer metadata; GPT-2's gguf-py files hold none.

### Tests

- **`convert.tcyr` (+34, 163):**
  - **The packed 4-bit reader** on hand-built files in all three shapes. Where blocks run along
    consecutive elements, tula's own `tula_int4_unpack` / `tula_uint4_unpack` are the oracle, so
    the nibble order and sign are tula's. The scales and minimums have full f16 significands, so
    Q4_1's f32 rounding is observable: one assertion requires that it changes some values.
  - **Every refusal**, and reads from odd starting elements.
  - **The GPT-2 packer** against the GGUF reader, in both orientations, with a different scale,
    minimum and code pattern per block.
  - **The quantized round trips** now expect Q4_0 / Q4_1 packed.
- **`llama.tcyr` (+21, 192):**
  - **The row packers** for Q4_0, Q4_1 and Q8_0 against the GGUF reader, with a different scale
    (and minimum) per block, under Q/K's row map.
  - **Q4_0 and Q4_1 round trips**, packed, with their files checked.
- **943 tests** pass on x86_64 and under qemu-aarch64; lint, fmt, vet and doc pass.
- **GPT-2 unchanged:** the 14 real-checkpoint outputs and the files `gpt2-tula` and `convert`
  write are byte-identical to 1.8.3's.
- **`make llama-persist`** converts five SmolLM2 sources (safetensors, F32 GGUF, Q8_0, Q4_0,
  Q4_1); every reload is bit-identical and `llama-load` runs each.
- **Mutation:** 16 injected bugs in the reader and both packers, each caught. Three of them,
  scale indexing in the llama Q4 and Q8_0 row packers and Q4_1's f32 rounding, are caught only
  by the per-block tests added here. The earlier round trips use one scale per type.

## [1.8.3] - 2026-12-15

The dependency catch-up: tula 1.6.1 → 1.13.0 and sigil 3.13.15 → 3.14.6, on the same cyrius pin
(6.7.18). Every output is unchanged, and signed writes and verified loads are 2.6–3.8× faster.

### Changed

- **tula 1.6.1 → 1.13.0.** Seven releases, each additive or a patch with no format change.
  - **What they add:** integer, boolean, FP8, INT4 and UINT4 dtypes, faster and parallel array
    helpers, a protected open, and shard sets.
  - **Nothing anukulana calls changed.** The files it writes are byte for byte 1.8.2's: the
    converted GPT-2, the QLoRA checkpoint and the adapter.
- **sigil 3.13.15 → 3.14.6**, the newest sigil on cyrius 6.7.18.
  - **Its SHA-512 is the one anukulana asked for** (sigil 3.14.0); the Ed25519 sign and verify
    over a whole file run on it.
  - **The breaking changes don't apply:** they are in X.509, TEE quotes, trust policies,
    Authenticode and the removed crypto lanes, and anukulana and tula use only
    `ed25519_keypair` / `_sign` / `_verify` and the incremental `sha256_*`.
  - **Signatures are unchanged** (Ed25519 is deterministic), so the files stay byte-identical.
  - **sigil 3.14.7 needs cyrius 6.7.21** (`auxv_get`), so it moves with the pin; on Linux it
    answers as 3.14.6 does.
  - **cyrius 6.7.18 bundles sigil 3.13.15**, so every build warns that `lib/sigil.cyr` (3.14.6)
    shadows it. That is the declared tag being used. `cyrius lib sync --full` would put 3.13.15
    back; `cyrius deps` keeps 3.14.6.
- **`cyrius.lock`** is re-pinned from scratch. Only tula's and sigil's rows move: their commits
  and the two vendored bundles' hashes.

### Performance

- **Signed writes and verified loads, 1.8.2's dependencies → these.** Wall time in seconds, min of
  three, the binaries run in rotation in one session:

  | Command | 1.8.2 | tula 1.13.0 only | + sigil 3.14.6 |
  |---|---:|---:|---:|
  | `convert`, GPT-2 (497.8 MB signed F32) | 78.1 | 75.5 | **20.5** (3.8×) |
  | `gpt2-load` of it (verify + load + check) | 26.2 | 27.0 | **8.1** (3.2×) |
  | `convert`, SmolLM2-135M | 43.0 | 45.0 | **13.3** (3.2×) |
  | `llama-load` of it | 15.8 | 16.5 | **6.0** (2.6×) |

  tula alone moves nothing beyond the runs' spread; the gain is sigil's SHA-512.

### Tests

- **GPT-2 unchanged:** the 14 real-checkpoint outputs are identical to 1.8.2's, checked after
  each dependency moved.
- **888 tests** pass on x86_64 and under qemu-aarch64; lint, fmt, vet and doc pass.
- **The real-weights targets pass:**
  - GPT-2's `fidelity` and `text-gate`;
  - SmolLM2's `llama-fidelity`, `llama-cross`, `llama-adapt`, `llama-persist` and `llama-text`;
  - `llama-qgguf`, all ten files equal to ggml's dequantization.

## [1.8.2] - 2026-12-15

Text in, text out for llama (roadmap 1.8.x, bite 1.8.h): `llama-text`, through SmolLM2's own
tokenizer, on akshara 1.3.3.

### Added

- **`llama-text <model.{safetensors,gguf}> <prompt> [--n <count>] [--vocab <dir>] [--ids]`**:
  `gpt2-text` for a llama model with SmolLM2's tokenizer.
  - **The tokenizer** is read from `tokenizer.json` (in `--vocab <dir>`, else beside the model)
    by `anuk_tok_json_load`. It is installed only when it is the tokenizer akshara runs:
    - no normalizer;
    - the pre-tokenizer `Sequence [Digits {individual_digits: true}, ByteLevel
      {add_prefix_space: false, use_regex: true}]`;
    - no post-processor, so no BOS;
    - a plain BPE: no `unk_token`, byte fallback, dropout, subword prefix or word suffix, and
      merges not ignored.

    Anything else is refused, naming what differs: TinyLlama's tokenizer reads "has a
    normalizer".
  - **The model** is imported through either door at its own context (8,192 for SmolLM2).
    Generation is `gpt2-text`'s: greedy through the KV-cache decode, stopping at
    `<|endoftext|>`.
  - **Cost on SmolLM2-135M:** 1.47 GB max RSS, nearly all of it the f64 params (the
    8,192-position KV cache is mapped but touched only where written); about 64 ms per token
    on this host (one run, prompt and generated tokens averaged).
- **`anuk_tok_json_load(path)`** and **`anuk_text_encode_digits(text, len, out)`** in
  `src/text.cyr` (`docs/api.md`).
- **`make llama-text`**, and a step for it in the realweights `llama` job, which now also
  checks `tokenizer.json`'s sha256. `tests/oracle/text_gate.sh` takes the command as an
  optional fourth argument.

### Changed

- **akshara 1.3.2 → 1.3.3** (`[deps.akshara]`, `cyrius.lock` re-pinned from scratch: only
  akshara's commit and its vendored bundle's hash move): `gpt2_tok_load_partial` and
  `gpt2_tok_encode_digits`
  ([the request](docs/development/issues/2026-12-15-akshara-smollm2-tokenizer.md)).
  SmolLM2's vocabulary has no single-byte token for 21 bytes; encode drops them, as HF does.
- **`gpt2-text` and `llama-text` share one generation routine** (`_anuk_text_gen`).
  `gpt2-text`'s output and its HF gate are unchanged (4/4).
- **`anuk_vocab_load` reads `vocab.json`** through `_anuk_vocab_toks`, which it shares with
  `anuk_tok_json_load`. Its returns are unchanged.

### Tests

- **`tests/fixtures/llama_text_v1.tsv`** (`tests/oracle/gen_llama_text_fixture.py`): HF
  transformers' greedy SmolLM2-135M continuations of six prompts, 20 tokens each.
  - **The two HF runs agree:** float32 and float64 throughout give the same id at every step.
    The smallest top-2 margin is 0.0183.
  - **`llama-text` reproduces all six id for id**, through the safetensors door and the GGUF
    door.
  - **The prompt ids come from HF tokenizers on `tokenizer.json`, not from transformers.**
    transformers 5.27.1's `AutoTokenizer` loads SmolLM2's tokenizer as a `GPT2Tokenizer` with
    a bare ByteLevel pre-tokenizer, silently dropping the `Digits` step. Its ids differed on 5
    of 5 probe prompts where spaces meet digits. The generator asserts the difference still
    exists.
  - **SmolLM2 learned no merge that touches a digit**, so the split rarely changes the ids:
    it changes none in the first five prompts. The sixth, an indented numbered list, is
    there because it does: a `llama-text` that skips the split fails it (5/6).
- **`text.tcyr` (+20, 59)**: `anuk_tok_json_load` on a small SmolLM2-shaped `tokenizer.json`.
  - **What it checks:**
    - it installs, and encodes with and without the digit split (`" 4"` merges only
      without it);
    - merges given as pairs install the same table;
    - a vocabulary missing é's two bytes drops them, and "heéllo" still merges to one token;
    - fourteen variants are refused, each with its code.
  - **Mutants:** accepting any pre-tokenizer, ignoring `byte_fallback`, and joining a pair
    merge wrongly each fail.
- **888 tests** pass on x86_64 and under qemu-aarch64 at the published akshara 1.3.3 tag; lint,
  fmt, vet and doc pass.
- **GPT-2 unchanged:** the 14 real-checkpoint outputs (`gpt2-lora`, `gpt2-qlora`, `gpt2-tula`,
  `gpt2-text` and the three `gpt2-qgguf` runs among them) are identical to 1.8.1's.
  - **The files `gpt2-tula` and `convert` write**, by 1.8.1 and 1.8.2 to the same paths, differ
    only in the `anukulana.version` they record, and in what follows from it: the signature, and
    the adapter's record of its checkpoint's sha256.
- **SmolLM2's real-weights targets pass at the cut:** `llama-fidelity`, `llama-cross`,
  `llama-adapt`, `llama-persist`, `llama-text` and `llama-qgguf` (all ten files with 0 params
  differing from ggml's dequantization). TinyLlama's were not re-run; the llama import code is
  unchanged since 1.8.1.

## [1.8.1] - 2026-12-15

Quantized llama GGUF, LoRA / QLoRA over llama, and llama persistence (roadmap 1.8.x, bites 1.8.e
to 1.8.g).
- **Quantized GGUF:** llama.cpp's own quantizer writes SmolLM2-135M in all ten of its standard types
  and TinyLlama-1.1B in Q2_K and Q4_K_M. Every file imports with **0 params differing** from
  ggml's own F32 dequantization of it, and the drift against the original weights is reported.
- **LoRA / QLoRA:** the GPT-2 head adapter trains over a frozen llama import and over its
  NF4-quantized copy: 0/8 → 8/8 on SmolLM2 and on TinyLlama, whose head is untied.
- **Persistence:** `convert` writes a llama model as a signed tula file from either door, and
  `llama-load` runs it. Every file reloads bit-identical to the direct import.

### Added

- **`convert` for llama** (bite 1.8.g, `src/llama_tula.cyr`). `convert` takes the llama path for
  a GGUF whose `general.architecture` is `llama`, or a safetensors whose `config.json` says
  `model_type` `llama`; any other source takes GPT-2's path, unchanged. The file
  (`anukulana.layout` = `hf-llama`):
  - **Tensors:** HF llama's set under HF names and `[out, in]` shapes, Wq / Wk in HF's
    half-split RoPE row order, each in its source dtype.
    - **From safetensors** the bytes are copied as they are.
    - **From GGUF** nothing is transposed (the data is already `[out, in]`), and `attn_q` /
      `attn_k` rows are moved back from Meta's interleaved order to HF's, inverting llama.cpp's
      permutation. Block types become their exact F32 values, except Q8_0, kept packed (INT8
      codes and an F16 `<name>.scale` of `[out, in / 32]`), each row moved with its scales.
  - **The descriptor, stored additively:** `cfg` F64 [8] as every converted file has it, plus a
    new `cfg.ext` F64 [16], the extended descriptor's slots 8..23 by meaning (norm kind, eps as
    N, position kind, RoPE base, RoPE scaling, MLP kind, head kind, QK-norm, gate, then 0s).
    A GPT-2 file is unchanged, and each loader refuses the other's layout.
  - **Metadata** as GPT-2's: kind, version, layout, the config, the source, and `hf.config`.
  - **The self-check:** the file reloads onto the direct import of its source, all 24
    descriptor slots and every param, bit for bit, or `convert` fails.
- **`llama-load <model.tula> [--pk <key file>]`**: run a converted llama file, signature
  verified, through the batch == decode check.
  - **The loader** (`anuk_llama_tula_import`) packs through the safetensors door's mapping over
    the tula source.
  - **It refuses:** an hf-gpt2 file, a context past the file's, a bad signature or key, and a
    `cfg.ext` that is not the block anukulana imports (RMSNorm, RoPE, SwiGLU; no QK-norm, gate,
    RoPE scaling or biases; reserved slots 0).
- **`_cv_finish_l`** (`src/convert.cyr`): `convert`'s shared tail takes the layout; GPT-2 still
  writes `hf-gpt2`.
- **`make llama-persist`:** convert SmolLM2 from both doors and its Q8_0 GGUF into `build/`, and
  `llama-load` each. The `llama` CI job runs it.

- **`llama-lora <model.{safetensors,gguf}>`** and **`llama-qlora <model.{safetensors,gguf}>`**
  (bite 1.8.f): `gpt2-lora` and `gpt2-qlora` for llama, from either door (by the file's magic),
  at context 8.
  - **The adapter:** the same head adapter (rank 8, Adam, 800 steps), on the tied or untied head
    (`ru_p_head`).
  - **The gates:**
    - LoRA: the adapter starts as a no-op, the loss descends, 8/8 after training, and the base's
      checksum is unchanged.
    - QLoRA: NaN-free, the loss descends, 8/8 after training, and the NF4 codes are unchanged.
  - **A gate first, new for llama:** the frozen features × head must equal rupantara's own
    `ru_model_fwd_n` logits, bit for bit.
- **`anuk_frozen_features` runs a llama descriptor** (`src/lora_demo.cyr`). It composes
  rupantara's public ops, since rupantara's own embed and norm helpers are private:
  - **the embedding** under RoPE is the token row alone;
  - **the final norm** is `ru_rms_fwd` at the descriptor's eps, built as 1/N as rupantara
    builds it;
  - **refused:** a token outside [0, V), and an extended LayerNorm at a non-default eps (no
    public LayerNorm takes an eps).

  For a GPT-2 descriptor every step is the call it was.
- **One core each:** `gpt2-lora` / `llama-lora` share `_anuk_lora_core`, and `gpt2-qlora` /
  `llama-qlora` share `_anuk_qlora_core`; both take the head from `ru_p_head`. `anuk_llama_lora`,
  `anuk_llama_qlora` and `anuk_llama_import_any` are in `src/llama.cyr`.
- **`make llama-adapt`** (SmolLM2) and **`make tinyllama-adapt`** (local: TinyLlama's QLoRA holds
  the f64 base and its NF4 copy at once, about 19 GB). The `llama` CI job runs `llama-adapt`, and
  the `tinyllama` job runs `llama-lora`.

- **`llama-qgguf <reference> <quantized.gguf> [--fixture <fixture.bin>]`**: `gpt2-qgguf` for
  llama.
  - **The reference:** an HF safetensors with its `config.json`, or an F32 / F16 GGUF.
  - **The gates:** the same 24-slot descriptor, at least one block-typed tensor, a NaN-free
    import, batch == decode bit-identical, and a relative RMS weight error < 1.
  - **Reported:** the tensor types, the params differing, the weight error, the logit drift, and
    with `--fixture` the agreement with HF's argmax.
  - **One routine for both models:** `gpt2-qgguf` and `llama-qgguf` share it (`_anuk_qgguf_m`),
    and `gpt2-qgguf`'s output is unchanged.
  - The llama GGUF door already read every block type, so no new dequantizer was needed.
- **`tests/oracle/gen_llama_quants.sh <model_dir> <work_dir> [--oracle]`**: builds llama.cpp's
  `llama-quantize` from the pinned tarball (tag b12242, no git) and writes the ten types. With
  `--oracle` it also writes ggml's `--allow-requantize` F32 dequantization of each.
  - **The ten types:** Q8_0, Q5_1, Q5_0, Q4_1, Q4_0, Q2_K, Q3_K_M, Q4_K_M, Q5_K_M and Q6_K.
  - **SmolLM2's K-quant mixes are mixed.** Its hidden size, 576, is not a multiple of 256, so
    llama.cpp falls back per tensor (Q2_K/Q3_K → Q4_0, Q4_K → Q5_0, Q5_K → Q5_1, Q6_K → Q8_0):
    180 of Q4_K_M's 272 tensors.
- **`make llama-qgguf`**: for each of the ten files, the import must equal ggml's dequantization
  with 0 params differing (or the target fails); then the drift is printed. With a wrong oracle
  file (Q4_0's dequantization given for Q8_0) it fails with "q8_0 differs from ggml".
- **`realweights.yml`'s `llama` job** writes the ten files and their ggml dequantizations, and
  runs `make llama-qgguf`. The llama.cpp tarball tree is cached. It has not run on GitHub yet.

### Verified

- **Persistence** (bite 1.8.g): every convert reloads bit-identical to its direct import (all
  134,659,584 params, all 24 slots), and `llama-load` passes batch == decode on each file.
  - **SmolLM2-135M, four sources:** the bf16 safetensors (a 269 MB file), the F32 GGUF (538 MB),
    the Q8_0 GGUF (143 MB, packed) and the Q4_K_M GGUF (450 MB: Q8_0 packed, Q5_0, Q4_K and Q6_K
    as F32).
  - **TinyLlama-1.1B** from its safetensors (its untied head): a 4.4 GB file, all 1,100,433,408
    params reloaded bit-identical, and `llama-load` passing batch == decode. `convert` plus
    `llama-load` took 19 min 10 s, most of it SHA-512 over the file: signed once and verified
    twice (the self-check and the load), at the pinned sigil's speed.
- **LoRA / QLoRA over llama** (bite 1.8.f), each with the frozen features × head == the model
  forward (0 logit diffs) and 0/8 → 8/8 on the target map:

  | Model | Command | Base | Notes |
  |---|---|---|---|
  | SmolLM2-135M | `llama-lora` | frozen, checksum unchanged | loss 13.54 → 0.0001; also through the GGUF door |
  | SmolLM2-135M | `llama-qlora` | NF4, codes unchanged | weight max error 0.469; f64-vs-NF4 argmax agreement 2/8 |
  | TinyLlama-1.1B | `llama-lora` | frozen, untied head | 36 s |
  | TinyLlama-1.1B | `llama-qlora` | NF4, codes unchanged | weight max error 0.329; argmax agreement 3/8; 1 min 54 s |

- **Against ggml's own dequantization: 0 params differing and 0 logit drift, every file.**
  - **SmolLM2-135M:** all ten types, 134,659,584 params each. Between them they hold Q3_K, Q4_K,
    Q5_K, Q6_K, Q4_0, Q4_1, Q5_0, Q5_1 and Q8_0 tensors.
  - **TinyLlama-1.1B:** Q2_K (89 real Q2_K tensors, plus Q3_K, Q4_K and Q6_K) and Q4_K_M,
    1,100,433,408 params each. Its widths divide by 256, so TinyLlama is the check on real
    Q2_K tensors: SmolLM2's Q2_K mix has none, since all of them fell back.
- **The drift on SmolLM2, against its safetensors weights** (reported; argmax agreement with HF
  over the fixture's 48 positions, where the unquantized import has 48/48):

  | Type | Relative RMS weight error | Argmax == HF's |
  |---|---|---|
  | Q8_0 | 0.57 % | 45/48 |
  | Q6_K | 1.00 % | 41/48 |
  | Q5_K_M | 3.43 % | 36/48 |
  | Q5_1 | 3.65 % | 35/48 |
  | Q5_0 | 4.17 % | 29/48 |
  | Q4_K_M | 4.40 % | 35/48 |
  | Q4_1 | 7.53 % | 18/48 |
  | Q3_K_M | 7.62 % | 19/48 |
  | Q4_0 | 8.36 % | 21/48 |
  | Q2_K | 10.24 % | 15/48 |

  A 135M model over arbitrary token patterns is sensitive, so agreement falls fast below 8 bits.
  On TinyLlama: Q4_K_M 6.47 % and 21/48; Q2_K 25.1 % and 14/48.

### Tests

- **`tests/tcyr/llama.tcyr` (+55, 171):**
  - **persistence (+24):**
    - both tiny llamas converted from safetensors and from GGUF, and Q8_0 (packed), Q4_0 and
      Q6_K GGUFs converted; every file reloads bit-identical to its direct import;
    - refused: an hf-llama file by the GPT-2 loader, an hf-gpt2 file by the llama loader, a
      context past the file's, the wrong key, and a signed file whose `cfg.ext` sets QK-norm.
  - **A test-data finding:** with the converter's Q/K row reorder switched off, only three of
    the five GGUF round trips failed at first. common.cyr's `_fillq` is periodic in the index;
    where its period divides the row width, every row is the same and a row permutation cannot
    be seen (the Q4_0 and Q6_K cases). The quantized cases now use a hashed filler (`_fillh`),
    and that mutant fails all five.
  - **the frozen features (+11):** on both tiny llamas (tied MQA; untied GQA at eps 1e-6) the
    features × head equal `ru_model_fwd_n`, bit for bit; a token outside [0, V) and an extended
    LayerNorm at eps 1e-6 are refused. A mutant whose final norm ignores the descriptor's eps
    fails the eps-1e-6 case.
  - **quantized GGUF (+20):** tiny llamas whose weights are `k/32`, values the test writer's
    block encoders hold exactly.
  - **The ten block types:** each written as Q8_0, Q4_0, Q4_1, Q5_0, Q5_1 (32 wide) and Q2_K,
    Q3_K, Q4_K, Q5_K, Q6_K (256 wide) must import through the GGUF door bit-identical to the same
    model written as F32.
  - Each case first checks that the file really holds the type.
- **Every suite:** 868 passed, on x86_64 and under qemu-aarch64.
  - **GPT-2 unchanged:** the 14 real-checkpoint outputs, `gpt2-lora`, `gpt2-qlora`, `gpt2-tula`
    and the three `gpt2-qgguf` runs among them, are identical to 1.6.2's.
  - **The files `gpt2-tula` and `convert` write** (checkpoint, adapter, converted model) were
    byte-identical to 1.8.0's before the version bump, written to the same paths; at 1.8.1 they
    differ only in the `anukulana.version` they record. The adapter records its checkpoint's
    file name, so it matches only at the same name. GPT-2's `convert` output is unchanged by the
    llama dispatch.

## [1.8.0] - 2026-12-15

The llama architecture, through both doors (roadmap 1.8.x, bites 1.8.a to 1.8.d). A
`LlamaForCausalLM` checkpoint imports onto rupantara 0.7's extended descriptor from Hugging Face
safetensors or from a llama.cpp GGUF, and runs. When HF also computes in float64, the forward
matches HF's to f64 round-off: last-row maxrel 6.1e-14 on SmolLM2-135M and 1.9e-13 on
TinyLlama-1.1B, whose untied head and 1.1 billion parameters are the scale check. The two doors
give bit-identical params on both models, and the GGUF comes from llama.cpp's own converter, so
anukulana's RoPE permutation is checked against llama.cpp's. Every GPT-2 command's output is
unchanged.

### Added

- **`llama <model.safetensors>`**: import a llama-architecture checkpoint, its config from the
  `config.json` beside it, print the config, and run the forward against the KV-cache decode
  (bit-identical on SmolLM2-135M).
- **`llama-oracle <model.safetensors> <fixture.bin> [--f64]`**: the llama HF-fidelity gate. Argmax
  must equal HF's at every position, and the last row's maxrel must be within the gate.
- **`llama-gguf <model.gguf>`** (bite 1.8.d): the llama import through the GGUF door, config from
  the `llama.*` metadata, and the batch == decode run.
- **`llama-cross <model.safetensors> <model.gguf>`**: the same checkpoint through both doors must
  give the same descriptor in all 24 slots, the same packed params bit for bit, and the same
  logits over 8 positions.
- **The GGUF door** (`src/llama.cyr`: `anuk_llama_gg_cfg`, `anuk_llama_gg_pack`,
  `anuk_llama_gg_import`, `anuk_llama_cross`). It shares the safetensors door's pack.
  - **No permutation.** llama.cpp's converter (`LlamaModel.permute`) already undoes HF's
    `rotate_half` layout, so GGUF's `attn_q` / `attn_k` rows are Meta's interleaved order.
  - **The same transpose.** ggml's `ne [in, out]` row-major data is HF's `[out, in]`. A GGUF
    tensor source (`GSRC_GG`, `src/gpt2.cyr`) presents its dims in row-major order, so the
    pack's shape checks are unchanged.
  - **The config comes from the metadata.** `general.architecture` must be `llama`; the
    `llama.*` sizes are required; V is `token_embd`'s outer dim (`llama.vocab_size`, when given,
    must agree); the head is tied when there is no `output.weight`.
  - **eps is an f32 in GGUF** (`9.9999997e-06` for 1e-5), so it maps to 1/N when 1/N rounds to
    that f32: strictly between the midpoints to its f32 neighbours (`_llama_f32_near`). Both doors
    then build the same descriptor.
  - **Refused, with a message:** experts, RoPE scaling (a scaling type other than `none`, or a
    `rope_freqs` tensor), biases, an odd head dimension, a `rope.dimension_count` or key/value
    length off the head dimension, an eps that is not 1/N.
  - Any GGUF dtype the reader takes is accepted (F32, F16 and the block types).
- **`gg_kv_float`** (`src/gguf.cyr`): a float KV (f32 or f64) as an f64 bit pattern, with its
  width.
- **`tests/oracle/gen_llama_gguf.sh`**: writes a checkpoint's F32 GGUF with llama.cpp's own
  `convert_hf_to_gguf.py`, at the commit `gen_kquants.sh` builds (tag b12242, fetched as a tarball
  by SHA). On SmolLM2-135M and TinyLlama-1.1B:
  - **SmolLM2:** 134,659,584 params and 393,216 logits, 0 differing between the doors.
  - **TinyLlama:** 1,100,433,408 params and 256,000 logits, 0 differing. Its untied head comes
    from `output.weight`; `llama-gguf` takes 19 s.
- **`src/llama.cyr`**: `anuk_llama_cfg`, `anuk_llama_pack`, `anuk_llama_import`,
  `anuk_llama_describe`, `anuk_llama_oracle`, `anuk_llama_cfg_bytes` (a llama `cfg` is
  rupantara's 24-slot extended descriptor, 192 bytes) and `anuk_llama_bad_name`.
  - **The config** comes from `config.json`; nothing is inferred from shapes. RMSNorm's eps maps
    to rupantara's 1/N only when 1/N is exactly the parsed value. `rope_theta` may be an integer
    or an integral float. `tie_word_embeddings` chooses the head, and HF's own defaults apply when
    a key is absent (untied, eps 1e-6, base 10000, MHA).
  - **Refused, with a message:** another `model_type` or activation, `attention_bias`,
    `mlp_bias`, a non-null `rope_scaling`, an odd head dimension, a `head_dim` that disagrees,
    an eps that is not 1/N.
  - **The pack:**
    - every projection is transposed from HF's `[out, in]` to rupantara's `[in, out]`;
    - Wq and Wk rows are permuted from HF's half-split RoPE form to the interleaved pairs
      rupantara rotates (HF row `h·hd + p·hd/2 + i` → column `h·hd + 2i + p`);
    - W1 / W3 / W2 are `gate_proj` / `up_proj` / `down_proj`;
    - the bias and RMSNorm beta slots are written as zeros;
    - a missing or mis-shaped tensor is refused by name.
- **The fixtures** (`tests/oracle/gen_llama_fixture.py`, a disposable venv). Both are
  SmolLM2-135M (HuggingFaceTB, revision `93efa2f`, Apache-2.0), three 16-token sequences, in the
  `ANUKFIX1` format.
  - **`tests/fixtures/llama_oracle_v1.bin`: HF as people run it, in float32.** Measured: argmax
    exact at all 48 positions, last-row maxrel 1.69e-5 worst of 3. Gated at 1e-4
    (`ORACLE_GATE_MAXREL_LLAMA`).
  - **`tests/fixtures/llama_oracle_f64_v1.bin` (`--f64`): HF in float64 throughout.** Measured:
    last-row maxrel 6.1e-14 worst of 3 (maxabs 1.1e-13). Gated at 1e-11
    (`ORACLE_GATE_MAXREL_F64`).
  - **Why two.** The float32 gap failed GPT-2's 1e-5 on one sequence, so it was checked before
    any gate moved. With HF's model in float64 the gap shrank only to about 1e-5 absolute. In the
    installed transformers 5.27, three parts stay float32 whatever the model's dtype: RoPE's
    cos/sin (`LlamaRotaryEmbedding.forward`), `LlamaRMSNorm` (it casts to float32) and eager
    attention's softmax. With those three in float64 the gap is 6.1e-14. So anukulana computes
    HF's math, and the float32 fixture's 1.7e-5 is HF's own rounding. Both fixtures regenerate
    byte-identical.
- **TinyLlama-1.1B, the scale and untied-head check (bite 1.8.c).** The checkpoint is
  `TinyLlama/TinyLlama-1.1B-intermediate-step-1431k-3T`, revision `59f6f37`, the base model,
  f32, 4.4 GB, Apache-2.0. Its config omits `rope_theta`, so the 10000 default is exercised too.
  - **Its fixtures:** `tests/fixtures/tinyllama_oracle_v1.bin` and `tinyllama_oracle_f64_v1.bin`,
    the same generator and sequences.
  - **Measured:** 1,100,433,408 params, none NaN; batch == decode bit-identical; argmax exact at
    all 48 positions (the smallest HF top-2 margin is 0.0073); last-row maxrel 1.93e-5 against HF
    in float32 and 1.9e-13 against HF in float64 throughout. Both pass the SmolLM2 gates
    unchanged.
  - **Cost:** `llama` takes 20 s end to end, about 11 s of it the import; peak resident memory
    is 13.0 GB (8.8 GB of f64 params plus the mapped file).
- **`make llama-fidelity`** runs both gates and `llama` on `~/models/smollm2-135m`, and
  **`make tinyllama-fidelity`** runs them on `~/models/tinyllama-1.1b`. **`make llama-cross`** and
  **`make tinyllama-cross`** run `llama-gguf` and `llama-cross` on the GGUF beside each; the
  TinyLlama one needs about 20 GB of memory (two imports), so it is a local gate.
- **`realweights.yml` gains two jobs, `llama` and `tinyllama`.** Each fetches its checkpoint and
  `config.json` at the pinned revision, sha256-checked, and runs its make target. TinyLlama is
  fetched each run, not cached. The `llama` job also writes SmolLM2's GGUF with llama.cpp's
  converter (pinned package versions) and runs `make llama-cross`. Neither job has run on GitHub
  yet.

### Changed

- **`src/oracle.cyr`:** the scoring half of `anuk_gpt2_oracle` is now `_orc_gate`, with the gate
  as a parameter. GPT-2's gate is still 1e-5, and `gpt2-oracle`'s output is unchanged.
- **`src/main.cyr`:** `_anuk_run_check` names its model, for `llama`'s report. GPT-2's report is
  unchanged.
- **`tests/common.cyr`:** the test GGUF writer takes a caller-built KV list (u32, f32 as raw bits,
  string), alongside its GPT-2 metadata; its existing modes are unchanged.

### Performance

- **The transposing copy is blocked:** 64 HF rows are read at once, then written out input by
  input, so each input's stores for the block fall within one head's columns.
  - **The win:** on TinyLlama-1.1B the import goes from 11.09 s to 10.64 s, 4 % (min of 3 runs
    each, no overlap).
  - **Unchanged:** the packed params' hash on both checkpoints.
  - **Where the rest goes:** the import is compute-bound at about 9.4 ns a weight for the
    per-element widen and copy, the rate the GPT-2 import already has. Page faults are not the
    cost: a second pack into the same, already-faulted params, from the same mapping, takes
    10.3 s.

### Tests

- **`tests/tcyr/llama.tcyr`, a new suite (116 assertions):**
  - the config reader on SmolLM2's and TinyLlama's configs, the defaults, and 14 refusals;
  - the RoPE permutation worked by hand, and a check that it is a permutation;
  - **two synthetic llamas written in HF's layout:** tied MQA at base 10000 (as a float) and
    eps 1e-5, and untied GQA at base 500000 and eps 1e-6. rupantara's forward over each import
    equals, within 1e-9, a forward written in the test that follows HF's `modeling_llama`
    literally: `rotate_half` on the unpermuted weights, `x Wᵀ`, `repeat_kv`. That reference
    never uses the importer's permutation or transposes. Decode equals batch on both;
  - a missing and a mis-shaped tensor refused by name, and the bias and beta slots zeroed
    whatever the buffer held;
  - **the blocked copy against a per-element reference:** 150 rows (two full blocks of 64 and a
    partial one), with and without the permutation, every value checked after a sentinel fill;
    also exactly one block, and one row. The forward tests could not catch a block bug, since
    their matrices have fewer than 64 rows. A mutant that indexes a block's columns from the
    block start fails exactly the two multi-block cases;
  - **the GGUF door (+45):**
    - both tiny llamas written as llama.cpp lays them out, with the permutation written from
      llama.cpp's definition (reshape to heads × 2 × hd/2, swap the middle axes); GGUF params equal
      the HF door's bit for bit, with the same descriptor, and decode equals batch;
    - the f32-eps mapping: 1/100000 rounds to f32(1e-5) and 1/99999 and 1/100001 do not; f32(3e-5)
      is refused;
    - 11 metadata refusals and the defaults (no `head_count_kv` is MHA, no `freq_base` is 10000,
      no `output.weight` is tied);
    - **a fuzz of the GGUF door:** 3,000 mutated files against a guard page, through `gg_open`,
      `anuk_llama_gg_cfg` and `anuk_llama_gg_pack`; no crash, every result in range.
  - **Mutation (GGUF):** permuting the GGUF's Q/K again fails the two cross cases; not reversing
    ggml's dim order fails four; checking the f32 eps as an exact f64 fails eleven.
- **Mutation.** Dropping the Q permutation, dropping the K permutation, or storing the
  projections untransposed each fails the two forward assertions. On the real checkpoint,
  dropping the Q permutation, or permuting Wk over the query heads, fails both fixtures on
  every sequence.
- **Fuzz (`tests/tcyr/fuzz.tcyr`, +6): `anuk_llama_cfg` on 7,000 mutated config texts.** The
  rounds are byte mutations, digit rewrites (sizes, eps, base), truncations and 1,000 garbage
  texts. Each text ends against an unmapped page, so an over-read faults. No crash; every result
  is 0 or -1; every accepted text gives a descriptor rupantara accepts. The pack needs no fuzz of
  its own: it reads through the already-fuzzed safetensors reader's bounds-checked ranges, and
  writes only at offsets computed from the checked config.
- **Every suite:** 813 passed (+122), on x86_64 and under qemu-aarch64. The 14 GPT-2 real-checkpoint
  commands' outputs are identical to 1.6.2's. The tula files they write differ only in the
  `anukulana.version` they record, now `1.8.0` (as 1.7.0 recorded).


## [1.7.0] - 2026-12-15

Onto rupantara 0.7.1 (roadmap 1.7.x). rupantara's 0.7.x settled the API shape its 1.0 freezes;
anukulana takes the dependency move and the public layout names. Every real-checkpoint output is
unchanged. The tula files it writes differ from 1.6.2's only in the version they record.

### Changed

- **`[deps.rupantara]` 0.6.1 → 0.7.1.** `cyrius.lock` is re-pinned to the 0.7.1 tag's commit; only
  that line moved. None of rupantara's 93 new function names collides with anukulana or any vendored
  library.
- **The layout helpers use rupantara's public names** (rupantara ADR 0006).
  - **The rename:** all 233 calls to the 29 underscore helpers (`_cfg_*`, `_ru_o_*`, `_p_*`, `_b?`,
    `_ru_blk_base`) now use `ru_cfg_*`, `ru_o_*`, `ru_p_*`, `ru_p_b?` and `ru_blk_base`.
  - **How:** a mechanical rename of whole identifiers, following the alias table read from
    rupantara's own source (each underscore name is a one-line alias of its public name).
  - **Files:** 10 source files and 6 test files (`tests/common.cyr` and five suites).
  - **Why:** rupantara keeps the underscore names through 1.x, so nothing broke; the rename keeps
    anukulana off private-looking names in the surface rupantara 1.0 freezes.
  - **Size:** the DCE binary is 4,096 bytes smaller (958,640 → 954,544), one alias call fewer per
    site. Not a speed claim: the import benchmarks were run but not compared.

### Decided, no change needed

- **The config descriptor** (rupantara ADR 0005). The 8-slot descriptor, the 64-byte `cfg` and the
  checkpoint's F64 `[8]` are untouched. The extended 24-slot form is opt-in, and a llama import
  (1.8.x) is where anukulana first needs it.
- **The allocating entries** (rupantara ADR 0007). `ru_model_fwd`, `ru_model_fwd_n` and
  `ru_model_fwd_row` stay in rupantara's 1.x surface. `gpt2-oracle` and `gpt2-cross` keep their
  bounded calls.

### Verified

- **Every suite:** 691 passed, 0 failed, the same as before the move, on x86_64 and again under
  qemu-aarch64 (all 11 suites; CI's aarch64 lane is native).
- **Quality gates:** `make fmt-check`, `lint`, `vet` and `doc` are clean, and `make bench` runs.
- **A golden comparison of every real-checkpoint command** against the 1.6.2 binary on rupantara
  0.6.1. The 14 commands, on GPT-2:
  - `gpt2`, `gpt2-oracle`, `gpt2-lora`, `gpt2-qlora` and `gpt2-tula`;
  - `gpt2-gguf` and `gpt2-cross`;
  - `gpt2-qgguf` on Q8_0 (with the fixture), Q4_K_M and Q2_K;
  - `convert`, then `gpt2-load`;
  - `gpt2-text` through both doors.

  Their output is identical after the pin move and again after the rename. Only the echoed output
  paths and the wall-clock ms-per-token line differ. `make text-gate`: 4 passed.
- **The tula files differ only in the version they record.** The checkpoint, the adapter and the
  converted model carry `anukulana.version` in their signed metadata, which is now `1.7.0`, so
  their bytes and signatures change. Before the version bump all three hashed the same as 1.6.2's.
  As a control, the 1.7.0 tree with the packed version set back to 10602 writes all three
  byte-identical to 1.6.2's.

## [1.6.2] - 2026-12-12

Text in, text out. `gpt2-text` continues a text prompt with GPT-2's own tokenizer (akshara
1.3.2, newly wired) and reproduces HF transformers' greedy continuations id for id. It is
additive: one new command and one new module. Every existing command, gate and frozen surface
is unchanged, and `make fidelity` and `gpt2` give the same results on the new build. Also
in this release: the cross-repo requests filed on 2026-11-09 (Docs, below).

### Added

- **Text in, text out: `gpt2-text <model> <prompt> [--n <count>] [--vocab <dir>] [--ids]`.**
  GPT-2's own tokenizer encodes the prompt and the imported model continues it greedily
  through rupantara's KV-cache decode. The text streams to stdout as it is generated.
  - **Tokenizer.** It comes from akshara 1.3.2's pretrained-GPT-2 profile, now wired as
    `[deps.akshara]` (`dist/akshara-gpt2.cyr` only, plus the stdlib `unicode` leaf).
    `src/text.cyr` reads HF's `vocab.json` (bayan's JSON) and `merges.txt` into it.
  - **Example:** "Hello, my name is" continues " John. I'm a writer, and I'm a writer.
    I'm a writer. I'm" — 66 ms per token on GPT-2 small, 2.8 s for the whole run
    including the import.
  - **Self-check.** Each run first requires the tokenizer's known GPT-2 ids: `Hello`
    15496, ` world` 995, `,` 11, ` the` 262, `<|endoftext|>` 50256.
  - **The new gate: HF transformers' greedy GPT-2, id for id.**
    `tests/oracle/gen_text_fixture.py` (a disposable venv) writes
    `tests/fixtures/gpt2_text_v1.tsv`: four prompts, prose, a fact, a novel and code
    with indentation. Each has HF's 20-token greedy continuation, computed in float32
    and float64, which agree. `make text-gate` (`tests/oracle/text_gate.sh`) requires
    `gpt2-text --ids` to reproduce every id.
    - All four pass through the safetensors door and the GGUF door.
    - The smallest top-2 logit margin on any step is 0.0072, well above the forward's
      measured error (maxrel 1.049e-6).
    - The gate fails on a fixture with one id changed.
    - `realweights.yml` fetches `vocab.json` and `merges.txt` at the pinned revision,
      sha256-checked, and runs it.
  - **Tests.** `tests/tcyr/text.tcyr` has 39 assertions; the suite is 652 → **691**,
    also run under `--bounds` and qemu aarch64.
    - It covers merges.txt line handling and every `anuk_vocab_load` code on a
      GPT-2-shaped vocabulary written to `/tmp` (JSON `\u` escapes, ids written out of
      order, a CRLF line).
    - It checks the greedy loop against a full forward recompute at every step, on a
      small random model whose answers depend on token and position.
    - Mutation: 4/4 loop bugs caught: a wrong decode position, a skipped prompt id, no
      context stop, no `<|endoftext|>` stop. The first version's model answered the
      same id in every context and missed the wrong position, so the test now asserts
      at least three distinct ids.
  - **Unchanged:** `make fidelity` (maxrel 1.049e-6) and `gpt2` (batch == decode
    bit-identical) on the new build.

### Docs

- **The requests to other repos are filed**, each as an open issue in that repo's
  `docs/development/issues/` (the maintainer's go, 2026-11-09):
  - **sigil:** SHA-512 throughput;
  - **rupantara:** the softmax / `exp` cost, and the 29 layout helpers anukulana uses;
  - **akshara:** a pretrained GPT-2 vocabulary;
  - **tula:** the per-block INT8 scale sidecar, and anukulana's input for the 1.8 int4 ADR. tula had
    no issues folder; this filing starts one.

  The numbers were re-measured for the filings: SHA-512 at about 19 MB/s against SHA-256's 319 MB/s,
  and `ru_softmax_fwd` at 10.1 ms over 8 × 50,257 logits, of which the `f64_exp` builtin is 14.5 ns
  per call (58 %).
- **Corrected:** the roadmap and `docs/benchmarks.md` attributed the softmax's `exp` to ganita. It is
  the cyrius `f64_exp` builtin (x87 on x86_64), which is why nothing was filed with ganita.
- **`roadmap.md`** lists each filing under Gates / relations, with its file name.

## [1.6.1] - 2026-11-09

The rest of the roadmap's 1.6.x line, the quantized GGUF door.

- **The K-quants:** the GGUF door reads Q2_K, Q3_K, Q4_K, Q5_K and Q6_K, so llama.cpp's standard
  mixes import (`Q2_K`, `Q3_K_M`, `Q4_K_M`, `Q5_K_M`, `Q6_K`). The real K-quant files come from
  llama.cpp's own `llama-quantize`, built at test time at a pinned release (the maintainer's call,
  2026-11-09).
- **Checked against ggml itself:** on the real GPT-2, all ten formats (1.6.0's legacy types
  included) match ggml's own dequantization, with 0 of 124,439,808 params differing in each.
- **`convert` keeps Q8_0 packed**, losslessly: INT8 codes and their F16 block scales. A Q8_0 GPT-2
  converts to 134.9 MB instead of 497.8 MB, in 25 s instead of about 80 s.
- **`gpt2-qgguf --fixture`** measures drift over the HF-oracle fixture's 48 positions.
- **A manual `gguf` CI job** runs the GGUF door's gates.

**Additive, as in 1.6.0.** Files that used to be refused now open, and there are new options,
functions and a metadata key. No frozen signature, gate or exit code changed, and every earlier
result is unchanged; the Q6_K speed-up below is bit-identical. A Q8_0 GGUF's converted file now
holds INT8 tensors instead of F32 ones, and loads to the same params. Toolchain and dependencies
are unchanged (cyrius 6.7.18; sigil 3.13.15, tula 1.6.1, rosnet 1.4.1, rupantara 0.6.1).

### Added

- **The K-quant decoders**, ports of ggml's `dequantize_row_q{2,3,4,5,6}_K` in the same loop order.
  - **Exact:** every product is exact in f32 (at most 23 significant bits) and so in f64. Q3_K and
    Q6_K need nothing more.
  - **Q2_K, Q4_K and Q5_K** subtract `dmin * m`, which rounds in f32, so that difference is rounded
    to f32, as for Q4_1.
  - **Ids:** `GG_T_Q2_K()` (10) through `GG_T_Q6_K()` (14). `gg_type_name` and `gg_type_is_quant`
    cover them. `gpt2-qgguf` and `convert` take them unchanged; `convert` records, for example,
    `anukulana.source.quant = Q4_K,Q6_K`.
- **`tests/oracle/gen_kquants.sh <model_dir> <work_dir> [--oracle]`.**
  - **What it does:** clones llama.cpp at tag `b12242` (commit `3b4d6ab3`, checked) into the work
    folder, builds only `llama-quantize`, and writes the five mixes from `gen_gguf.py`'s F32 GGUF.
  - **Cost:** about 2 minutes on this box. It needs git, cmake and a C++ compiler; none of them,
    nor llama.cpp, is ever a build, run or test dependency.
  - **`--oracle`** also writes ggml's F32 dequantization of every quantized file
    (`--allow-requantize … F32`, ggml's `dequantize_row_*`).
- **`gpt2-qgguf` reports the params that differ bit for bit.** Against a ggml-dequantized
  reference that count must be 0.
- **`convert` keeps Q8_0 packed.**
  - **Layout:** each Q8_0 tensor is written as INT8 codes in HF's layout, plus an F16 sidecar
    `<name>.scale` holding ggml's block scales unchanged, one per 32 codes.
  - **The scale's shape names the block axis:** `[d0/32, d1]` for a Conv1D weight (blocks run down
    dim 0 once transposed back), `[d0, d1/32]` for an embedding, `[d0/32]` for a vector. The two
    2-D shapes can't coincide.
  - **Loading:** the tula door decodes `q × d`, the GGUF import's own product, so the reload stays
    bit-identical. An INT8 tensor without a valid sidecar is refused.
  - **Metadata:** a new key, `anukulana.packed`, records the packed types.
  - **The other block types stay exact F32** until tula has a 4-bit dtype (tula 1.8).
  - **On the real Q8_0 GPT-2:** the file is 134.9 MB, against 497.8 MB as F32. `convert` takes
    25.4 s, mostly signing, and `gpt2-load` 10.6 s, against about 80 s and 28.5 s for an F32
    convert.
- **`gpt2-qgguf … --fixture <fixture.bin>` and `anuk_oracle_agreement(fix_path, cfg, params, out)`.**
  - **What it reports:** argmax agreement with HF over the HF-oracle fixture's positions (48 for
    `gpt2_oracle_v1.bin`), for the quantized file and for the reference, plus the worst last-row
    logit gap to HF. Reported, not gated.
- **`realweights.yml` gains a manual `gguf` job.** It:
  - fetches `config.json` at the pinned revision, sha256-checked;
  - writes the F32 and legacy GGUFs in a Python venv (`actions/setup-python` pinned by commit;
    gguf 0.19.0, numpy 2.5.4, safetensors 0.8.0);
  - builds `llama-quantize` through `gen_kquants.sh`, with a cache for the build;
  - runs `gpt2-gguf` and `gpt2-cross`, then for every quantized file `gpt2-gguf`, the
    ggml-dequantization check (it fails unless 0 params differ) and `gpt2-qgguf --fixture`;
  - converts and loads the Q8_0 file.

### Changed

- **`gg_open` requires a K-quant tensor's `ne0` to be whole 256-weight superblocks.** Q8_K, the IQ
  and TQ types, MXFP4 and BF16 are still rejected.
- **`tests/oracle/gen_gguf.py` writes `gpt2.attention.layer_norm_epsilon`**, read from `config.json`.
  llama.cpp's loader requires it, and `llama-quantize` refused the file without it. anukulana
  ignores it, so a regenerated `model.gguf` differs from 1.6.0's by that one KV.
- **`tests/oracle/gen_qblocks.py`** gains a `kquants` mode. Its default output is unchanged:
  `gguf_qblocks_v1.gguf` regenerates byte-identical.
- **Q6_K decoding computes its 16 `d * scale` products once per superblock**, instead of four times
  per weight position. The values are the same, so it is bit-identical, and 1M weights take 5.4 ms
  instead of 9.6 ms.
- **`convert`'s report** names the types it kept packed and the ones it dequantized.
- **`anukulana_version()` `10600` → `10601`.** Files written by this release record
  `anukulana.version = 1.6.1`. The `smoke.tcyr` assertion moves with it.

### Tests

- **`tests/fixtures/gguf_kblocks_v1.gguf` (94 KB, new):** written by `gen_qblocks.py … kquants`;
  regenerates byte-identical.
  - **Contents:** 16 superblocks of each K-quant, every byte random, with the edge-case scales and
    minimums forced in.
  - **The check:** all 20,480 values match gguf-py's `dequantize` bit for bit, and sub-ranges across
    superblock boundaries read what the whole read gave.
- **`tests/tcyr/gguf.tcyr` also adds:**
  - a GPT-2 round trip in each K-quant at C = 256, bit-identical params and logits, through a
    test-side encoder (`_ggw_kblock`, fixed scales);
  - the rejects: half a superblock, a short payload, a 32-weight row.
- **`tests/tcyr/convert.tcyr`:**
  - Q4_K and Q6_K convert to files that reload bit-identical and match the F32 safetensors twin
    byte for byte.
  - A Q8_0 GPT-2 converts packed: INT8 tensors, with `.scale` sidecars of the right shapes along
    both axes, `anukulana.packed`, and a reload equal to the exported params.
  - The convention read directly: both axes, a vector and an unaligned sub-range. Refused: INT8
    with no sidecar, an F32 sidecar, and a sidecar of neither shape.
  - `_cv_gg_q8_pack` against the GGUF reader, with a different scale per block in both
    orientations. This test was added after a scale-order mutant survived the fixed-scale round
    trips; it now fails.
- **`tests/tcyr/fuzz.tcyr`:** the 1.6.0 rounds run again over a five-K-quant image (ne0 = 512), and a
  Q6_K over-read mutant faults at the guard page.
- **Mutation:** ten K-quant mutants all fail `gguf.tcyr`: the f32 rounding, a min nibble, Q3_K's
  scale and hmask bits, `get_scale_min_k4`, Q5_K's high bit, Q6_K's high bits and scale index, and
  the superblock check.
- **Mutation, the packed path:** the read's axis-1 index, unsigned codes, the pack's code order and
  its scale order all fail `convert.tcyr`.
- **Totals:** 652 assertions in 10 suites (482 at 1.6.0). The GGUF, fuzz and convert suites pass
  on aarch64 under qemu. fmt, lint (0 warnings), vet and doc are clean.
- **Real checkpoint:** the five mixes from `gen_kquants.sh`, plus 1.6.0's legacy files regenerated
  with the new KV.
  - **ggml's dequantization:** `gpt2-qgguf <ggml-f32> <file>` reports 0 params differing and 0
    logit drift for all ten files.
  - **The mixes' types:**
    - `Q2_K`: Q2_K ×12, Q3_K ×36, Q6_K ×1;
    - `Q3_K_M`: Q3_K ×12, Q4_K ×34, Q5_K ×2, Q6_K ×1;
    - `Q4_K_M`: Q4_K ×36, Q6_K ×13;
    - `Q5_K_M`: Q5_K ×36, Q6_K ×13;
    - `Q6_K`: Q6_K ×49.
  - **Drift** against the F32 import over the 8-position demo input (top-2 margins 0.02 to 1.1):

    | Mix | File | Weight rel. RMS | Logit max abs | Argmax agreement |
    |---|---|---|---|---|
    | Q6_K | 105.0 MB | 0.0183 | 3.10 | 7/8 |
    | Q5_K_M | 97.0 MB | 0.0275 | 3.98 | 6/8 |
    | Q4_K_M | 89.5 MB | 0.0488 | 5.10 | 6/8 |
    | Q3_K_M | 79.8 MB | 0.0846 | 8.92 | 6/8 |
    | Q2_K | 68.9 MB | 0.1715 | 22.62 | 3/8 |

  - **Each imports and runs** with batch == decode bit-identical (`gpt2-gguf` on Q4_K_M: 3.2 s).
    `convert` of Q4_K_M takes 91.9 s and reloads bit-identical; `gpt2-load` takes 30.5 s.
  - **The `gguf` job's quantized-file loop and Q8_0 step, run locally as written:** all ten files
    pass `gpt2-gguf` and the ggml check with 0 params differing, and the packed Q8_0 convert and
    `gpt2-load` pass.
  - **Agreement with HF's argmax over the fixture's 48 positions** (`--fixture`; the reference is
    48/48 every time):

    | Format | Agreement | Worst last-row logit gap |
    |---|---|---|
    | Q8_0 | 41/48 | 1.23 |
    | Q4_K_M | 39/48 | 6.59 |
    | Q6_K | 37/48 | 3.56 |
    | Q3_K_M | 36/48 | 4.22 |
    | Q5_K_M | 35/48 | 4.75 |
    | Q2_K | 24/48 | 12.12 |
    | Q5_1 | 21/48 | 8.66 |
    | Q4_1 | 14/48 | 18.93 |
    | Q4_0 | 12/48 | 15.63 |
    | Q5_0 | 10/48 | 8.68 |

    **This is steadier than 8 positions, but still a near-tie measure.** The fixture's inputs are
    integer patterns too: 38 of its 48 positions have a top-1 / top-2 margin under 1 logit, and 22
    under 0.5. So even Q8_0's 1.2-logit drift flips 7 of them, and the order between neighbouring
    formats is noise. Text inputs, once akshara can tokenize GPT-2, would measure it properly.

## [1.6.0] - 2026-11-09

The roadmap's 1.6.0: the GGUF door reads llama.cpp's legacy quantized block types, Q4_0, Q4_1,
Q5_0, Q5_1 and Q8_0. Through 1.5.1 a quantized tensor was rejected at open. Everything here is
additive (STABILITY.md): a new command, new functions, and files that used to be refused. No frozen
signature, gate or exit code changed, and every F32 / F16 / safetensors result is unchanged.
Toolchain and dependencies are unchanged (cyrius 6.7.18; sigil 3.13.15, tula 1.6.1, rosnet 1.4.1,
rupantara 0.6.1).

### Added

- **Dequantization at import, exactly as ggml does it.**
  - `gg_read_f64` / `gg_read_f64_range` decode the five block types. A range can start or end
    inside a block; only the blocks it touches are read.
  - **The values are ggml's own f32 dequantization, widened to f64.** For Q8_0, Q4_0 and Q5_0 the
    product `q * d` is exact in both precisions. For Q4_1 and Q5_1, `q * d + m` is rounded to f32
    as ggml rounds it; without that step 164 of the oracle's 1,024 Q5_1 values differ.
  - **New accessors:** `GG_T_F32()` … `GG_T_Q8_0()` (the ggml type ids), `gg_entry_nbytes(e)`,
    `gg_type_name(t)` and `gg_type_is_quant(t)`.
- **`gpt2-qgguf <reference> <quantized.gguf>`:** a quantized GPT-2 against the unquantized import
  of the same checkpoint. The reference can be HF safetensors or an F32 / F16 GGUF.
  - **Gated:** the same config; at least one block-typed tensor; no NaN; batch == decode
    bit-identical; and weights closer to the reference than zero is (relative RMS error < 1).
  - **Reported, not gated** (as `gpt2-qlora` reports NF4): the tensor types, the weight error, the
    logit drift and the argmax agreement over 8 positions.
- **`anuk_weight_drift(p, q, n, out)`:** the max `|p - q|`, the relative RMS error and the NaN
  count. This is `gpt2-qgguf`'s weight measure.
- **`convert` takes a quantized GGUF.** Each block-typed tensor is written as F32 holding exactly
  ggml's dequantized values, so the file loads to what importing the GGUF gives. The new metadata
  key `anukulana.source.quant` records the source's types (for example `Q4_0`). Keeping the codes
  packed is later 1.6.x work.
- **`tests/oracle/gen_gguf.py` takes an optional block type** (`Q4_0` … `Q8_0`). It quantizes with
  gguf-py's reference quantizer the tensors llama.cpp's converter would: `token_embd` and each
  block's four weights. Norms, biases and `position_embd` stay F32.

### Changed

- **`gg_open` validates block tensors before any read:** `ne0` must be a whole number of blocks,
  and the payload must be exactly blocks × block bytes. Every other type id, the K-quants
  included, is still rejected.
- **`convert`'s report names the source's block types**, and its result line says they became
  exact F32 rather than "source precision".
- **`tests/common.cyr`'s GGUF writer** takes raw payloads, encodes the five block types at a fixed
  scale of 1/32 (`_ggw_qblock`), and exports a GPT-2 with its weights in one of them
  (`_export_gguf_q`).
- **`anukulana_version()` `10501` → `10600`.** Files written by this release record
  `anukulana.version = 1.6.0`. The `smoke.tcyr` assertion moves with it.

### Tests

- **`tests/fixtures/gguf_qblocks_v1.gguf` (24.8 KB, new):** the decoders' oracle, written by
  `tests/oracle/gen_qblocks.py` (gguf 0.19.0, numpy 2.5.4; regenerates byte-identical).
  - **Contents:** 32 blocks of each type, every byte random, with edge-case scales forced in:
    ±0, subnormal, ±65504, ±inf and NaN.
  - **Reference:** gguf-py's `dequantize` of each block tensor, stored as F32.
  - **The check:** `tests/tcyr/gguf.tcyr` requires all 5,120 values to match bit for bit (a NaN
    matches any NaN), and nine sub-ranges to read what the whole read gave.
- **`tests/tcyr/gguf.tcyr` also adds:**
  - a GPT-2 round trip in each of the five types through `anuk_ggpt2_pack`, bit-identical to the
    original params and logits;
  - the rejects: a row that isn't whole blocks, a short payload, and every unsupported type id
    from 4 to 39;
  - `anuk_weight_drift` on exact cases.
- **`tests/tcyr/convert.tcyr`:** each type converts to a file that reloads bit-identical. Its
  tensors are byte-identical to the F32 safetensors convert of the same params, and
  `source.quant` names the type.
- **`tests/tcyr/fuzz.tcyr`, against the guard page:**
  - 30k byte mutations of a five-type image;
  - 20k structure-aware mutations of `ne0`, the type and the data offset;
  - a truncation sweep, plus random sub-range reads on every accepted file.

  Two over-read mutants, one in the extent check and one in the Q8_0 decoder, fault there. Seven
  mutants of the decoders and the whole-block check (a high bit, a code offset, the int8 sign, the
  f32 rounding of Q4_1 and of Q5_1, a partial-block skip, the check itself) all fail `gguf.tcyr`.
- **Totals:** 482 assertions in 10 suites (297 before). The GGUF, fuzz and convert suites pass
  on aarch64 under qemu. fmt, lint (0 warnings), vet, doc and `--locked` are clean.
- **Real checkpoint:** GPT-2 small, quantized from the pinned safetensors with
  `gen_gguf.py <type>`.
  - **The import equals gguf-py's dequantization exactly** in every type: all 124,439,808 packed
    params, compared with an F32 GGUF that gguf-py dequantized.
  - **Each type imports and runs** with batch == decode bit-identical. `gpt2-gguf` takes 2.1 s on
    Q4_0 and 2.7 s on Q8_0.
  - **Drift**, against the F32 import over the 8-position demo input:

    | Type | File | Weight rel. RMS | Logit max abs | Argmax agreement |
    |---|---|---|---|---|
    | Q8_0 | 134.9 MB | 0.0056 | 1.09 | 8/8 |
    | Q5_1 | 96.3 MB | 0.0385 | 6.79 | 2/8 |
    | Q5_0 | 88.6 MB | 0.0443 | 9.01 | 1/8 |
    | Q4_1 | 80.8 MB | 0.0796 | 16.09 | 3/8 |
    | Q4_0 | 73.1 MB | 0.0890 | 15.67 | 3/8 |

    The demo input is an integer pattern, not text, and its top-1 / top-2 logit margins are 0.02 to
    1.1. So even the 5-bit drift flips most argmaxes. The weight error is the quantizer's own: the
    import equals gguf-py's dequantization exactly.
  - **`convert`** of the Q4_0 file takes 79 s and reloads bit-identical; `gpt2-load` takes 28.5 s.
  - **The earlier gates still pass:** `make fidelity` (maxrel 1.049e-6), and `gpt2`, `gpt2-gguf`
    and `gpt2-cross` on the F32 files.

### Docs

- **The roadmap is reprised after 1.5.1.**
  - **Why:** every dependency is at its latest tag, and rupantara's 0.7.x, which the old 1.6.x line
    waited on, has not started.
  - **New order:** quantized GGUF payloads move up to **1.6.x**, the next line, since nothing upstream
    blocks it. What remains of the rupantara line becomes **1.7.x**. The llama architecture stays
    **1.8.x**.
  - **The 1.6.x plan is concrete:**
    - 1.6.0 takes the legacy block types (Q8_0, Q4_0, Q4_1, Q5_0, Q5_1), dequantized to match ggml's
      own f32 dequantization exactly, then the K-quants follow;
    - gguf-py quantizes all five legacy types for the fixtures and dequantizes every type as the
      oracle (checked 2026-11-09);
    - Q8_0 can convert losslessly as tula `INT8` plus a per-block scale sidecar, while 4-bit data waits
      for tula 1.8's int4.
- **Text in, text out is gated on akshara.** The roadmap said to wire akshara's GPT-2 BPE, but akshara
  1.3.1 learns its own BPE from a corpus and can't load GPT-2's pretrained vocabulary. The ask is
  recorded.
- **The asks anukulana still owes other repos are listed** in the roadmap's Gates. None is filed yet:
  sigil's SHA-512 speed, the `f64_exp` cost, akshara's pretrained vocabulary, rupantara's helper count
  (29, not 22) and tula's per-block int8 scale.
- **`state.md`:** the akshara line and the Next section follow the new order.

## [1.5.1] - 2026-11-09

Onto rupantara 0.6.1: the run-length repack is gone (the roadmap's 1.6.x item). One import at the
file's full context now serves every run length through rupantara's variable-length forward. Every
existing call keeps its behaviour, and every result is bit-identical.

**Cut as a patch by the maintainer's call.** It also adds `anuk_decode_check_n` and the `T_run = 0`
mode, and STABILITY.md files additions under minors. Both are additive: no frozen signature, gate or
exit code changed.

### Added

- **`T_run = 0` keeps the file's own context** in all three importers: `anuk_gpt2_import`,
  `anuk_ggpt2_import` (and `anuk_ggpt2_infer_cfg`) and `anuk_tula_import`.
  - **The context comes from the file:** `wpe`'s rows, `position_embd`'s rows, or the converted
    file's `cfg`.
  - **One import, every run length.** It serves every `n` up to that context through
    `ru_model_fwd_n(_s)`.
  - **Bits:** at each `n` the rows are bit-identical to a `T_run = n` import run by `ru_model_fwd`,
    the 1.5.0 path.
  - **Additive:** `T_run = 0` was refused before (STABILITY.md: additive minors).
  - **Why it mattered:** through 1.5.0 the context was always overridden to `T_run`, so the pack,
    about 1 GB for GPT-2 small, was redone for every run length.
- **`anuk_decode_check_n(cfg, params, tokens, n, Lb)`.** The batch-versus-decode check over the
  first `n` positions (`1 <= n <= T`), with the batch on `ru_model_fwd_n_s`. It returns
  `RU_ERR_POS` for `n > T` and `RU_ERR_ARG` for `n < 1`. `anuk_decode_check` is now its `n = T`
  case.

### Changed

- **`[deps.rupantara]` `0.5.3` → `0.6.1`.**
  - 0.6.0 adds the variable-length forward and drops the attention-probability scratch from the
    model forward; 0.6.1 adds `ru_gelu_fwd_t`.
  - No output anukulana computes changes.
  - The fetched bundle is byte-identical to rupantara's `dist/rupantara.cyr` at the tag.
  - `cyrius.lock` was re-pinned. It kept 0.5.3's commit, fail-closed, until it was deleted.
- **The real-model commands import once at the full context:** `gpt2`, `gpt2-gguf`, `gpt2-load`,
  `gpt2-cross`, the `convert` self-check and `gpt2-oracle`.
  - **The runs are unchanged:** the `gpt2*` checks run their 8 positions through
    `anuk_decode_check_n`, and the oracle runs the fixture's `T` through `ru_model_fwd_n`.
  - **The two bit-identity gates now compare every position row.** `gpt2-cross` (safetensors ==
    GGUF) and `convert` (reload == direct import) cover all 1,024 position rows, where they
    compared 8.
  - **The run line names the context:** `T_run=8 (context 1024)`.

### Tests

- **`tests/tcyr/convert.tcyr`: `test_full_context`.**
  - All three doors at `T_run = 0` return the file's context and bit-identical params.
  - At every `n` from 1 to `T`, `ru_model_fwd_n` on the one full-context import equals the
    per-length repack's `ru_model_fwd`.
  - `anuk_decode_check_n` passes at `n = 3`, and returns `RU_ERR_POS` / `RU_ERR_ARG` out of range.
- **The old "`T_run` 0 is rejected" case now checks that a negative `T_run` is rejected.**
- **Totals:** 297 assertions in 10 suites. fmt, lint (0 warnings), vet and doc are clean.
- **Real-checkpoint gates, run on the staged GPT-2** (`~/models/gpt2`, safetensors and GGUF) on
  rupantara 0.6.1. All nine commands pass:
  - **`gpt2-oracle`** (`make fidelity`): argmax exact at all 48 positions. The worst last-row
    maxrel is **1.049e-6**, the 1.3.0 figure exactly, so the forward's numbers did not move.
  - **`gpt2` / `gpt2-gguf`:** `T_run=8 (context 1024)`, batch == decode with 0 differing logits.
  - **`gpt2-cross`:** all **124,439,808** full-context params bit-identical (safetensors == GGUF),
    and 0 differing logits.
  - **`convert`** (78 s) and **`gpt2-load`** (27 s): the reload is bit-identical to the direct
    import over every position row, and batch == decode.
  - **`gpt2-lora` / `gpt2-qlora`:** each adapts to 8/8 with the base frozen.
  - **`gpt2-tula`:** the checkpoint + adapter round-trip is bit-identical and signed, task 8/8.

## [1.5.0] - 2026-11-09

The roadmap's 1.5.x line: `convert`, a foreign GPT-2 as a signed tula file at its source precision, and
the loader that runs from it (tula ADR 0005: "the Type-3 import path (anukulana) needs to keep the
source precision"). Toolchain and dependencies are unchanged (cyrius 6.7.18; sigil 3.13.15, tula 1.6.1,
rosnet 1.4.1, rupantara 0.5.3).

### Added

- **`convert <model.{safetensors,gguf}> <out.tula> [--sk <operator.sk>]`** (`src/convert.cyr`,
  `anuk_convert_safetensors` / `anuk_convert_gguf`). It writes HF GPT-2's tensor set under its HF names
  and shapes, each in its source dtype: safetensors payloads are copied byte for byte, and GGUF's
  `[out, in]` weights are transposed back element by element. The file also holds the full context, a
  `"cfg"` tensor and metadata (`anukulana.kind = model`, `.layout = hf-gpt2`, `.config`, `.source.*`,
  and `hf.config` from the `config.json` beside the source). It then **reloads its own output and
  requires the packed params bit-identical to a direct import**. Safetensors heads come from
  `config.json`'s `n_head` when present (`anuk_hf_n_head`), else 12. Without `--sk` the file is signed
  with the demo key (integrity, not authorship), as in `gpt2-tula`.
- **`gpt2-load <model.tula> [--pk <key file>]`** and `anuk_tula_import(path, pk, T_run, cfg)`: run from
  a converted file. It is strictly validated, its signature verified, its kind and layout checked, and
  `T_run` must be within the file's context.

### Changed

- **The GPT-2 pack reads through a tensor source** (`GSRC_ST` / `GSRC_TULA`, `anuk_tula_read_f64_range`
  in `src/gpt2.cyr`). The safetensors door and the converted-tula door share every shape check and
  widener, which is what makes a converted file load bit-identical. `anuk_gpt2_pack` keeps its
  signature, and its output is unchanged (the round-trip suites are still bit-identical).
- The demo signing key is one shared helper (`anuk_demo_keypair`), used by `gpt2-tula` and `convert`.
- `realweights.yml` also runs `convert` (safetensors door) and `gpt2-load`.
- **`anukulana_version()` `10400` → `10500`.** Files written by this release record
  `anukulana.version = 1.5.0`.

- **Roadmap:** the 1.3.x follow-through section is removed, now that GitHub has confirmed it:
  `realweights.yml` ran green, and the 1.4.0 release passed its CI gate, which includes the `bounds` and
  native `aarch64` (`ubuntu-26.04-arm`) jobs. Whether to schedule `realweights.yml` moves to the 1.x.x list.
  tula's two cross-repo asks are marked met. `state.md`'s Next section is updated to match.

### Verified

- **On the real checkpoint, both doors:** `convert` from the safetensors file and from the GGUF file each
  reload **bit-identical** to their direct import (123,659,520 params, 0 diffs), and the two converted
  files hold **byte-identical tensors** (all 148, 497,759,232 bytes). The 497.8 MB file records the
  source's SHA-256 (HF's `248dfc39…`), the full context (`T` = 1024) and `hf.config`. `gpt2-load` passes
  batch == decode with 0 diffs.
- **Timings:** `convert` about 86 s and `gpt2-load` about 29 s. Nearly all of it is Ed25519 over the
  ~500 MB file: sigil's SHA-512 runs at 18.4 MB/s here (64 MB in 3.49 s), so signing costs about 54 s
  (two passes) and verifying about 27 s, on every load. That is sigil's to cut. A digest-pinned load
  that skips it would change the trust model, so it is left as the maintainer's call (roadmap, 1.x.x).
- New suite `tests/tcyr/convert.tcyr` (29): each door's reload bit-identical, the doors' files
  byte-identical, source dtype kept, the metadata, provenance digest and `hf.config`, `n_head` from
  `config.json`, byte-identical re-converts, and rejections (wrong key, unsigned, an NF4 checkpoint,
  `T_run` past the context or 0, a misshapen tensor, a missing or misshapen source). Mutants that skip
  the GGUF transpose or mislabel F32 as F64 are both caught. Suite **257 → 286**; lint, fmt, vet and
  `doc --check` clean.

## [1.4.0] - 2026-11-09

The roadmap's 1.4.x line: anukulana writes and reads tula files with the calls tula 1.2–1.6 added for
consumers. Every existing tensor and loader contract is unchanged. Toolchain and dependencies are
unchanged (cyrius 6.7.18; sigil 3.13.15, tula 1.6.1, rosnet 1.4.1, rupantara 0.5.3).

### Added

- **Signed file metadata** (tula 1.6.0, ADR 0008) on every checkpoint and adapter: `anukulana.kind`,
  `.version`, and for a checkpoint `.layout`, `.config` (JSON) and `.nf4`, or for an adapter `.adapter`.
  The values come from the inputs only (no timestamps), so the same inputs give byte-identical files,
  which a test holds.
- **Provenance:** `anuk_nf4_save_src(…, src_path)` records the model file it was imported from, and
  `anuk_adapter_save_src(…, base_path)` the checkpoint the adapter was trained over, as
  `anukulana.{source,base}.{name,bytes,format,sha256}`. The SHA-256 is sigil's (about 1.7 s for the 548 MB
  GPT-2 checkpoint). `gpt2-tula` uses both: on the real checkpoint the recorded source digest is HF's
  published sha256 (`248dfc39…`), and the adapter's base digest equals `sha256sum` of the checkpoint.
- **`inspect --pk <key file>`** verifies the signature: a 32-byte public key, or a 64-byte seed‖pk key
  whose halves agree. A bad signature **or an unsigned file** exits 1, and an unknown option exits 2.
  Through 1.3.0 `inspect` said "pass a pubkey to verify" and had no way to take one. New
  `anuk_inspect_pk`, `anuk_pk_load` and `anuk_print_meta`.
- `inspect` prints the metadata table, and no longer lists tula's own tables (`__tula.meta__`,
  `__tula.names__`) as tensors. They are recognized through tula, so an ordinary tensor with one of those
  names still lists.

### Changed

- **Saves use tula's checked adds** (`tula_builder_add_checked`): a bad shape or an over-long name fails
  instead of being truncated. Every add's return is now checked; through 1.3.0 none was, so a failed add
  would have saved a file missing a tensor. Saved files are strictly valid, which a test holds.
- **Saves stream through tula's signed writer** (`tula_builder_write_file_signed`). It is crash-safe (the
  file is built nameless and renamed into place), has no 2 GiB cap and keeps no in-memory copy of the
  file. An unwritable path returns -1.
- **Loaders look tensors up by full name** (`tula_find_name`), and require a signature through
  `tula_verify_required`, as strictly as before.
- **`inspect` reads files of any size**, into a private mapping sized from the header
  (`tula_read_file_into`) instead of the heap with its 2 GiB one-allocation cap. Checked once on a 2.2 GB
  file, which `tula_read_file` refuses.
- **`anukulana_version()` `10300` → `10400`.** Files written by this release record
  `anukulana.version = 1.4.0`.

### Verified

- Suite **219 → 257** (`nf4_store` 38 → 63: metadata, provenance digests against independent hashes,
  format sniffing, strict validity, byte-identical saves, a failing write and a missing source;
  `tula_io` 17 → 30: key-file loading, `--pk` with the right key, a wrong key and an unsigned file). Lint,
  fmt, vet and `doc --check` clean.
- `gpt2-tula` on the real checkpoint: PASS, checkpoint and adapter bit-identical, 8/8; 55.6 s (50.1 s at
  1.3.0, most of the difference the two SHA-256 passes).

## [1.3.0] - 2026-11-09

The real-checkpoint gates re-proven at the current pin (none had run since 1.1.3), a real-weights CI
workflow, bounds-checked and aarch64 CI jobs, and the 1.2.2 helpers settled. No change to any output.

### Verified

- **All seven real-checkpoint commands pass** on HF GPT-2 small, now pinned to revision `607a30d7` and
  sha256 `248dfc39…` (`~/models/gpt2/model.safetensors`; the GGUF made by `tests/oracle/gen_gguf.py` in a
  disposable venv), at cyrius 6.7.18 with sigil 3.13.15, tula 1.6.1, rosnet 1.4.1 and rupantara 0.5.3:
  - `gpt2-oracle` (`make fidelity`): argmax exact at all 48 positions, worst last-row maxrel **1.049e-6**
    (1.0: 1.05e-6). cyrius 6.6.13's GELU `tanh` change (up to 2 ulp) didn't move the gate.
  - `gpt2` and `gpt2-gguf`: batch == KV-cache decode, 0 logit diffs, 0 NaN in 123,659,520 params.
  - `gpt2-cross`: **bit-identical** through both doors (123,659,520 params, 402,056 logits, 0 diffs) —
    the first real-weights check of 1.2.2's rewritten import paths.
  - `gpt2-lora` and `gpt2-qlora`: 8/8 after 800 steps, base / NF4 codes bit-frozen.
  - `gpt2-tula`: the 63.8 MB signed NF4 checkpoint and the 3.3 MB adapter round-trip bit-identical, 8/8.
- **1.2.2's import speedup, measured on real weights** (same box, against the unmodified 1.2.1 code):
  `anuk_gpt2_import` 1.72 → **0.75 s** (2.3×), `anuk_ggpt2_import` 1.77 → **1.05 s** (1.7×). 1.2.2 could
  only project this from synthetic benches (2.40×, 1.78×).
- **`docs/benchmarks.md` re-captured** (same Ryzen 7 5800H as the 1.0 capture): `gpt2` 3.9 → 2.19 s,
  `gpt2-oracle` 7.2 → 4.20 s, `gpt2-qlora` 53.5 → 35.2 s, `gpt2-tula` 79.5 → 50.1 s, and `gpt2-gguf` /
  `gpt2-cross` 2.47 / 3.24 s (first capture). NF4 quantization of the full model fell from about 25 s to
  about 4.7 s (tula 1.6.1's codec).
- **`gpt2-lora` is slower, 13.3 → 26.6 s, and not from 1.2.2's refactor:** the unmodified 1.2.1 code takes
  27.3 s on the same box. A per-step profile puts each of the 800 training steps at about 30 ms:
  rupantara's `ru_softmax_fwd` over 402k logits 10.0 ms (ganita's `f64_exp`, about 14 ns each) and
  `lora_adam` on B 9.1 ms lead. The 1.0 note "800 Adam steps cost ~2 s" was wrong by its own table (about
  9 s), so per step this is about 2.6× slower than 1.0, not 12×. Tracked in the roadmap (1.x.x).

### Added

- **`.github/workflows/realweights.yml`** — tula's cross-repo ask: the real checkpoint, fetched at its
  pinned revision, sha256-checked and cached, through `make fidelity`, `gpt2`, `gpt2-lora`, `gpt2-qlora` and
  `gpt2-tula` (which makes `gpt2-tula` tula's real-weights gate). Manual trigger only: the first run
  downloads 548 MB, so the schedule is the maintainer's call (the workflow says how to add one). The two
  GGUF commands stay local, because their file comes from a Python converter and Python is never a build,
  run or test dependency.
- **CI jobs `bounds` (every suite under `cyrius test --bounds`) and `aarch64`** (a native
  `ubuntu-26.04-arm` runner building, running and testing, as tula does). Both were run by hand for 1.2.2.
  `release.yml` calls `ci.yml`, so releases now gate on them too. `actions/cache` is SHA-pinned (v4.3.0
  `0057852b`).

### Changed

- **The 1.2.2 additions are settled.** Frozen in `docs/api.md`: `st_read_f64_range`, `st_entry_nbytes`,
  `ST_MAX_ELEMS`, `gg_read_f64_range`, `GG_MAX_ELEMS`, `anuk_decode_check`, `anuk_argmax_matches`. Made
  internal (renamed with a `_`): the demos' fixed token pattern (`_anuk_demo_tokens` / `_targets`) and their
  shared head adapter (`_anuk_head_adapter_*`), which carries the demo knobs `docs/api.md` already keeps out
  of freeze. `STABILITY.md` now lists `gg_*` (frozen since 1.1.0), the caps, and 1.2.2's exit codes.
- **`docs/development/roadmap.md` reorganized.** The shipped milestones (M0–M6, the v1.0 criteria, GGUF,
  `--sk`, the applied cyrius 6.7.6 note) are gone from it; they live in this CHANGELOG, `state.md` and the
  audits. The remaining work is grouped by what gates it: 1.3.x (re-prove on real weights, freeze the
  1.2.2 helpers), 1.4.x (the tula 1.2–1.6 surface), 1.5.x (`convert` at source precision), 1.6.x
  (rupantara 0.6–0.7, gated), 1.7.x (quantized GGUF payloads), 1.8.x (the llama architecture, gated on
  rupantara), a 1.x.x later list and a 2.0.0 backlog of the four changes 1.x can't carry. The standing
  decisions (the head-adapter scope, attn11's backward boundary, NF4 vs tentib) and the discipline rules
  are kept.
- Comments in `src/lora.cyr`, `src/lora_demo.cyr` and `src/oracle.cyr`, the README and `state.md` no
  longer point at the removed roadmap sections.
- **`anukulana_version()` `10202` → `10300`.**

## [1.2.2] - 2026-11-09

The P(-1) hardening, optimization and repair sweep, recorded in
[`docs/audit/2026-11-09-audit.md`](docs/audit/2026-11-09-audit.md). Two HIGH and six MEDIUM defects, all
reproduced on 1.2.1 first, and the fixes are each pinned by a test. For valid input every output is
bit-identical to 1.2.1. The import hot paths are 1.4–2.4× faster. Toolchain and dependencies are unchanged
(cyrius 6.7.18; sigil 3.13.15, tula 1.6.1, rosnet 1.4.1, rupantara 0.5.3).

### Security

- **HIGH — a safetensors tensor's shape was never compared with its payload.** `shape [1e8]` over 4 payload
  bytes was accepted, and reading it ran 400 MB past the buffer (SIGSEGV); the GPT-2 importer reached it.
  `st_open` now requires integer, non-negative dims whose product can't wrap, and a payload of exactly
  shape × element size for every fixed-width dtype.
- **HIGH — a GGUF weight with too many output rows overflowed a heap scratch.** `attn_qkv.weight` with
  F + 4096 rows wrote 256 KB past the F·C scratch (SIGSEGV). Every GGUF weight must now have exactly its
  expected shape, and the scratch is gone.
- **MEDIUM — GGUF:** dims whose product wraps past 2^64 (`[4,27905,429509837,384773]` → 4 elements) are
  rejected. u16/i16 KVs are no longer read with a 4-byte load (2 bytes past a value ending the buffer; it
  crashed at an unmapped page, and `gg_open` reads `general.alignment` this way). i8/i16/i32 are
  sign-extended.
- **MEDIUM — signed checkpoints and adapters** are read only after tula's strict validator passes and every
  tensor has exactly its layout's dtype and shape. Through 1.2.1 a signed file with a 1-element `lora.meta`,
  an INT8 `lora.A` or a short `base.nf4.scale.sup` was read past its payload.
- **MEDIUM — both GPT-2 mappings check exact shapes**, not element counts: a transposed `c_attn.weight`, a
  `wpe` with the wrong row width and a GGUF `attn_qkv` with 4C rows were imported silently.
- **MEDIUM — `anuk_sk_load`** requires exactly 64 bytes whose public-key half is derived from the seed. A
  longer file, or one with mismatched halves, was accepted and then signed with a key no verifier accepts.
- `SECURITY.md`'s threat model is updated for all of the above.

### Fixed

- **The CLI's decode no longer grows the heap per token.** `gpt2` and `gpt2-gguf` now share
  `anuk_decode_check`, which runs on rupantara's allocation-free `ru_model_fwd_s` / `ru_model_fwd_row_s`
  over one scratch block and returns rupantara's error code (through 1.2.1 every code was ignored). This
  is the cross-repo item rupantara's 2026-11-09 audit filed against anukulana.
- **Oracle:** a fixture `V` whose `V * 8` wrapped passed the overrun check; a NaN in the reference logits was
  skipped instead of failing the gate; a rejected forward is no longer scored.
- **`inspect`** names tula 1.3.0's F32/F16/BF16 dtypes (they printed `?`) and prints long names in full
  (they printed as their 47-byte key). Integers print correctly for INT64_MIN, in one write.
- **CLI:** errors go to stderr; an unknown command or `gpt2-tula` option exits 2 (an unknown command exited
  0); `gpt2-cross` compares all 8 config fields; `sys_write` / `sys_exit` replace literal x86 syscall numbers.
- **Leaks and slips:** rejected files are unmapped; `anuk_nf4_load` releases its mapping; `anuk_nf4_save`
  unmaps its buffers, checks its cfg and stores `attn_bias` (the 8th cfg slot was labelled "tie" and
  hard-coded); the QLoRA codes checksum covers the last byte for odd np; 8 unchecked `mmap_anon` results
  checked; `gpt2-tula` compares all 8 cfg fields after the round trip; `st_entry_dim` / `gg_entry_dim` return
  0 past ndim.
- **Docs:** the ganita `f64_tanh` issue is closed (fixed upstream long ago; the status was never updated, and
  `gpt2`'s NaN message still blamed it). README, `state.md` and `docs/api.md` drift corrected.

### Changed

- **Import hot paths, bit-identical** (median of 3, same host, `tests/anukulana.bcyr`): `st_read_f64` F32
  12.86 → 5.60 ms per 1M (2.30×), F16 1.36×, `gg_read_f64` F32 1.49×; `anuk_gpt2_pack` 2.40× and
  `anuk_ggpt2_pack` 1.78× on a 1.06M-param GPT-2. One `load32` per f32, bulk widen loops with an inline
  normal-number path, the fused QKV split straight into place, `wpe` read to T rows only, and GGUF transposes
  that widen each element once. Synthetic models: the real-checkpoint gain is projected, not measured.
- **Refactor:** one head adapter (`anuk_head_adapter_*`) replaces three copies of the demos' adapter buffers
  and 800-step Adam loop, held bit-identical to the 1.2.1 loop by a test; shared demo token/target/argmax
  helpers; one batch-vs-decode runner. `tests/common.cyr` holds the test writers.
- **CI and release:** actions pinned by SHA (checkout v4.4.0, upload-artifact v4.6.2, download-artifact
  v4.3.0, action-gh-release v2.6.2); `contents: read` by default, `write` only on the publish job;
  `persist-credentials: false`. New CI steps: `cyrius doc --check`, the benchmarks, and running the binary.
  Makefile gains `bench` and `doc`; lint and fmt cover the new test files.
- New out-of-freeze helpers (frozen at the next minor): `st_read_f64_range`, `st_entry_nbytes`,
  `gg_read_f64_range`, `anuk_decode_check`, `anuk_demo_tokens` / `_targets`, `anuk_argmax_matches`,
  `anuk_head_adapter_*`.
- **`anukulana_version()` `10201` → `10202`.**

### Verified

- Suite **139 → 219** assertions across 9 files, green plain, under `cyrius test --bounds`, and under
  qemu-aarch64 (`--aarch64`, a first for this repo). Lint (also `--strict --strict-deferrals`), fmt, vet and
  deny are clean; `cyrius doc --check` reports 0 undocumented (was 28); `cyrius deps --locked` is clean.
- **Mutation testing:** 15 mutants, each reverting one fix, all killed. The upgraded fuzz harness (images
  against an unmapped guard page, reads on every accepted tensor, a header-digit round) kills the 1.2.1 code.
- **Not run: `make fidelity` or the checkpoint demos** — still no GPT-2 checkpoint on the verification host.
  The import changes are held bit-identical by the round-trip, widener-equivalence and refactor tests, but
  the HF-logit gate hasn't been re-run since 1.1.3.

## [1.2.1] - 2026-11-09

Moves anukulana to cyrius 6.7.18 and every dependency to its latest release. It also adopts
rupantara's new config check at the three places a model config is built from file contents,
which closes a hostile-input crash present through 1.2.0.

### Changed

- **Toolchain `6.7.9` → `6.7.18`** (through 6.7.10–6.7.17). rupantara 0.5.1 sums up the
  6.7.10–6.7.18 behaviour changes: almost all are new compile-time refusals (generics, struct
  and pointer shapes, enums), plus runtime changes in net, TLS, thread-local slots and pam.
  anukulana builds with no warning, uses none of net, TLS or pam itself, and lint stays at 0
  warnings under 6.7.11's and 6.7.12's new rules.
- **Dependencies moved to their latest tags** (checked against GitHub on 2026-11-09). rosnet
  1.4.1 and rupantara 0.5.3 are newer than the sibling checkouts on the verification host.
  - `sigil` stays at `3.13.15`. It is still sigil's latest tag, and now also the copy cyrius 6.7.18
    bundles, so 1.2.0's `./lib/ shadows … sigil` build warning is gone.
  - `tula` `1.1.0` → `1.6.1`: five additive minors (1.2.0 checked builders and error codes, 1.3.0
    long names and F32/F16/BF16, 1.4.0 big files, 1.5.0 lookup at scale, 1.6.0 signed file
    metadata) and two patches (1.1.2's hardening pass, 1.6.1). There is no format change. Every
    tula function anukulana calls keeps its signature, and tula reports their outputs unchanged.
  - `rosnet` `1.2.0` → `1.4.1`. No API change, and every CPU result is byte-identical per rosnet's
    15,302-line golden dump. 1.2.2 rewrote `linear_fwd` (about 2.7× faster at 64×768×768) and kept
    each output's rounding sequence. rupantara 0.5.1 checked that independently against its
    forward. 1.2.2 also makes `t_alloc(0)` return an empty tensor (it used to exit), and makes a
    negative or wrapping size exit with "invalid size". anukulana sizes its tensors from a checked
    config, so neither case is reached. tyche comes in transitively at `1.2.2` (was `1.2.0`), with
    the same bits for every state its API can reach.
  - `rupantara` `0.5.0` → `0.5.3`. No API change, and output is bit-identical for valid input.
    0.5.2 makes the model entries and the sizing functions validate the config (see Fixed). The
    private layout helpers anukulana calls (`_bq`, `_cfg_C`, `_ru_o_Wq`, …) are byte-identical to
    0.5.0's.
- **bayan in the 6.7.18 snapshot is `1.11.1`** (was `1.5.13`). Of the 18 `bayan_json_v_*`
  functions anukulana's source and tests call, only `_is_obj` and `_is_arr` changed signature:
  they now return `bool`. The existing `== 0` comparisons compile unchanged.
- **DCE binary 454,448 → 814,120 B, all of it data.** bayan 1.9.0 (folded into cyrius 6.7.13)
  requires `lib/unicode/`, about 300 KB of string tables, and DCE drops functions but not global
  initializers. anukulana calls bayan directly for the safetensors header, so it pays this
  whatever sigil does. tula 1.1.1 recorded the same jump.
- **`anukulana_version()` `10200` → `10201`.** The `smoke.tcyr` assertion moves with it.

### Fixed

- **A model config built from a file is checked before anything is sized from it.** rupantara
  0.5.2 added the public `ru_cfg_check`, and made `ru_params_count` / `ru_decode_kv_count` return
  `RU_ERR_CFG` (-1) for a config it rejects. Four places now call it right after `ru_cfg_init` and
  reject on failure: `anuk_ggpt2_infer_cfg`, `anuk_gpt2_infer_cfg`, `anuk_gpt2_import` (after it
  applies `T_run`) and `anuk_nf4_load`.
  - Through 1.2.0 nothing checked. A GGUF with `gpt2.attention.head_count = 0`, or a correctly
    signed NF4 checkpoint whose `cfg` tensor has `nh = 0`, divided by zero inside
    `ru_params_count`. Reproduced: the NF4 load, run under 1.2.0's deps, was killed by SIGFPE.
  - A safetensors `C` that isn't a multiple of 12 (`nh` is fixed at 12 on that path) used to run
    with a layout rupantara says leaves concat columns unwritten. It is rejected now too.
  - rupantara 0.5.3 alone already turns these into rejects (its -1 makes `mmap_anon` fail, or the
    stored-`np` check mismatch). The guard makes the rejection explicit, happens before any sizing
    and names the fault (`nf4-load: bad cfg`).
  - `SECURITY.md`'s threat model gains this as item 6.

### Added

- **10 assertions (suite 129 → 139).** `gguf.tcyr` 38 → 43: `head_count` patched to 0 and then to
  3 in an exported GGUF. `gpt2.tcyr` 10 → 12: `nh = 3` and `nh = 0` against `C = 4`.
  `nf4_store.tcyr` 21 → 24: a correctly signed checkpoint with `nh = 0` and well-formed base
  tensors, so the load reaches the sizing path.

### Verified

- **In-tree, git-first.** On a fresh `lib/` and `cyrius.lock`, `cyrius deps` commit-pinned all
  five deps: sigil `3c47656`, tula `09d469b`, rosnet `af2bb1a`, rupantara `83b6e74`, tyche
  `cdb74e2`. Every vendored `lib/<dep>.cyr` header was confirmed at its new version.
  `cyrius deps --verify` reports 69 verified and 0 failed, and `cyrius deps --locked` is clean.
- Suite **139/139** across 9 files. The build prints no warnings, lint has 0 `warn ` lines, fmt
  and vet are clean, and the DCE binary builds and runs (`version` prints `10201`).
- **The new tests catch a missing guard.** With the four `ru_cfg_check` lines removed, `gpt2.tcyr`
  and `gguf.tcyr` each fail 2 assertions. `nf4_store.tcyr` still passes, because rupantara 0.5.3's
  -1 rejects the load at the `np` check (`nf4-load: np/cfg mismatch`). The same guard-free load
  under 1.2.0's deps dies of SIGFPE.
- **Not run: `make fidelity` or the checkpoint demos.** The GPT-2 checkpoint is still not staged
  on the verification host. rosnet and rupantara report bit-identical CPU results, but the
  HF-logit gate has not been re-run since 1.1.3.

## [1.2.0] - 2026-11-09

Moves anukulana onto the cyrius 6.7 series and git-first dependency resolution. No behavior or API
change. The minor bump marks the toolchain line, as tula 1.1.0, rosnet 1.2.0 and rupantara 0.5.0 did.

### Changed

- **Toolchain `6.6.20` → `6.7.9`** (through 6.7.0–6.7.8). `src/` needed no change. Upstream changes
  checked against anukulana's `src/` and `tests/`:
  - **6.7.0–6.7.8** reserve `trait`, `const`, `true`, `false`, `do` and `dyn`. anukulana uses none of
    them outside comments and strings.
  - **6.7.3** makes `!` a real operator. Before that a lone `!x` compiled as `x`. anukulana has no `!`
    outside `!=`.
  - **6.7.9** makes unary `-` and `~` on a constant bind tighter, and **6.7.8–6.7.9** change how typed
    `*T` pointers step and dereference. anukulana has neither: its buffers are untyped addresses read
    with `load64` / `load32` / `store64`.
  - **6.7.6** rounds every write into an `f32`. anukulana has no `f32` variables. f32, f16 and bf16
    payloads are widened to f64 at the bit level (`_st_f32_to_f64` over a `load32`).
  - **6.7.6** folds `cyrius tests` into `cyrius test`. The Makefile and CI already run
    `cyrius test <file>` once per suite.
- **Dependencies moved to the releases built against 6.7.9.** None of them changes its source or API,
  and their stdlib sidecars are identical to the 6.6.20 set, so `[deps].stdlib` doesn't move.
  - `sigil` `3.13.10` → `3.13.15`. It pins 6.7.9 and is the sigil tula 1.1.0 pins. 3.13.11–3.13.15
    are additive-only for API, and the `ed25519_*` calls tula and `nf4_store` make are unchanged.
    The 6.7.9 toolchain bundles an older copy (3.13.11); see Notes.
  - `tula` `1.0.3` → `1.1.0`. The public surface and on-disk format v1 are exactly 1.0.3's.
  - `rosnet` `1.1.3` → `1.2.0`. rosnet's `src/` is unchanged, and it reports byte-identical f64
    results for every CPU op, `linear_fwd` / `linear_bwd` included. tyche comes in transitively at
    `1.2.0` (was `1.1.1`), with its source and stream unchanged.
  - `rupantara` `0.4.4` → `0.5.0`. The forward and API are unchanged. It pins rosnet `1.2.0` too, so
    the graph still resolves a single rosnet.
- **Git first.** Every build resolves the four dep tags, a dev box's included. The `path = "../x"`
  lines are now dev overrides, read only in local mode (`CYRIUS_LOCAL=1`, `CYRIUS_LOCAL=<dep,dep>`
  or `--local`). The "⚠ `path` SHADOWS `tag`" comment in `cyrius.cyml` is replaced with a git-first
  note, and the roadmap's 6.7.6 to-do is marked applied. Its `cyrius deps --locked` item doesn't
  apply: CI has no lock guard or path-stripping step, and `cyrius.lock` stays gitignored.
- **DCE binary 715,728 → 454,448 B.** sigil 3.13.12 shrank a 256 KiB static buffer to 4 KB, so the
  `array local … gets STATIC storage` and `large static data` build warnings are gone.
- **`anukulana_version()` `10104` → `10200`.** The `smoke.tcyr` assertion moves with it.

### Fixed

- **The in-tree build compiles again.** At 1.1.4 the `path` overrides pulled the 6.7.x sibling
  checkouts, which do not compile on 6.6.20. Under git first, `make build` and `make test` in the
  tree compile the tags CI compiles.

### Notes

- Builds print `./lib/ shadows version-pinned …/versions/6.7.9/lib — … sigil 3.13.15 (pinned:
  3.13.11)`. The 6.7.9 toolchain ships its own sigil from before 3.13.12. `lib/` holds the declared
  `[deps.sigil]` tag, which is what CI builds, so the `cyrius lib sync --full` the warning suggests
  isn't needed. `CYRIUS_NO_WARN_SHADOW_LIB=1` silences it.

### Verified

- **In-tree, default (git-first) mode.** On a fresh `lib/` and `cyrius.lock`, `cyrius deps` printed
  the `hint:` naming the four unused checkouts and commit-pinned all five deps: sigil `3c47656`,
  tula `3cded05`, rosnet `f065c58`, rupantara `2467829`, tyche `2c393fe`. Every vendored
  `lib/<dep>.cyr` header was confirmed at its new version. `cyrius deps --verify` reports 61
  verified and 0 failed, and `cyrius deps --locked` is clean.
- Suite **129/129** across 9 files, the same as 1.1.4. Lint has 0 `warn ` lines, fmt and vet are
  clean, and the DCE binary builds and runs.
- **Local mode.** `CYRIUS_LOCAL=1` built all four overrides from `build/local-deps/`, each reported
  against the tag CI builds. `lib/` and `cyrius.lock` were byte-identical afterwards.
- **Not run: `make fidelity` or the checkpoint demos.** The GPT-2 checkpoint is still not staged on
  the verification host, so the HF-logit gate has not been re-run at this pin or at 1.1.4's.

## [1.1.4] - 2026-11-09

A toolchain and dependency realign to the cyrius 6.6.20 set. No behavior change.

### Changed

- **Toolchain `6.6.2` → `6.6.20`.**
- **Dependencies moved to the releases built against 6.6.20.** 1.1.3 moved the toolchain but
  left all four dep tags where 1.1.2 set them.
  - `sigil` `3.12.16` → `3.13.10`. This is the sigil bundled in cyrius 6.6.20, and the last
    sigil tag pinned within 6.6.x (it pins 6.6.18; 3.13.11 moves to 6.7.5). It is also the one
    tula 1.0.3 pins.
  - `tula` `1.0.1` → `1.0.3`.
  - `rosnet` `1.1.1` → `1.1.3`. tyche comes in transitively at `1.1.1` (was `1.0.1`). Its
    `rng_normal` moves 0.011% of x86_64 draws by 1–3 ulp, and `t_randn` inherits that. The
    suite never draws: `lora_init` (the only `t_randn` caller) is reached only from the
    `gpt2-lora` / `gpt2-qlora` / `gpt2-tula` demos, whose seeded A-init can move by those ulps.
  - `rupantara` `0.4.2` → `0.4.4`. It pins rosnet `1.1.3` too, so the graph resolves a single
    rosnet.
- **`[deps].stdlib` gains `sys`.** sigil 3.13.10's `dist/sigil.deps` lists it, and tula 1.0.3
  added the same leaf. tula 1.0.3 no longer ships `dist/tula.deps`, so the manifest comment now
  points at tula's `[deps].stdlib` plus sigil's sidecar instead.
- **`src/safetensors.cyr`: `bayan_json_v_obj_get` → `bayan_json_v_obj_get_by_cstr`** (3 call
  sites: `dtype`, `shape`, `data_offsets`). bayan 1.5.10 deprecated the old name, and 6.6.20
  bundles bayan 1.5.12, so every build warned at all three sites. The old name only forwards to
  `_by_cstr`, so the lookup and its answers are the same.
- **`anukulana_version()` `10103` → `10104`.** The `smoke.tcyr` assertion moves with it.

### Verified

- **Against the tagged graph, the one CI builds.** Under 6.6.20 a `path` still shadows its
  `tag` (git-first only arrives in 6.7.6), and every `../` checkout runs ahead on a 6.7.x
  release. So the run used a copy of the tree with the four `path` lines dropped. `cyrius deps`
  commit-pinned all five deps: sigil `6d065da`, tula `ad2a39c`, rosnet `5aa4ad7`,
  rupantara `8a41767`, tyche `68bb5db`. Every vendored `lib/<dep>.cyr` header was confirmed at
  its new version.
- Suite **129/129** across 9 files, the same count as 1.1.3. Lint has 0 `warn ` lines, fmt and
  vet are clean, and the DCE binary (715,728 B) builds and runs. The only compiler warnings
  left come from inside sigil's bundle (a 256 KiB static array local) and the static-data size
  note.
- **Not run: `make fidelity` or the checkpoint demos.** The GPT-2 checkpoint was not staged on
  the verification host. rupantara 0.4.4 reports no forward change, and rosnet's CPU bundle
  changed only in whitespace between 1.1.1 and 1.1.3, but the HF-logit gate itself has not
  been re-run at this pin.

### Known

- **The in-tree build fails while the `path` overrides point at 6.7.x checkouts.** With
  `../tula` at 1.6.1 (pins 6.7.18), `cyrius build` stops at `lib/tula.cyr:445:10: expected '=',
  got '{'`. CI is unaffected because it resolves the tags. Local work needs the sibling
  checkouts at the 6.6.20-era tags, or the overrides dropped, until the pin reaches 6.7.6.

## [1.1.3] - 2026-09-11

### Changed

- **Toolchain `6.5.27` → `6.6.2`.** No source change; the value form needed none.
  Build, tests, and any bench/fuzz/distlib target the repo ships re-verified at the new pin.


## [1.1.2] — 2026-08-18

### Changed

- **Cyrius pin `6.3.31` -> `6.5.27`** (2026-08-17, ecosystem-wide ML/AI-arc realign ahead of
  the arc reopening). `cyrius lib sync --full` re-vendored the whole version-matched stdlib
  snapshot.
- **`src/safetensors.cyr`: `bayan_json_v_parse_str` -> `bayan_json_v_parse_buf`** (same
  `(buf, len)` signature; the header comment updated to match). The rename is deliberate
  upstream in bayan 1.3.0: while the cstr+len form held the `_str` name, Cyrius's
  `X(a, ...)` -> `X_str` overload dispatch silently rewrote every
  `bayan_json_v_parse(someStr)` in the ecosystem into a 1-arg call to a 2-arg function, which
  returned 0 for valid JSON. anukūlana's call site passes a raw `buf + 8`, so it was never hit
  by that bug — but the symbol it named is gone.

### Fixed

- **The suite was `0 passed / 9 failed` at the old pin — every file a compile error — and the
  bump plus the one rename above is what made it green (9/9, 129 assertions).** Two distinct
  stale-vendored-stdlib faults were stacked: `thread_local_alloc` (stdlib v6.4.65, already
  called by the vendored `sigil`) was missing outright, and once `lib sync --full` supplied it
  the newly-vendored bayan 1.4.1 exposed the `_str` -> `_buf` rename. Nothing else in
  anukūlana's source moved; the GPT-2 safetensors import path — which could not be built at
  all in this state — is compiling and green again.

### Changed

- **Dependency set brought current: `sigil` 3.9.9 -> 3.12.9, `tula` 1.0.0 -> 1.0.1,
  `rosnet` 0.2.0 -> 1.1.1, `rupantara` 0.4.0 -> 0.4.2.** All four were pinned behind releases that
  had already shipped, and all four are declared with a `path` override — so local dev and the
  129-assertion suite had been resolving the *working copies* while the declared tags went
  untested, and CI would have been the first thing to ever build the declared graph
  ([[reference_path_override_disables_the_tag_as_a_test]]). anukūlana sits last in the release
  order (it consumes tula, rosnet and rupantara), so this could only be done once those three were
  published. Verified each bump took rather than merely built — every vendored `lib/<dep>.cyr`
  header confirmed at the new version.

## [1.1.1] — 2026-07-05

**Operator-key signing (`--sk`) — ifran Lane 2 closes.** The persistence path
can now sign as a REAL operator instead of the ephemeral demo key, closing the
control-plane trust chain end-to-end.

### Added
- **`gpt2-tula … [--sk <operator.sk>]`** — optional flag: sign the NF4
  checkpoint + adapter with a 64 B seed||pk secret-key file (exactly ifran's
  `keys init` layout at `~/.ifran/operator.sk`); verification inside the
  round-trip uses the embedded public key (`sk+32`). Default (no flag) stays
  the ephemeral demo keypair — behavior unchanged.
- **`anuk_sk_load(path)`** (`src/nf4_store.cyr`) — the key-file loader:
  returns the 64 B sk, or 0 on absent/short files. Key management stays the
  caller's per tula's charter — this just lets the caller BE the operator.
- **Tests** (`tests/tcyr/nf4_store.tcyr` 13→21, suite 121→**129**) — keyfile
  round-trip bit-identity, embedded-pk consistency vs `ed25519_keypair`,
  absent/short-file rejects, sign-with-loaded-key + verify via `sk+32`,
  different-key still rejected.

### Proof (end-to-end with ifran 2.0.0)
`ifran keys init` (fresh operator key) → `gpt2-tula --sk .ifran/operator.sk`
on the real 124M checkpoint (round-trip PASS, task 8/8) → `ifran store add`
records **`verified`** for both artifacts (63.8 MB ckpt + 3.3 MB adapter;
previously `signed-unknown-key`) → `ifran store verify` — hash ok, structure
ok, **sig verified**.

## [1.1.0] — 2026-07-05

**GGUF import — the named post-1.0 headline lands** (additive 1.x minor).

### Added
- **GGUF import** (the second foreign source).
  - **`src/gguf.cyr`** — sovereign GGUF v2/v3 parser (llama.cpp's format):
    typed-KV metadata walk (all 13 value types skipped structurally — unknown
    *keys* never break the walk; unknown *type ids* hard-reject), ne-order
    tensor infos (dims[0] innermost), `general.alignment` handling (power-of-two
    8–65536, default 32), F32/F16 payloads widened through the same IEEE-754
    wideners the safetensors path uses (quantized GGML block types reject
    cleanly — a later lane). Untrusted-input rules from the v1.0 audit applied
    from line one: wrap-safe bounds on every read, null-checked allocs,
    per-tensor extent validation, sanity caps (64k tensors/KVs, 2^30 per dim,
    2^29 elems).
  - **`src/gpt2_gguf.cyr`** — GPT-2-from-GGUF mapping (`token_embd` /
    `position_embd` / `output_norm` / `blk.N.*`): ggml stores 2D weights
    `[out, in]` row-major (llama.cpp transposes HF Conv1D on conversion), so
    the mapping transposes back to rosnet's `[in, out]` and splits the fused
    `attn_qkv`; config comes from KV metadata (`gpt2.embedding_length` etc.,
    `general.architecture` must be `gpt2`); embeddings widen straight into the
    params buffer (token_embd is 309 MB as f64 — past the alloc cap).
  - **CLI `gpt2-gguf <model.gguf>`** — import via the GGUF door + the no-oracle
    gate: **PASS on the real 124M checkpoint** (batch forward vs KV-cache
    decode: 0 logit diffs).
  - **CLI `gpt2-cross <model.safetensors> <model.gguf>`** — THE cross-format
    gate: the same checkpoint through both foreign doors must land bit-identical.
    **PASS: 123,659,520 packed params, 0 diffs; 402,056 logits, 0 diffs.**
  - **`tests/tcyr/gguf.tcyr`** (38, suite 80→**121** with the fuzz adds) — in-test GGUF writer
    (ggml orientation, f64→f32/f16 narrowing over exact-representable seeds so
    the bit-identity gates are legitimate): minimal-file KV/F32/F16/reject
    coverage + a full GPT-2 export→import round-trip (params + logits
    bit-identical).
  - **`tests/tcyr/fuzz.tcyr`** (+3) — same-cut fuzz per the audit's standing
    rule: 30k byte-mutation rounds + full truncation sweep + 5k garbage buffers
    over `gg_open`, accessor probes on every accepted reader. Zero crashes.
  - **`tests/oracle/gen_gguf.py`** — disposable-venv converter (gguf + numpy +
    safetensors, no torch) reproducing llama.cpp's GPT-2 conversion choices
    (names, `[out, in]` transposes, F32, v3, alignment 32; tied `output.weight`
    omitted); Python remains a non-dependency.

## [1.0.0] — 2026-07-04

**v1.0 — the Type-3 reference freezes.** The charter (import → run → match →
adapt → persist) shipped across 0.2.0–0.5.0; this cut closes the remaining v1.0
criteria and freezes the surface. **GGUF import is the named headline post-1.0
addition** (the second foreign source — TinyLlama-class models).

### Added
- **`docs/api.md` + `STABILITY.md`** — the frozen 1.x surface: the five gated
  CLI commands (primary) + the module functions (`st_*`, `anuk_*`, `lora_*`,
  `nf4_*`), the checkpoint/adapter tensor names, exit-code convention. Demo
  hyperparameters and `_`-internals stay out-of-freeze; additions land as 1.x
  minors.
- **`tests/tcyr/fuzz.tcyr`** (5, suite 75→**80**) — the parsers-fuzz-clean
  criterion: deterministic LCG fuzz, 30k byte-mutations + full truncation sweep
  + 5k garbage buffers over `st_open` (accessor probes on every accepted
  reader) + 3k mutated/truncated oracle-fixture files. Zero crashes; replayable
  by construction.
- **`SECURITY.md`** + **`docs/audit/2026-07-04-audit.md`** — threat model +
  the v1.0 audit: **PASS after 2 fixes** (below).
- **`docs/benchmarks.md`** — v1.0 capture (Ryzen 7 5800H): `gpt2` 3.9 s ·
  `gpt2-oracle` 7.2 s · `gpt2-lora` 13.3 s · `gpt2-qlora` 53.5 s · `gpt2-tula`
  79.5 s; artifact sizes 63.8 MB ckpt / 3.3 MB adapter; honest framing
  (correctness-first CPU reference — throughput belongs to rosnet/mabda lanes).

### Fixed (audit findings — both hostile-input DoS class in `st_open`)
- **Integer-wrap in the header bounds check**: `8 + hlen > len` overflows for
  `hlen` within 8 of i64-max → replaced with the wrap-safe `hlen > len - 8`.
- **Unchecked entry-table allocation**: a hostile header declaring millions of
  tensors drove `alloc(nobj * 112)` past the 256 MB cap to 0 → null-store
  crash; now rejected cleanly.

### v1.0 criteria — all met
✅ CLI/API frozen + documented · ✅ HF-fidelity gate · ✅ LoRA FD-gated +
QLoRA/NF4 working · ✅ parsers hardened + fuzz clean + bench · ✅ audit +
SECURITY.md · ✅ downstream example green (the five-command gated pipeline on
the real checkpoint) · ✅ CHANGELOG complete.

## [0.5.0] — 2026-07-04

**M4 tail — signed NF4 persistence via tula: the Type-3 charter is FULLY built.**
The "quantize once, ship the artifact" step: the NF4 base and the trained LoRA
adapter each serialize to a **sigil-signed `.tula` file**, and everything
round-trips **bit-identical** (quantized data is discrete — disk round-trips are
exact or broken). The real checkpoint ships as **63.8 MB signed** (vs 548 MB
foreign safetensors / 989 MB f64 in memory); the adapter as **3.3 MB**.

### Changed — the "know the ecosystem" reconciliation
- **`src/nf4.cyr` base codec now DELEGATES to tula** — the 0.4.0 cut hand-rolled
  quantize/dequant/codebook, but **tula 1.0.0 already shipped that codec** in its
  frozen v1 surface (`tula_nf4_pack`/`_unpack`/`_nearest`/`_level`, codebook as
  exact bit patterns, identical block/nibble/zero-block semantics). The
  duplicate is deleted; thin wrappers keep call sites/tests stable. What stays
  genuinely local: **double-quantization per superblock-256** (the paper's
  granularity — tula's ADR 0002 suggests whole-tensor int8 for scales, too
  coarse for a 124M checkpoint). The 8-test exactness suite passes unchanged
  over tula's codec — anukulana now gates tula's NF4 through real usage.

### Added
- **`src/nf4_store.cyr`** — `anuk_nf4_save/load` (checkpoint: `"cfg"` +
  `TULA_DT_NF4` codes + double-quantized scales as `INT8` codes + `F64`
  superblock maxes, per tula's ADR-0002 sidecar convention) and
  `anuk_adapter_save/load` (`"lora.A"/"lora.B"/"lora.meta"`). Both signed via
  `tula_builder_finish_signed`; **load VERIFIES Ed25519 and rejects unsigned /
  wrong-key / tampered files** (the trust boundary tula's format exists for).
- **`gpt2-tula <model> <ckpt.tula> <adapter.tula>`** CLI + `src/tula_demo.cyr` —
  the round-trip on the real checkpoint: save signed NF4 ckpt → load+verify →
  **dequantized base bit-identical** to the in-memory pipeline (0 diffs across
  123.6M params) + cfg reconstructs → adapter trains over the LOADED base (xent
  15.62 → 0.0000) → save adapter → reload → **recomputed adapted logits
  bit-identical, task 8/8**.
- **`tests/tcyr/nf4_store.tcyr`** (13, suite 62→**75**) — toy-scale round-trip
  bit-identity + the trust boundary: wrong pk REJECTED, tampered payload byte
  REJECTED, adapter meta round-trips.

### Notes
- Key management stays the caller's (tula's charter) — the demo uses an
  ephemeral keypair; real keys arrive with the control plane (ifran port).
- Cyrius gotcha collected: `match` is a **reserved keyword** (the compiler
  rejects it as an identifier).

## [0.4.0] — 2026-07-04

**M4 — QLoRA/NF4: the adapter fine-tunes over a 4-bit frozen base.** The
adaptation arc completes its quantization half: the ENTIRE imported GPT-2
quantizes to **NF4** (blockwise 4-bit NormalFloat + double-quantized scales) and
the SAME LoRA head adapter (unchanged `src/lora.cyr`) fine-tunes over it —
989 MB of f64 base → **~62 MB codes + ~15.5 MB scale bytes**, trainable.

### Added (M4)
- **`src/nf4.cyr`** — the sovereign NF4 codec: the 16 NormalFloat quantiles
  (bitsandbytes `create_normal_map` constants, cited), blockwise absmax
  quantization (block 64, codes packed 2-per-byte), dequant, and
  **double-quantization** of the per-block scales (symmetric-u8 per superblock
  of 256 — a documented simplification of the paper's FP8+offset; same idea,
  error ≤ 1/254 relative per scale).
- **`tests/tcyr/nf4.tcyr`** (8, suite 54→**62**) — the forward-only-codec gate:
  known-answer codes (0 / ±absmax exact), all 16 quantiles snap to themselves,
  round-trip error ≤ max-half-gap × absmax on EVERY element (the largest gap is
  the **negative** side's −1.0→−0.696 — caught by the suite when the bound was
  first written off the positive side), requant idempotence (codes + scales),
  double-quant reconstruction bound.
- **`gpt2-qlora <model.safetensors>`** CLI + `src/qlora_demo.cyr` — QLoRA
  end-to-end on the real 124M checkpoint through the FULL pipeline (quant →
  double-quant → unpack → dequant → forward → adapt): **0 NaN** anywhere;
  weight error mean 0.0098 / max 0.656; **xent over the NF4 base 15.62 →
  0.0000 (800 Adam steps); greedy argmax 0/8 → 8/8; NF4 codes checksum
  unchanged.** `anuk_frozen_features` extracted from the LoRA demo (shared).

### Findings (M4)
- **4-bit honesty at 124M scale:** the NF4 base's raw forward drifts
  substantially on the arbitrary-token probes (logits maxabs 22.7 vs f64;
  base argmax agreement 0/8; initial xent 15.6 vs the f64 base's 10.8 — a
  *peaked-but-wrong* distribution, i.e. a functioning network, not a destroyed
  one). GPT-2-small is far below the scale where the paper's near-lossless
  claims live — reported as a measured property, NOT gated; the recipe's
  actual thesis (**trainability at 4-bit memory**) is what's gated, and it
  holds: the adapter recovers the task to 8/8 over the frozen 4-bit base.

**M3 bite 1 — LoRA over the frozen imported base (head adapter).** The adaptation
milestone opens: a low-rank pair fine-tunes the real imported GPT-2 while the
124M base params stay bit-frozen — gradients route ONLY into A,B via **two
ordinary `rosnet.linear_bwd` passes, no new gradient op** (the plan's exact
letter; the naive `dL/dA = Bᵀ·dL/dZ` trap avoided by construction).

### Added
- **`src/lora.cyr`** — the M3 primitive set: `lora_init` (A gaussian / B zero →
  ΔW = 0 at step 0) · `lora_fwd` (`y += s·(x·A)·B`, caches `u`) · `lora_bwd`
  (two `linear_bwd` passes → dA/dB accumulate) · `lora_merge` (`W += s·A·B`,
  untied matrices only) · softmax-xent loss/grad (`lora_xent_loss`/`_bwd`) ·
  `lora_sgd` + **`lora_adam`** (hand-derived, bias-corrected).
- **`tests/tcyr/lora.tcyr`** (5, suite 49→**54**) — the **FD gate**: every entry
  of dA AND dB vs central finite differences through the full
  base+adapter+xent forward (rel < 1e-5); B=0 ⇒ adapter output bit-identical;
  merge parity < 1e-12; a 50-step SGD training smoke descends.
- **`gpt2-lora <model.safetensors>`** CLI + `src/lora_demo.cyr` — the
  measurable-adaptation proof on the real checkpoint: head adapter
  (logits += s·(f·A)·B over the frozen forward's final-LN features f, computed
  ONCE — every step is head-sized), next-token-memorization objective. Result:
  **xent 10.79 → 0.0000 (800 Adam steps, r=8, lr=1e-2); greedy argmax 1/8 →
  8/8; base params xor-checksum unchanged; adapter-off logits bit-identical**
  (the fidelity gate still holds with the adapter off).

### Findings
- **Plain SGD diverges on the real checkpoint at ANY flat lr** — GPT-2's
  final-LN features carry massive-activation outlier dims (the same phenomenon
  behind the ganita `f64_tanh` overflow), making `dA = fᵀ·du` orders hotter on
  those dims. **Adam's per-parameter scaling is the remedy** (and what LoRA is
  actually trained with) — hence `lora_adam`. The toy-scale tcyr trains fine on
  SGD; the divergence is a real-data phenomenon.
- **Head-adapter scope is deliberate (bite 1):** on the weight-tied head the
  gradient path needs NO transformer backward chain (dL/dlogits is direct), so
  the "two linear_bwd passes" claim holds exactly. The adapter stays UNMERGED
  (merging into tied tok_emb would also rewrite the input embedding). Deeper
  per-layer adapters need a backward chain through the tail of the network —
  scope question flagged in the roadmap (that chain is attn11's territory).

## [0.3.0] — 2026-07-04

**M2 fidelity gate — the imported GPT-2 forward matches HF exactly (M2 COMPLETE).**
The last M2 correctness check lands: `gpt2-oracle` gates the sovereign forward
against a **committed HF-reference fixture**, closing the "needs a torch oracle
staged" gap without ever making Python/torch a dependency — the oracle ran ONCE in
a disposable venv and its output is committed as test data.

### Added
- **`src/oracle.cyr`** — `anuk_gpt2_oracle(model, fixture)`: reads the fixture
  (bounds-checked: magic / n_seqs / uniform-T / payload-overrun rejected), imports
  the checkpoint once, and for each sequence gates (a) **per-position argmax ==
  HF's exactly** (the greedy stream is identical), (b) **last-position logits
  maxrel ≤ 1e-5** (denominator floored at 1.0), (c) NaN-free. HF computes fp32,
  we compute f64 over the same f32-widened weights, so the measured diff is HF's
  own fp32 rounding — bit-exact is impossible by construction.
- **`gpt2-oracle <model.safetensors> <fixture.bin>`** CLI command + usage lines;
  `make fidelity` target (`GPT2_MODEL` overridable).
- **`tests/fixtures/gpt2_oracle_v1.bin`** (1.2 MB, committed) — 3 deterministic
  16-token sequences (no tokenizer — integer patterns; seq 0 = the `gpt2`
  command's existing pattern): per-position HF argmax + last-position HF logits
  (fp32→f64). Format v1 documented in `src/oracle.cyr` + the generator.
- **`tests/oracle/gen_fixture.py`** — the one-shot generator (committed for
  reproducibility only; disposable-venv instructions in its docstring).

### Result (real 124M checkpoint, 2026-07-04)
- **argmax exact at all 48 positions** (3 seqs × 16); NaN 0.
- last-row **maxabs ≤ 1.03e-4** on logits O(100); **maxrel ≤ 1.05e-6** —
  fp32-rounding scale, as predicted. Gate frozen at maxrel ≤ **1e-5** (10× above
  measured). Suite unchanged (39/39 + tula_io); lint/fmt clean.
- M2 is **fully complete**; next is **M3 — LoRA** (FD-gate the A,B path).

## [0.2.0] — 2026-07-02

**M2 — the foreign importer works on a real model.** anukulana imports a real
**GPT-2-small** safetensors checkpoint and runs its forward through rupantara: parse
(bayan JSON DOM) → fp32/f16/bf16→f64 widen → GPT-2→rupantara layout map (fused-QKV
split, no transpose) → `ru_model_fwd`. Verified on HF's actual 124M checkpoint.
Along the way it surfaced + fixed a real ecosystem bug (ganita `f64_tanh` NaN
overflow). Additive over 0.1.0 (new `safetensors` / `gpt2` surface; no breaking change).

**M2 — foreign safetensors importer (bite 1: the parser).** anukulana parses a
foreign **safetensors** checkpoint sovereignly — the first step toward importing a
real GPT-2 checkpoint and running it on rupantara.

### Added
- **`src/safetensors.cyr`** — `st_open` parses the `[u64 LE header_len][JSON
  header][tensor data]` layout into a bounds-checked tensor directory. **The JSON
  header is parsed by `bayan`** (the sovereign JSON DOM: `bayan_json_v_parse_str` +
  `bayan_json_v_obj_*`/`_arr_*`/`_str`/`_int`) — no hand-rolled JSON. Accessors:
  `st_count` / `st_entry` / `st_entry_{name,dtype,ndim,dim,nelems,data}` / `st_find`;
  `st_read_f64` reads a tensor into an f64 buffer, widening per dtype.
- **IEEE-754 wideners** `_st_f32_to_f64` / `_st_f16_to_f64` / `_st_bf16_to_f64`
  (verified absent from the ecosystem — candidate to promote into rosnet), plus LE
  readers `_st_u{16,32,64}_le`.
- **Untrusted-input safe:** header length bounds-checked; every tensor's
  `data_offsets` validated within the buffer; malformed / truncated / overrun
  buffers → `st_open` returns 0 (no OOB deref); `__metadata__` skipped.
- **`tests/tcyr/safetensors.tcyr`** (30 assertions): wideners on known bit patterns
  (F32/F16/BF16 → bit-exact f64) + a full parse round-trip (2 tensors: F64 bit-exact
  and F32 widened bit-exact, `__metadata__` skipped, truncated/overrun rejected).
  Suite 9 → **39**.

- **Forward stack wired** — `[deps.rupantara]` 0.4.0 + `[deps.rosnet]` 0.2.0 +
  stdlib `math`/`ganita`. `ru_model_fwd` / `ru_cfg_init` / `linear_fwd` now callable.
- **`src/gpt2.cyr` — GPT-2 → rupantara mapping (bite 2).** `anuk_gpt2_infer_cfg`
  (reads V/C/T/NL from tensor shapes; nh supplied) + `anuk_gpt2_pack` (packs an
  imported checkpoint into rupantara's layout via *its own* `_ru_o_*`/`_p_*`
  offset helpers). **Weight convention verified against rosnet `linear_fwd`
  source: it is `[in,out]` `y=x@W` — the same as GPT-2's Conv1D — so NO transpose**
  (nanoGPT transposes only because it targets `nn.Linear`). The one real remap is
  the **fused-QKV column split** (`c_attn` `[C,3C]`→Wq/Wk/Wv, bias `[3C]`→bq/bk/bv);
  everything else is a direct copy (learned pos / tanh-GELU / weight-tied head all
  already match rupantara). fp16/bf16→f64 widening from bite 1.
- **`tests/tcyr/gpt2.tcyr` (10 assertions) — self-contained round-trip fidelity.**
  Build a model in rupantara's layout → export as GPT-2-named safetensors (header
  built by **bayan**, Q/K/V fused) → import back → assert (a) packed params
  **bit-identical** and (b) `ru_model_fwd` logits **bit-identical** to the direct
  forward. Suite 39 → **49**.

- **Bite 3 — real GPT-2-small imports + runs cleanly. ✅** `src/safetensors.cyr`
  `st_open_mmap` (zero-copy mmap; the 548 MB file + ~1 GB params both exceed the
  256 MB `ALLOC_MAX`, so file → `mmap_file_ro`, params → `mmap_anon`);
  `anuk_gpt2_import` (mmap → infer_cfg → override context → pack); `gpt2` CLI
  subcommand. Verified on the **real HF gpt2 checkpoint** (548 MB / 148 tensors,
  fp32): config inferred (V=50257 C=768 NL=12), **0 NaN in 123.6 M widened
  params**, **batch forward == KV-cache decode bit-identical**, and **logits
  finite** (real next-token argmax). Runs in ~3.7 s.
- **Toolchain pin 6.3.27 → 6.3.31.** Bite 3 first surfaced a real bug —
  `ganita_f64_tanh` overflowed to `inf/inf`=NaN for |x|>~709, which GPT-2's GELU
  `x³` hits on massive-activation outliers (localized to block 2, one position).
  Fixed in **ganita 1.0.2** (saturate for |x|>20, bit-exact); cyrius **6.3.31**
  re-folded it, and pinning here picks it up — the forward is now clean. Filed:
  `docs/development/issues/2026-07-02-ganita-f64-tanh-overflow.md`.

### Remaining (M2)
- **Exact fidelity gate:** real GPT-2 logits vs HF `from_pretrained` on a fixed
  input — needs a torch oracle staged (not installed here). The import + forward
  are proven; this is the last correctness check. Then LoRA (M3) — two low-rank
  `rosnet.linear` passes (FD-gated).

## [0.1.0] — 2026-07-02

**M1 — consume tula (weight-file I/O).** anukulana reads the sovereign weight
format: `inspect <file.tula>` opens a checkpoint, enumerates its tensors
(name / dtype / shape / bytes), and reports/verifies its Ed25519 signature.
Untrusted-input safe — `tula_read_file` fully validates before any accessor, and a
missing/malformed file fails cleanly (rc=1, no crash).

### Added
- **tula + sigil wired** (`[deps.tula]` 1.0.0 + `[deps.sigil]` 3.9.9; stdlib set =
  the tula+sigil consumer union + `args`/`flags`). `src/inspect.cyr`:
  `anuk_inspect` (open + report + enumerate), `anuk_enumerate` (list tensors),
  `anuk_verify` (Ed25519 verify / tamper-reject), plus local dtype-name + decimal
  printers.
- **`inspect` + `version` subcommands** (`src/main.cyr`, `argc`/`argv` dispatch).
- **`tests/tcyr/tula_io.tcyr`** (8 assertions): build+sign a checkpoint → read as
  untrusted → enumerate (2 tensors) → verify OK / wrong-key rejected → payload-ok
  guard → tensor round-trips bit-exact. Suite 1 → **9**. CLI `anukulana inspect`
  verified end-to-end on the signed fixture.

**M0 — buildable scaffold.** Repo skeleton for the Type-3 pretrained-import
reference binary.

### Added
- Scaffold: `cyrius.cyml` (binary; pin 6.3.27, stdlib-only), `src/lib.cyr`
  include chain, `src/version.cyr`, `src/main.cyr` (prints usage/version),
  `tests/tcyr/smoke.tcyr` (1 assertion), CI + release workflows, docs (ADR 0001
  scope, roadmap, state), README/CHANGELOG/CLAUDE/LICENSE/Makefile.

### Notes
- The importer/forward/LoRA/QLoRA land per `docs/development/roadmap.md`. M1
  wires `tula`; M2 wires `rupantara` + `rosnet` + `akshara` + `math` and imports
  a real GPT-2-small checkpoint to matching logits (the fidelity gate).
