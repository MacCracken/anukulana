#!/usr/bin/env bash
# Convert a staged HF llama checkpoint into an F32 GGUF with llama.cpp's OWN converter
# (convert_hf_to_gguf.py), for anukulana's llama GGUF door (1.8.x).
#
# One-shot, DISPOSABLE tool, like gen_kquants.sh: llama.cpp is fetched into <work_dir> at
# the same pinned commit (tag b12242) and is never a build, run or test dependency of the
# sovereign binary. It is fetched as a tarball by commit SHA, so no git is needed.
#
#   tests/oracle/gen_llama_gguf.sh ~/models/smollm2-135m /tmp/llama-work /tmp/oracle-venv/bin/python
#   tests/oracle/gen_llama_gguf.sh ~/models/tinyllama-1.1b /tmp/llama-work /tmp/oracle-venv/bin/python
#
# <python>: a venv with torch, transformers, safetensors, sentencepiece, protobuf, numpy and
# pyyaml (the converter's own requirements). <model_dir> holds the HF checkpoint with its
# config.json and tokenizer files (the converter writes the vocabulary into the GGUF).
# Writes <model_dir>/model.gguf.
#
# Why llama.cpp's converter and not anukulana's own writer (gen_gguf.py does GPT-2): it
# applies llama.cpp's own Q/K permutation (LlamaModel.permute, undoing HF's rotate_half
# layout), written independently of anukulana's. `llama-cross` then checks anukulana's HF
# permutation against it: the two doors must give bit-identical params. A GGUF written by
# anukulana's own understanding of the permutation could not catch a shared mistake.
# --outtype f32 is exact for a bf16 or f32 source, so the doors can agree bit for bit.
set -euo pipefail

LLAMA_TAG=b12242
LLAMA_COMMIT=3b4d6ab3f79651935fba1dd93732f29022a7f5f5

if [ $# -ne 3 ]; then
    echo "usage: gen_llama_gguf.sh <model_dir> <work_dir> <python>" >&2
    exit 2
fi
model_dir=$1
work=$2
py=$3
[ -f "$model_dir/config.json" ] || { echo "gen_llama_gguf: no $model_dir/config.json" >&2; exit 1; }

mkdir -p "$work"
src="$work/llama.cpp-$LLAMA_COMMIT"
if [ ! -d "$src" ]; then
    curl -sSfL --retry 3 -o "$work/llama.cpp-$LLAMA_COMMIT.tar.gz" \
        "https://codeload.github.com/ggml-org/llama.cpp/tar.gz/$LLAMA_COMMIT"
    tar -xzf "$work/llama.cpp-$LLAMA_COMMIT.tar.gz" -C "$work"
fi
[ -f "$src/convert_hf_to_gguf.py" ] || { echo "gen_llama_gguf: no converter in $src" >&2; exit 1; }

echo "gen_llama_gguf: llama.cpp $LLAMA_TAG ($LLAMA_COMMIT), $model_dir -> model.gguf (F32)"
"$py" "$src/convert_hf_to_gguf.py" "$model_dir" --outtype f32 --outfile "$model_dir/model.gguf"
