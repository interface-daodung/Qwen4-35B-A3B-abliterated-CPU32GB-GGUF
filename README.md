# Qwen4-35B-A3B-abliterated — Bản tối ưu CPU 32GB + WSL2 + Embedded ANSI TUI

![CPU-only](https://img.shields.io/badge/CPU--only-AVX2%20%2F%20AVX512-blue) ![Context](https://img.shields.io/badge/Context-48K%20(49152)-purple) ![RAM](https://img.shields.io/badge/RAM-32%20GB-green) ![Quant](https://img.shields.io/badge/GGUF-MIX--Q4__K-yellow) ![TUI](https://img.shields.io/badge/TUI-Embedded%20Zero--HTTP-cyan)

Chạy mô hình **Qwen4-35B-A3B MoE (35 tỷ tham số, ~3B active/token)** hoàn toàn bằng **CPU (không cần GPU rời)** trên máy 32 GB RAM với ngữ cảnh **48K tokens**, tích hợp sẵn giao diện giám sát thời gian thực **`LLM Monitor (CPU)` (`--tui`)** nhúng thẳng vào bên trong tiến trình C++ `llama-server`.

![Decode chart](chart.svg)

---

## Điểm nổi bật của bản Fork này (`feat/wsl-embedded-tui`)

1. **Giao diện TUI nhúng trực tiếp vào `llama-server` (`--tui` — Zero-HTTP, Zero-Hook):**
   - Không dùng trình đọc log hay gọi REST API ngoài: luồng giao diện đọc trực tiếp các biến `std::atomic` lock-free ngay trong vòng lặp decode của `server-context.cpp`.
   - Đọc thông số phần cứng Linux (`/proc/stat`, `/proc/meminfo`, `/proc/vmstat`, `/proc/diskstats`) với chi phí cực nhẹ chỉ **`0.101 ms/lần đọc` (~`0.04%` của 1 luồng CPU ở tần số 4 Hz)** — không làm tụt tốc độ sinh token.
   - **Thích ứng thông minh WSL2 / Native Linux:** Trên Linux thuần có cảm biến RAPL/hwmon sẽ tự hiện `CPU Power (W)` và `CPU Temp (°C)`. Trên WSL2 (nơi nhân ảo không phơi cảm biến nhiệt/điện), giao diện tự động chuyển sang 2 thẻ chẩn đoán thực chiến nhất của LLM: **`MTP Accept %`** (tỷ lệ đoán trúng Speculative Decoding) và **`Cache Hit %`** (tỷ lệ tái sử dụng KV/Prompt Cache).
   - **Thoát tức thì (`< 1.7 giây`):** Tự khôi phục màn hình terminal trước khi giải phóng vùng nhớ 28 GiB repacked tensors.
2. **Tự động hóa trọn gói 1 lệnh (`Makefile` đa nền tảng + thư mục PowerShell `ps/`):**
   - Tự kiểm tra và cài đặt **WSL2 (`Ubuntu-24.04`)** nếu máy Windows mới chưa có.
   - Tự cấu hình `%USERPROFILE%\.wslconfig` (`memory=28GB`, `swap=8GB`) và bật chế độ nguồn **High performance** trên Windows.
   - Tự tải weights + 3 runtime artifacts, chốt đúng commit gốc `ik_llama.cpp` (`bc40f75d`), áp nối tiếp 2 bản patch (`0001` + `0002`), biên dịch `-DGGML_NATIVE=ON` và tạo launcher tự dọn `drop_caches`.
3. **Kho lưu trữ đóng băng hoàn toàn (100% độc lập):**
   - Toàn bộ weights (`30.4 GB`), runtime artifacts, engine C++ và các bản patch đã được sao lưu độc lập trên tài khoản cá nhân để giữ nguyên độ ổn định dài hạn.

---

## Giao diện `LLM Monitor (CPU)` (`--tui`)

```text
┌───────────────────────────────────────────────────────────────────────────────────────────────────────────────────┐
│                                                LLM Monitor (CPU)                                                  │
├───────────────────────────────────────────────────────────────────────────────────────────────────────────────────┤
│ LLM Overview   http://127.0.0.1:8080     qwen4-35b-a3b-mix-q4_k 48K   ● Generating a reply · 33%   [LIVE]         │
├───────────────────────────────────────────────────────────────────────────────────────────────────────────────────┤
│ Model state   Idle   Reading   [Generating]   Queued   Error                 1,024 / 3,072 tokens · 33%           │
│ ██████████████████████████████████████░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░ │
│                                                                                                                   │
│ ┌─ Speed ───────────────────┐ ┌─ CPU Load ────────────────┐ ┌─ MTP Accept ──────────────┐ ┌─ Cache Hit ──────────┐│
│ │ 21.8 tok/s                │ │ 88 %                      │ │ 77.3 %                    │ │ 74.3 %               ││
│ │ prefill 48.4 t/s          │ │ 8 cores · 14/16 thr       │ │ 75/97 draft (n_max=6)     │ │ 104 / 140 prompt tok ││
│ │ ▂▃▅▆▇▆▇▇▆▇▇▆▇             │ │ █████████████████████░░░  │ │ ██████████████████░░░░░░  │ │ █████████████████░░░ ││
│ └───────────────────────────┘ └───────────────────────────┘ └───────────────────────────┘ └──────────────────────┘│
│                                                                                                                   │
│ ┌─ System RAM ──────────────┐ ┌─ KV Cache (Context) ──────┐ ┌─ Swap / Pagefile ─────────┐ ┌─ Disk I/O ───────────┐│
│ │ 20.1 / 28.0 GB            │ │ 1,164 / 49,152 tok (2%)   │ │ 0.0 MB/s  (Safe)          │ │ Read:  4.2 MB/s      ││
│ │ 71% used · 7.9 GB avail   │ │ 1.3 GB allocated          │ │ In: 0 · Out: 0 · Flt: 0   │ │ Write: 0.0 MB/s      ││
│ │ █████████████████░░░░░░░  │ │ █░░░░░░░░░░░░░░░░░░░░░░░  │ │ ░░░░░░░░░░░░░░░░░░░░░░░░  │ │ ▂▃▄▂▃▂▁▂▃▂▁          ││
│ └───────────────────────────┘ └───────────────────────────┘ └───────────────────────────┘ └──────────────────────┘│
│                                                                                                                   │
│ ┌─ Context fill ─────────────────────────────┐  ┌─ Current Request / Queue (Single User) ───────────────────────┐ │
│ │ 1.2K / 48K   2%                            │  │ STATUS    PROMPT      REUSED     OUTPUT    TPS     DURATION   │ │
│ │ █░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░ │  │ Running   140         104        1,024     21.8    00m 47s    │ │
│ │                                            │  │ ██████████░░░░░░░░░░░░░░░░░░░░  33% done                      │ │
│ │ System RAM Cache: 2.1 GB                   │  ├───────────────────────────────────────────────────────────────┤ │
│ │ CPU Threads Active: 14 / 16                │  │ Recent Requests (History)                                     │ │
│ │                                            │  │ 20:15:42  Done      140     104    100   19.9   5.8 s         │ │
│ │                                            │  │ 20:15:31  Done      109       0    120   22.3   7.6 s         │ │
│ └────────────────────────────────────────────┘  └───────────────────────────────────────────────────────────────┘ │
│                                                                                                                   │
│ Space freeze   r refresh   t theme   b open in browser   ? help   q quit                                          │
└───────────────────────────────────────────────────────────────────────────────────────────────────────────────────┘
```

### Phím tắt điều khiển TUI
| Phím | Chức năng |
|---|---|
| `Space` | Đóng băng (`[FROZEN]`) / Tiếp tục cập nhật màn hình (`[LIVE]`) để soi số liệu |
| `r` | Vẽ lại toàn bộ khung giao diện ngay lập tức |
| `t` | Đổi bảng màu giao diện (`Cyan` → `Green` → `Amber`) |
| `b` | Mở địa chỉ Web UI của `llama-server` trên trình duyệt mặc định |
| `?` | Bật/tắt bảng hướng dẫn phím tắt & đường dẫn file log ngầm (`/tmp/qwen4-server.log`) |
| `q` / `Ctrl+C` | Khôi phục terminal và tắt server ngay lập tức |

---

## Cài đặt & Khởi chạy tự động (Chỉ 1 lệnh)

Đầu tiên, tải kho cấu hình này về máy:

```bash
git clone -b feat/wsl-embedded-tui https://github.com/interface-daodung/Qwen4-35B-A3B-abliterated-CPU32GB-GGUF.git
cd Qwen4-35B-A3B-abliterated-CPU32GB-GGUF
```

### Cách 1: Dùng `Makefile` (chạy được trực tiếp trên cả Windows lẫn Linux / WSL2)

```powershell
# Làm tự động toàn bộ từ A -> Z:
# (Tự cài WSL2 nếu chưa có -> Cài công cụ -> Tải 30.4GB model -> Áp 2 patch -> Build -> Mở TUI)
make all
```

Các lệnh `make` thành phần:

| Lệnh | Công dụng |
|---|---|
| `make all` | Chạy trọn gói từ đầu đến cuối rồi mở giao diện TUI |
| `make setup` | Cài đặt, tải model và biên dịch sẵn sàng (không mở TUI ngay) |
| `make wsl` | Kiểm tra / tự cài WSL2 (`Ubuntu-24.04`), tạo `.wslconfig` (`28GB` RAM) & bật `High performance` |
| `make deps` | Cài `build-essential`, `cmake`, `git`, `curl` và `hf` CLI bên trong Linux/WSL |
| `make download` | Tải 2 file GGUF (`~/models/`) + 3 file artifacts (`~/qwen4_artifacts/`) từ Hugging Face |
| `make config` | Đồng bộ bộ patch & script vào `~/qwen4-cfg` |
| `make build` | Clone `ik_llama.cpp` (`bc40f75d`), áp patch `0001` + `0002`, build `llama-server` & cài `~/run-qwen4.sh` |
| `make status` | Kiểm tra sức khỏe toàn hệ thống (Windows + WSL2 + RAM + Weights + Binary) |
| `make verify` | Kiểm tra mã băm SHA256 của 2 file GGUF và 3 file artifacts |
| `make tui` | Khởi chạy server kèm giao diện giám sát `LLM Monitor (CPU)` (`~/run-qwen4.sh --tui`) |
| `make run` | Khởi chạy server ở chế độ nền không TUI (headless) |

### Cách 2: Dùng PowerShell `ps\` (dành cho máy Windows mới tinh chưa có `make.exe`)

Mở PowerShell tại thư mục repo:

```powershell
# Cài đặt trọn gói từ A -> Z và mở TUI ngay khi hoàn tất
powershell -ExecutionPolicy Bypass -File .\ps\setup-all.ps1 -RunTui

# Kiểm tra trạng thái toàn hệ thống
powershell -ExecutionPolicy Bypass -File .\ps\status.ps1

# Mở Qwen4 TUI hằng ngày (hỗ trợ tùy chỉnh tham số)
powershell -ExecutionPolicy Bypass -File .\ps\start-tui.ps1 -Port 8080 -Threads 14 -Ctx 133120 -NPredict 10240 -MtpMax 6
```

*(Bạn cũng có thể gõ thẳng lệnh ngắn **`llmtop`** ở bất kỳ cửa sổ PowerShell / Git Bash / WSL / `Win + R` nào sau khi cài xong, hoặc nhấp đúp vào `scripts\start-qwen4-tui.cmd`).*

### Lệnh tắt toàn cục `llmtop` (sau khi chạy `make setup` hoặc `make cli`)
```powershell
llmtop                  # Mở ngay Qwen4 server (WSL2) kèm giao diện TUI
llmtop status           # Kiểm tra nhanh RAM, Weights, Artifacts & Binary
llmtop --headless       # Chạy server chế độ nền (không mở TUI)
llmtop --port 18500     # Đổi cổng hoặc truyền thêm cờ bất kỳ của llama-server
```

---

## Tùy chỉnh tham số lúc chạy (`~/run-qwen4.sh`)

Script `~/run-qwen4.sh` tự động kiểm tra bộ nhớ đệm Linux và chạy `drop_caches` nếu `buff/cache > 2 GiB` hoặc `available < 22 GiB` trước khi nạp model để tránh hiện tượng thiếu RAM làm tụt tốc độ decode. Có thể ghi đè nhanh qua biến môi trường:

```bash
PORT=18500 THREADS=14 CTX=133120 N_PREDICT=10240 MTP_N_MAX=6 ~/run-qwen4.sh --tui
```

| Biến môi trường | Mặc định | Ý nghĩa |
|---|---:|---|
| `HOST` | `127.0.0.1` | Địa chỉ lắng nghe HTTP API |
| `PORT` | `8080` | Cổng HTTP OpenAI-compatible (`/v1/chat/completions`) |
| `THREADS` | `14` | Số luồng CPU chạy suy luận (để chừa 2 luồng cho OS & TUI trên CPU 16 luồng) |
| `CTX` | `133120` | Tổng slot ngữ cảnh (~130K, dư vùng đệm an toàn cho client 100K input + 10K output) |
| `N_PREDICT` | `10240` | Giới hạn output mặc định 10K (ưu tiên `max_tokens` của client nếu nhỏ hơn) |
| `MTP_N_MAX` | `6` | Số token dự đoán tối đa mỗi bước Multi-Token Prediction (`mtp:n_max=6`) |
| `SKIP_RTR` | `1` | Bật `LLAMA_RTR_SKIP=_exps,blk.40.` giảm ~15s thời gian nạp và giữ nguyên layout expert |
| `DROP_CACHES` | `1` | Tự động giải phóng page cache cũ nếu RAM trống trong WSL thấp hơn ngưỡng an toàn |

---

## Nguyên lý kỹ thuật: Vì sao 35B chạy nhanh được trên CPU 32GB RAM?

### 1. Kiến trúc lai `qwen4exp` (40 lớp chính + 1 lớp MTP `blk.40`)
- **MoE thưa (Sparse MoE):** Mỗi lớp có 256 routed experts + 1 shared expert, nhưng mỗi token chỉ kích hoạt **8 experts (~3B tham số tính toán thực tế trên tổng ~35B)**.
- **Hybrid Attention (30 lớp Gated DeltaNet + 10 lớp Softmax Attention):** Chỉ có 10 lớp chú ý đầy đủ (cộng 1 lớp MTP) cần lưu KV Cache; 30 lớp còn lại dùng trạng thái hồi quy tuyến tính chi phí hằng số. Nhờ vậy **KV Cache `q8_0` ở ngữ cảnh 48K chỉ tốn ~0.6 GiB RAM** (thay vì hàng chục GB như Transformer truyền thống).
- **Bảng nhúng n-gram PLE (`11.52 GB`, nằm ở shard 2):** Tra cứu theo băm trigram cho từng token.

### 2. Công thức lượng tử hóa `MIX-Q4_K` (bắt buộc dùng `ik_llama.cpp`)
- Phối hợp `Q4_K` (37%), `IQ4_XS` (35%), `IQ3_K` (28%, trung bình ~4.06 bpw cho experts), `Q5_K` cho lớp MTP & `token_embd`, và `IQ4_NL` cho bảng PLE.
- Kiểu lượng tử **`IQ3_K`** là nhân SIMD đặc chủng của `ik_llama.cpp` — **`llama.cpp` gốc không thể đọc file GGUF này**.

### 3. Sáu kỹ thuật tối ưu sát phần cứng trong bản Patch `0001`
- **Deferred PLE (`-dple`):** Không nạp 11.52 GB bảng PLE vào RAM mà giữ `mmap` trên SSD ext4, chỉ đọc đúng các hàng mà prompt băm trúng qua page cache.
- **Run-time Repack có chọn lọc (`-rtr` + `LLAMA_RTR_SKIP=_exps,blk.40.`):** Chỉ sắp xếp lại bộ nhớ cho phần thân đặc (dense trunk ~18 GiB), bỏ qua bước repack vô ích trên các routed experts và lớp MTP.
- **MTP Self-Speculation (`--spec-type mtp:n_max=6 -mtprot q2_K`):** Lớp `blk.40` tự đoán trước tới 6 token nháp bằng đầu ra nén `Q2_K` trên tập từ vựng nóng (`py65536.txt`) qua bộ lọc hạng thấp (`dbasis256.bin`), sau đó mô hình chính kiểm chứng gộp trong 1 batch (tốc độ thực tế đạt tỷ lệ chấp nhận ~67%–78%).
- **Guarded Low-Rank Output Head (`scr512.bin`):** Ước lượng nhanh toàn bộ 248.320 logits bằng màn lọc 4-bit để chỉ tính chính xác các ứng viên dẫn đầu mà vẫn đảm bảo kết quả greedy khớp tuyệt đối (bit-exact argmax).
- **DeltaNet State Replay & Non-temporal Copy (`LLAMA_DN_REPLAY=1`, `*_NTCOPY=1`):** Cuộn ngược trạng thái DeltaNet cực nhanh khi token nháp bị từ chối và ghi thẳng không làm bẩn bộ nhớ đệm L3 của CPU.

### 4. Phân bổ bộ nhớ trên máy 32 GB RAM (cấu hình WSL2 `28GB`)
| Thành phần | Dung lượng trên đĩa / RAM |
|---|---:|
| Tổng dung lượng trên ổ cứng (Shard 1 + Shard 2) | `18.84 + 11.52 = 30.36 GB` |
| Vùng thân mô hình thường trú trong RAM (Shard 1) | `~17.96 GiB` |
| Bảng PLE (`-dple`, ánh xạ file `mmap` qua page cache) | `10.73 GiB mapped` (chỉ chiếm vài GB RAM thực) |
| KV Cache 48K (`q8_0`, mô hình chính + lớp MTP) | `~0.61 GiB` |
| Bộ đệm tính toán (Compute buffers + Prompt cache) | `~0.7 – 1.5 GiB` |

---

## Số liệu Benchmark thực tế

| Cấu hình phần cứng | Thời gian nạp | Prefill (Đọc prompt) | Decode (Sinh token) | Ghi chú |
|---|---:|---:|---:|---|
| **Intel Core i7-11800H** (8C/16T, AVX-512, 32GB **DDR4-2667**, WSL2 Ubuntu 24.04 ext4) | **39.3 – 40.8 s** | **46.4 – 48.4 tok/s** | **18.7 – 22.3 tok/s** | `-t 14`, `mtp:n_max=6`, `SkipRtr`, TUI bật sẵn |
| Intel Core i7-11800H (cùng máy trên, chạy trực tiếp trên Windows 11 NTFS) | 57.2 s | 41.0 tok/s | ~18.5 tok/s | WSL2 ext4 nạp nhanh hơn 29% & prefill nhanh hơn 18% |
| AMD Ryzen 7 4800U (8C/16T, AVX2, 32GB **DDR4-3200**, Linux native, 16W–25W) *(tham chiếu gốc)* | — | 41.8 – 52.2 tok/s | 23.6 – 28.7 tok/s | Băng thông RAM 3200 MHz cao hơn ~20% so với 2667 MHz |

---

## Danh mục Kho lưu trữ đóng băng & Cấu trúc Repo

### 3 Kho lưu trữ gốc của dự án
- **Weights & Runtime Artifacts (`30.4 GB`):** [`Dao-Dung/Qwen4-35B-A3B-abliterated-CPU32GB-GGUF`](https://huggingface.co/Dao-Dung/Qwen4-35B-A3B-abliterated-CPU32GB-GGUF)
- **Engine C++ gốc (`bc40f75d`):** [`interface-daodung/ik_llama.cpp`](https://github.com/interface-daodung/ik_llama.cpp)
- **Bộ Patch + TUI + Tự động hóa Makefile/PS:** [`interface-daodung/Qwen4-35B-A3B-abliterated-CPU32GB-GGUF` (`feat/wsl-embedded-tui`)](https://github.com/interface-daodung/Qwen4-35B-A3B-abliterated-CPU32GB-GGUF/tree/feat/wsl-embedded-tui)

### Cấu trúc tệp trong Repo này
- `Makefile`: Tệp điều phối cài đặt, tải model, patch, build và mở TUI cho cả Windows & Linux/WSL2.
- `ps/`: Bộ script PowerShell tự động cài đặt WSL2 (`install-wsl.ps1`), cài trọn gói (`setup-all.ps1`), kiểm tra hệ thống (`status.ps1`) và mở nhanh TUI (`start-tui.ps1`).
- `patches/0001-qwen4-stack-vs-ik_llama-bc40f75.patch`: Bản vá kiến trúc `qwen4exp`, MTP, `-dple`, `-rtr` và low-rank head trên nền `ik_llama.cpp` `bc40f75d`.
- `patches/0002-feat-server-embed-zero-HTTP-ANSI-TUI-monitor-with-MT.patch`: Bản vá nhúng giao diện `LLM Monitor (CPU)` (`server-telemetry.h`, `server-sysinfo.*`, `server-tui.*`) vào `llama-server`.
- `scripts/run-qwen4-wsl.sh`: Script khởi chạy chuẩn trong WSL2 kèm cơ chế tự kiểm tra & dọn `drop_caches`.
- `scripts/start-qwen4-tui.cmd` & `scripts/start-qwen4-tui.sh`: Launcher mở nhanh TUI từ Windows.
- `scripts/verify.sh` & `SHA256SUMS`: Công cụ đối chiếu mã băm toàn vẹn dữ liệu.
- `README.en.md`: Tài liệu tiếng Anh nguyên bản từ repo upstream.

---

## Kết nối API (Chuẩn OpenAI-compatible)

Khi server đang chạy (dù ở chế độ `--tui` hay headless), endpoint tương thích OpenAI luôn mở sẵn tại:
- **Base URL:** `http://127.0.0.1:8080/v1`
- **Chat Completions:** `http://127.0.0.1:8080/v1/chat/completions`

Ví dụ gọi thử bằng `curl`:
```bash
curl http://127.0.0.1:8080/v1/chat/completions \
  -H "Content-Type: application/json" \
  -d '{
    "model": "qwen4",
    "messages": [{"role": "user", "content": "Viết hàm quicksort bằng C++20 ngắn gọn."}],
    "temperature": 0
  }'
```

---

## Bản quyền (License)

- **Mã nguồn & các bản vá (`patches/`, `Makefile`, `ps/`, `scripts/`):** Giấy phép **MIT** (xem [`LICENSE`](LICENSE) và [`NOTICE`](NOTICE), giữ nguyên thông tin bản quyền của `ggml`, `llama.cpp`, `ik_llama.cpp` và `samupitto`).
- **Trọng số mô hình (GGUF Weights):** **Apache-2.0** (theo thẻ mô hình trên Hugging Face).
