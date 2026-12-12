#!/usr/bin/env bash
# text_gate.sh — `gpt2-text` against HF transformers' greedy GPT-2, id for id.
#
#   tests/oracle/text_gate.sh <anukulana binary> <model.{safetensors,gguf}> [fixture]
#
# For every prompt in the fixture (default tests/fixtures/gpt2_text_v1.tsv, written by
# tests/oracle/gen_text_fixture.py), runs `gpt2-text <model> <prompt> --n 20 --ids` and
# requires its "ids:" line — the prompt's ids, then the generated ids — to equal HF's.
# The tokenizer files (vocab.json + merges.txt) must sit beside the model. Exit 1 on any
# mismatch.
set -euo pipefail

BIN="$1"
MODEL="$2"
FIX="${3:-tests/fixtures/gpt2_text_v1.tsv}"
[ -x "$BIN" ] || { echo "text_gate: no binary at $BIN" >&2; exit 2; }
[ -f "$MODEL" ] || { echo "text_gate: no model at $MODEL" >&2; exit 2; }

pass=0
fail=0
while IFS=$'\t' read -r name hex want margin; do
    case "$name" in ''|'#'*) continue ;; esac
    prompt="$(printf '%s' "$hex" | xxd -r -p)"
    got="$("$BIN" gpt2-text "$MODEL" "$prompt" --n 20 --ids 2>&1 >/dev/null | grep '^ids:' || true)"
    if [ "$got" = "ids: $want" ]; then
        echo "text_gate: $name OK (min top-2 margin $margin)"
        pass=$((pass + 1))
    else
        echo "text_gate: $name MISMATCH" >&2
        echo "  want: ids: $want" >&2
        echo "  got:  $got" >&2
        fail=$((fail + 1))
    fi
done < "$FIX"

echo "text_gate: $pass passed, $fail failed"
[ "$fail" -eq 0 ] && [ "$pass" -gt 0 ]
