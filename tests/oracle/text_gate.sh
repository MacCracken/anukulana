#!/usr/bin/env bash
# text_gate.sh — a text command against HF transformers' greedy continuations, id for id.
#
#   tests/oracle/text_gate.sh <anukulana binary> <model.{safetensors,gguf}> [fixture] [command]
#
# For every prompt in the fixture (default tests/fixtures/gpt2_text_v1.tsv, written by
# tests/oracle/gen_text_fixture.py), runs `<command> <model> <prompt> --n 20 --ids` and
# requires its "ids:" line — the prompt's ids, then the generated ids — to equal HF's.
# command is gpt2-text (the default; vocab.json + merges.txt beside the model) or
# llama-text (tokenizer.json beside it; tests/fixtures/llama_text_v1.tsv, written by
# tests/oracle/gen_llama_text_fixture.py). Exit 1 on any mismatch.
set -euo pipefail

BIN="$1"
MODEL="$2"
FIX="${3:-tests/fixtures/gpt2_text_v1.tsv}"
CMD="${4:-gpt2-text}"
[ -x "$BIN" ] || { echo "text_gate: no binary at $BIN" >&2; exit 2; }
[ -f "$MODEL" ] || { echo "text_gate: no model at $MODEL" >&2; exit 2; }

pass=0
fail=0
while IFS=$'\t' read -r name hex want margin; do
    case "$name" in ''|'#'*) continue ;; esac
    prompt="$(printf '%s' "$hex" | xxd -r -p)"
    got="$("$BIN" "$CMD" "$MODEL" "$prompt" --n 20 --ids 2>&1 >/dev/null | grep '^ids:' || true)"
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
