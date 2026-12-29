#!/usr/bin/env bash
set -euo pipefail

# Cấu hình mặc định (có thể override bằng biến môi trường)
HOST="${HOST:-127.0.0.1}"
PORT="${PORT:-8080}"
THREADS="${THREADS:-14}"
CTX="${CTX:-133120}"             # 130K tổng slot (dư vùng đệm an toàn cho client 100K input + 10K output)
N_PREDICT="${N_PREDICT:-10240}"   # giới hạn output mặc định 10K (client gửi max_tokens sẽ được ưu tiên)
MTP_N_MAX="${MTP_N_MAX:-6}"
SKIP_RTR="${SKIP_RTR:-1}"
DROP_CACHES="${DROP_CACHES:-1}"

# Prompt / Prefill Cache tối ưu cho OpenCode (tái sử dụng system prompt + tool definitions)
CACHE_RAM="${CACHE_RAM:-4096}"             # 4 GiB RAM cache cho prefix (an toàn trên WSL 28 GiB)
CACHE_SIM="${CACHE_SIM:-0.15}"             # hạ từ 0.50 -> 0.15 để vẫn trúng cache prefix 2K-4K khi chat dài 15K-25K
CACHE_MIN="${CACHE_MIN:-128}"              # tối thiểu 128 token trùng để kích hoạt tái sử dụng cache
SLOT_SAVE_PATH="${SLOT_SAVE_PATH:-$HOME/qwen4_cache}"
AUTO_RESTORE="${AUTO_RESTORE:-1}"          # tự nạp lại prefix sau khi server sẵn sàng (1=bật, 0=tắt)
AUTO_RESTORE_PREFIX="${AUTO_RESTORE_PREFIX:-opencode}" # tên file trong SLOT_SAVE_PATH (không kèm .bin)

BIN="$HOME/ik_llama_qwen4/build/bin/llama-server"
ART="$HOME/qwen4_artifacts"
MODEL="${MODEL_PATH:-$HOME/models/Qwen4-35B-A3B-abliterated-v1.0-MIX-Q4_K-00001-of-00002.gguf}"

mkdir -p "$SLOT_SAVE_PATH"

if [[ ! -x "$BIN" ]]; then
  echo "[LỖI] Không tìm thấy binary: $BIN" >&2
  exit 1
fi
if [[ ! -f "$MODEL" ]]; then
  echo "[LỖI] Không tìm thấy model: $MODEL" >&2
  exit 1
fi
if [[ ! -f "$ART/scr512.bin" ]]; then
  echo "[LỖI] Không tìm thấy artifacts tại: $ART" >&2
  exit 1
fi

# Dọn page cache cũ nếu cần để tránh tụt tốc độ decode do RAM bị chiếm
echo "=== Trạng thái RAM trước khi chạy ==="
free -h
if [[ "$DROP_CACHES" == "1" ]]; then
  BUFF_MIB=$(free -m | awk '/^Mem:/ {print $6}')
  AVAIL_MIB=$(free -m | awk '/^Mem:/ {print $7}')
  if (( BUFF_MIB > 2048 || AVAIL_MIB < 22000 )); then
    echo "[RAM] Phát hiện buff/cache=${BUFF_MIB}MiB, available=${AVAIL_MIB}MiB -> thử drop_caches..."
    if sudo -n true 2>/dev/null; then
      sync && echo 3 | sudo tee /proc/sys/vm/drop_caches >/dev/null
      echo "[RAM] Đã dọn cache thành công:"
      free -h
    else
      echo "[CẢNH BÁO] Cần mật khẩu sudo để drop_caches (hoặc chạy: wsl --shutdown từ Windows)."
      echo "           Đang chạy thử với sudo (bấm Ctrl+C để bỏ qua nếu muốn):"
      sync && echo 3 | sudo tee /proc/sys/vm/drop_caches >/dev/null || true
      free -h
    fi
  fi
fi

ENVV=(
  LLAMA_DN_S0_FUSE=1
  LLAMA_DN_REPLAY=1
  LLAMA_DN_NTCOPY=1
  LLAMA_HC_NTCOPY=1
  LLAMA_DRAFT_HEAD_ROWS="$ART/py65536.txt"
  LLAMA_DRAFT_HEAD_DYNAMIC=1
  LLAMA_DRAFT_HEAD_MAX=73728
  LLAMA_DRAFT_SPARSE=1
  LLAMA_DRAFT_SPARSE_UPD=1
  LLAMA_DRAFT_LR="$ART/dbasis256.bin"
  LLAMA_DRAFT_LR_G=10
  LLAMA_HEAD_LR="$ART/scr512.bin"
  LLAMA_HEAD_LR_K=256
  LLAMA_HEAD_LR_G=12
  LLAMA_GRAPH_SLOTS=6
  LLAMA_GREEDY_AVX2=1
  LLAMA_LOGITS_ALIAS=1
  LLAMA_MASK_VIS=1
  LLAMA_ROUTER_BF16=1
  LLAMA_RTR_VIEWS=1
  LLAMA_Q5R4_1MADD=1
)

if [[ "$SKIP_RTR" == "1" ]]; then
  ENVV+=("LLAMA_RTR_SKIP=_exps,blk.40.")
fi

echo "=== Khởi chạy Qwen4 llama-server ==="
echo "URL     : http://${HOST}:${PORT}"
echo "Model   : $MODEL"
echo "Threads : $THREADS | Ctx: $CTX | MaxOut: $N_PREDICT | MTP n_max: $MTP_N_MAX | SkipRtr: $SKIP_RTR"
echo "Cache   : ram=${CACHE_RAM}MiB | sim=${CACHE_SIM} | min=${CACHE_MIN} | slot-dir=$SLOT_SAVE_PATH"

# Tự động nạp lại prefix đã lưu (ví dụ opencode.bin) ngay khi server sẵn sàng
# Chạy nền & ghi log riêng để không làm nhiễu màn hình TUI.
PREFIX_FILE="${SLOT_SAVE_PATH}/${AUTO_RESTORE_PREFIX}.bin"
if [[ "$AUTO_RESTORE" == "1" && -f "$PREFIX_FILE" ]]; then
  echo "Prefix  : auto-restore ${PREFIX_FILE} sau khi /health OK"
  (
    exec >/tmp/qwen4-prefix-restore.log 2>&1
    echo "[$(date '+%F %T')] Waiting for http://${HOST}:${PORT}/health ..."
    for _ in $(seq 1 120); do
      if curl -fsS --max-time 1 "http://${HOST}:${PORT}/health" >/dev/null 2>&1; then
        echo "[$(date '+%F %T')] Restoring ${AUTO_RESTORE_PREFIX}.bin into slot 0..."
        curl -sS --max-time 30 -X POST \
          -H "Content-Type: application/json" \
          -d "{\"filename\":\"${AUTO_RESTORE_PREFIX}.bin\"}" \
          "http://${HOST}:${PORT}/slots/0?action=restore" || true
        echo ""
        exit 0
      fi
      sleep 1
    done
    echo "[$(date '+%F %T')] Timeout waiting for /health"
  ) &
fi

exec env "${ENVV[@]}" "$BIN" \
  --host "$HOST" --port "$PORT" \
  -m "$MODEL" \
  --jinja -np 1 -dple \
  -c "$CTX" -n "$N_PREDICT" -ctk q8_0 -ctv q8_0 \
  -t "$THREADS" -tb "$THREADS" \
  -mtprot q2_K \
  --spec-type "mtp:n_max=$MTP_N_MAX" \
  --cache-ram "$CACHE_RAM" \
  --cache-ram-similarity "$CACHE_SIM" \
  --cache-ram-n-min "$CACHE_MIN" \
  --slot-save-path "$SLOT_SAVE_PATH" \
  -rtr --metrics \
  "$@"
