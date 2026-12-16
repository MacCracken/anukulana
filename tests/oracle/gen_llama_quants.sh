#!/usr/bin/env bash
# Quantize a staged llama F32 GGUF with llama.cpp's own llama-quantize, for anukulana's
# `llama-qgguf` gates (1.8.x).
#
# One-shot, DISPOSABLE tool, like gen_kquants.sh (GPT-2) and gen_llama_gguf.sh: llama.cpp is
# fetched into <work_dir> as a tarball at the same pinned commit (tag b12242) and built there;
# it is never a build, run or test dependency of the sovereign binary. No git is needed.
#
#   tests/oracle/gen_llama_quants.sh ~/models/smollm2-135m /tmp/llama-work --oracle
#
# Needs cmake and a C++ compiler. <model_dir> must hold model.gguf, the F32 GGUF that
# gen_llama_gguf.sh writes. Writes, into <model_dir>, llama.cpp's five legacy block types and
# its five standard K-quant mixes:
#
#   model-q8_0.gguf model-q5_1.gguf model-q5_0.gguf model-q4_1.gguf model-q4_0.gguf
#   model-q2_k.gguf model-q3_k_m.gguf model-q4_k_m.gguf model-q5_k_m.gguf model-q6_k.gguf
#
# A K-quant needs a row width divisible by 256. Where it is not (SmolLM2-135M's hidden size
# is 576), llama.cpp substitutes a legacy type per tensor (Q2_K/Q3_K -> Q4_0, Q4_K -> Q5_0,
# Q5_K -> Q5_1, Q6_K -> Q8_0), so those files mix both families; anukulana reads all of them.
#
# With --oracle it also writes, into <work_dir>, <name>-ggml-f32.gguf for every file above:
# llama-quantize --allow-requantize to F32, which runs ggml's own dequantize_row_* on every
# tensor. `anukulana llama-qgguf <name>-ggml-f32.gguf <name>.gguf` must then report 0 params
# differing and 0 logit drift: anukulana's import equals ggml's dequantization.
set -euo pipefail

LLAMA_TAG=b12242
LLAMA_COMMIT=3b4d6ab3f79651935fba1dd93732f29022a7f5f5

if [ $# -lt 2 ] || [ $# -gt 3 ] || { [ $# -eq 3 ] && [ "$3" != "--oracle" ]; }; then
    echo "usage: gen_llama_quants.sh <model_dir> <work_dir> [--oracle]" >&2
    exit 2
fi
model_dir=$1
work=$2
oracle=${3:-}
src="$model_dir/model.gguf"
[ -f "$src" ] || { echo "gen_llama_quants: no $src (run gen_llama_gguf.sh first)" >&2; exit 1; }

mkdir -p "$work"
tree="$work/llama.cpp-$LLAMA_COMMIT"
if [ ! -d "$tree" ]; then
    curl -sSfL --retry 3 -o "$work/llama.cpp-$LLAMA_COMMIT.tar.gz" \
        "https://codeload.github.com/ggml-org/llama.cpp/tar.gz/$LLAMA_COMMIT"
    tar -xzf "$work/llama.cpp-$LLAMA_COMMIT.tar.gz" -C "$work"
fi
q="$tree/build/bin/llama-quantize"
if [ ! -x "$q" ]; then
    cmake -S "$tree" -B "$tree/build" -DCMAKE_BUILD_TYPE=Release \
        -DGGML_NATIVE=OFF -DLLAMA_CURL=OFF -DLLAMA_BUILD_TESTS=OFF \
        -DLLAMA_BUILD_EXAMPLES=OFF -DLLAMA_BUILD_SERVER=OFF > "$work/cmake.log"
    cmake --build "$tree/build" --target llama-quantize -j "$(nproc)" > "$work/build.log"
fi
echo "llama-quantize: llama.cpp $LLAMA_TAG ($LLAMA_COMMIT)"

for ft in Q8_0 Q5_1 Q5_0 Q4_1 Q4_0 Q2_K Q3_K_M Q4_K_M Q5_K_M Q6_K; do
    out="$model_dir/model-$(echo "$ft" | tr 'A-Z' 'a-z').gguf"
    "$q" "$src" "$out" "$ft" > "$work/quantize-$ft.log" 2>&1
    echo "wrote $out ($ft)"
done

if [ "$oracle" = "--oracle" ]; then
    for f in "$model_dir"/model-q*.gguf; do
        base=$(basename "$f" .gguf)
        "$q" --allow-requantize "$f" "$work/$base-ggml-f32.gguf" F32 > "$work/dequant-$base.log" 2>&1
        echo "wrote $work/$base-ggml-f32.gguf (ggml's dequantization of $base)"
    done
fi
