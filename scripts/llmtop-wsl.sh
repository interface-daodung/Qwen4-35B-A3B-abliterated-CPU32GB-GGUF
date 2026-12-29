#!/usr/bin/env bash
set -euo pipefail

LAUNCHER="$HOME/run-qwen4.sh"
BIN="$HOME/ik_llama_qwen4/build/bin/llama-server"
if [[ ! -x "$LAUNCHER" ]]; then
  echo "[LỖI] Chưa tìm thấy $LAUNCHER. Hãy chạy 'make setup' trước." >&2
  exit 1
fi

# Xác định cổng đích từ PORT env hoặc cờ --port
detect_port() {
  local p="${PORT:-8080}"
  local prev=""
  for arg in "$@"; do
    if [[ "$prev" == "--port" ]]; then
      p="$arg"
      prev=""
      continue
    fi
    case "$arg" in
      --port) prev="--port" ;;
      --port=*) p="${arg#--port=}" ;;
    esac
  done
  printf '%s' "$p"
}

server_alive_on_port() {
  local port="$1"
  local shm="/dev/shm/llmtop_${port}.shm"
  if [[ -r "$shm" ]] && command -v python3 >/dev/null 2>&1; then
    if python3 - "$shm" <<'PY' >/dev/null 2>&1
import os, struct, sys
with open(sys.argv[1], "rb") as f:
    hdr = f.read(32)
if len(hdr) < 28:
    sys.exit(1)
magic, ver, seq, hb, pid = struct.unpack("<IIQq i", hdr[:28])
if magic != 0x4C4C4D54 or ver != 1 or pid <= 0:
    sys.exit(1)
os.kill(pid, 0)
PY
    then
      return 0
    fi
  fi
  if command -v curl >/dev/null 2>&1; then
    if curl -fsS --max-time 0.4 "http://127.0.0.1:${port}/health" >/dev/null 2>&1; then
      return 0
    fi
  fi
  return 1
}

attach_tui() {
  local port="$1"
  local shm="/dev/shm/llmtop_${port}.shm"
  if [[ ! -x "$BIN" ]]; then
    echo "[LỖI] Không tìm thấy binary: $BIN" >&2
    exit 1
  fi
  if [[ ! -r "$shm" ]]; then
    echo "[CẢNH BÁO] Server đang chạy trên cổng ${port} nhưng chưa có telemetry shared memory ($shm)." >&2
    echo "           Không khởi tạo thêm server mới để tránh xung đột cổng / tràn RAM." >&2
    echo "           Nếu đó là server cũ, hãy khởi động lại bằng bản mới để hỗ trợ gắn thêm TUI." >&2
    exit 1
  fi
  echo "[llmtop] Phát hiện server đang chạy trên cổng ${port} -> mở thêm cửa sổ TUI (bấm 'q' chỉ đóng cửa sổ này, không tắt server)..."
  exec "$BIN" --tui-attach "$port"
}

case "${1:-}" in
  -h|--help|help)
    cat <<'EOF'
Cách dùng: llmtop [TÙY CHỌN] [CỜ LLAMA-SERVER...]

Khởi chạy Qwen4-35B-A3B (WSL2) kèm giao diện giám sát nhúng LLM Monitor (CPU).
Nếu server đã đang chạy trên cùng cổng, lệnh sẽ tự động mở thêm 1 cửa sổ TUI mới
gắn vào server hiện tại thay vì tạo thêm server thứ hai (bấm 'q' chỉ đóng TUI phụ).

Tùy chọn nhanh:
  (không tham số)      Chạy server + TUI, hoặc gắn thêm TUI nếu server đã chạy
  attach               Chỉ gắn thêm TUI vào server đang chạy (không tự khởi chạy)
  --headless           Chạy Qwen4 server chế độ nền (không bật TUI)
  status | --status    Kiểm tra nhanh trạng thái RAM, Weights, Artifacts và Binary
  --port <PORT>        Đổi cổng HTTP (mặc định: 8080), ví dụ: llmtop --port 18500
  -c <CTX>             Đổi độ dài ngữ cảnh (mặc định: 133120), ví dụ: llmtop -c 49152
  -n <N_PREDICT>       Đổi giới hạn output tối đa (mặc định: 10240), ví dụ: llmtop -n 4096
  -t <THREADS>         Đổi số luồng CPU (mặc định: 14), ví dụ: llmtop -t 12
  save-prefix [TÊN]    Lưu KV prefix slot 0 xuống ~/qwen4_cache/<TÊN>.bin (mặc định: opencode)
  restore-prefix [TÊN] Nạp lại ~/qwen4_cache/<TÊN>.bin vào slot 0 (tự chạy khi khởi động nếu có)
  list-prefix          Liệt kê các file prefix đã lưu trong ~/qwen4_cache/
EOF
    exit 0
    ;;
  status|--status)
    PORT_CHECK="$(detect_port "${@:2}")"
    echo "=== Trạng thái Qwen4 / llmtop (WSL2) ==="
    uname -sr
    free -h
    if server_alive_on_port "$PORT_CHECK"; then
      echo "  [LIVE] Server đang chạy trên cổng ${PORT_CHECK} (chạy 'llmtop' để mở thêm TUI)"
    else
      echo "  [IDLE] Chưa có server chạy trên cổng ${PORT_CHECK}"
    fi
    echo ""
    for f in \
      "$HOME/models/Qwen4-35B-A3B-abliterated-v1.0-MIX-Q4_K-00001-of-00002.gguf" \
      "$HOME/models/Qwen4-35B-A3B-abliterated-v1.0-MIX-Q4_K-00002-of-00002.gguf" \
      "$HOME/qwen4_artifacts/scr512.bin" \
      "$HOME/qwen4_artifacts/dbasis256.bin" \
      "$HOME/qwen4_artifacts/py65536.txt" \
      "$BIN" \
      "$LAUNCHER"; do
      if [[ -e "$f" ]]; then
        echo "  [OK] $f"
      else
        echo "  [!!] THIẾU: $f"
      fi
    done
    exit 0
    ;;
  save-prefix)
    shift
    NAME="opencode"
    if [[ $# -gt 0 && "${1:-}" != -* ]]; then
      NAME="${1%.bin}"
      shift
    fi
    TARGET_PORT="$(detect_port "$@")"
    CACHE_DIR="${SLOT_SAVE_PATH:-$HOME/qwen4_cache}"
    mkdir -p "$CACHE_DIR"
    echo "[llmtop] Đang lưu KV prefix slot 0 -> ${CACHE_DIR}/${NAME}.bin (cổng ${TARGET_PORT})..."
    RESP="$(curl -fsS --max-time 60 -X POST \
      -H "Content-Type: application/json" \
      -d "{\"filename\":\"${NAME}.bin\"}" \
      "http://127.0.0.1:${TARGET_PORT}/slots/0?action=save")"
    echo "$RESP"
    ls -lh "${CACHE_DIR}/${NAME}.bin" 2>/dev/null || true
    exit 0
    ;;
  restore-prefix)
    shift
    NAME="opencode"
    if [[ $# -gt 0 && "${1:-}" != -* ]]; then
      NAME="${1%.bin}"
      shift
    fi
    TARGET_PORT="$(detect_port "$@")"
    CACHE_DIR="${SLOT_SAVE_PATH:-$HOME/qwen4_cache}"
    if [[ ! -f "${CACHE_DIR}/${NAME}.bin" ]]; then
      echo "[LỖI] Không tìm thấy file: ${CACHE_DIR}/${NAME}.bin" >&2
      exit 1
    fi
    echo "[llmtop] Đang nạp KV prefix ${CACHE_DIR}/${NAME}.bin -> slot 0 (cổng ${TARGET_PORT})..."
    curl -fsS --max-time 60 -X POST \
      -H "Content-Type: application/json" \
      -d "{\"filename\":\"${NAME}.bin\"}" \
      "http://127.0.0.1:${TARGET_PORT}/slots/0?action=restore"
    echo ""
    exit 0
    ;;
  list-prefix)
    CACHE_DIR="${SLOT_SAVE_PATH:-$HOME/qwen4_cache}"
    echo "=== Prefix đã lưu tại ${CACHE_DIR} ==="
    if [[ -d "$CACHE_DIR" ]]; then
      ls -lh "$CACHE_DIR"/*.bin 2>/dev/null || echo "  (chưa có file .bin nào)"
    else
      echo "  (thư mục chưa tồn tại)"
    fi
    exit 0
    ;;
  attach|--attach)
    shift
    TARGET_PORT="$(detect_port "$@")"
    attach_tui "$TARGET_PORT"
    ;;
  --headless|--no-tui)
    shift
    TARGET_PORT="$(detect_port "$@")"
    if server_alive_on_port "$TARGET_PORT"; then
      echo "[llmtop] Server đã đang chạy trên cổng ${TARGET_PORT}. Bỏ qua khởi chạy mới."
      exit 0
    fi
    exec "$LAUNCHER" "$@"
    ;;
  *)
    TARGET_PORT="$(detect_port "$@")"
    if server_alive_on_port "$TARGET_PORT"; then
      attach_tui "$TARGET_PORT"
    fi
    exec "$LAUNCHER" --tui "$@"
    ;;
esac
