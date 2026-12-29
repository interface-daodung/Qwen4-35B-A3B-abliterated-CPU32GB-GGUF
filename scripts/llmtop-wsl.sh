#!/usr/bin/env bash
set -euo pipefail

LAUNCHER="$HOME/run-qwen4.sh"
if [[ ! -x "$LAUNCHER" ]]; then
  echo "[LỖI] Chưa tìm thấy $LAUNCHER. Hãy chạy 'make setup' trước." >&2
  exit 1
fi

case "${1:-}" in
  -h|--help|help)
    cat <<'EOF'
Cách dùng: llmtop [TÙY CHỌN] [CỜ LLAMA-SERVER...]

Khởi chạy Qwen4-35B-A3B (WSL2) kèm giao diện giám sát nhúng LLM Monitor (CPU).

Tùy chọn nhanh:
  (không tham số)      Chạy Qwen4 server + giao diện TUI (--tui, cổng 8080, 128K+10K ctx, 14 luồng)
  --headless           Chạy Qwen4 server chế độ nền (không bật TUI)
  status | --status    Kiểm tra nhanh trạng thái RAM, Weights, Artifacts và Binary
  --port <PORT>        Đổi cổng HTTP (mặc định: 8080), ví dụ: llmtop --port 18500
  -c <CTX>             Đổi độ dài ngữ cảnh (mặc định: 141312), ví dụ: llmtop -c 49152
  -n <N_PREDICT>       Đổi giới hạn output tối đa (mặc định: 10240), ví dụ: llmtop -n 4096
  -t <THREADS>         Đổi số luồng CPU (mặc định: 14), ví dụ: llmtop -t 12
EOF
    exit 0
    ;;
  status|--status)
    echo "=== Trạng thái Qwen4 / llmtop (WSL2) ==="
    uname -sr
    free -h
    echo ""
    for f in \
      "$HOME/models/Qwen4-35B-A3B-abliterated-v1.0-MIX-Q4_K-00001-of-00002.gguf" \
      "$HOME/models/Qwen4-35B-A3B-abliterated-v1.0-MIX-Q4_K-00002-of-00002.gguf" \
      "$HOME/qwen4_artifacts/scr512.bin" \
      "$HOME/qwen4_artifacts/dbasis256.bin" \
      "$HOME/qwen4_artifacts/py65536.txt" \
      "$HOME/ik_llama_qwen4/build/bin/llama-server" \
      "$LAUNCHER"; do
      if [[ -e "$f" ]]; then
        echo "  [OK] $f"
      else
        echo "  [!!] THIẾU: $f"
      fi
    done
    exit 0
    ;;
  --headless|--no-tui)
    shift
    exec "$LAUNCHER" "$@"
    ;;
  *)
    exec "$LAUNCHER" --tui "$@"
    ;;
esac
