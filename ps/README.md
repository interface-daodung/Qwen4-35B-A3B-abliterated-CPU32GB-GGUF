# Tự động hóa cài đặt & chạy Qwen4-35B-A3B (WSL2 + Embedded ANSI TUI)

Bạn không cần nhớ chuỗi lệnh dài nữa. Có **2 cách chạy** tương đương nhau (dùng `make` hoặc dùng PowerShell `ps\`):

## Cách 1: Dùng `Makefile` (chạy được trên cả Windows lẫn Linux / WSL2)

```powershell
# Cài đặt trọn gói từ A -> Z (tự cài WSL2 nếu chưa có -> tải model -> áp patch -> build -> mở TUI)
make all

# Chỉ cài đặt & build sẵn (không tự bật TUI ngay)
make setup

# Chỉ kiểm tra / cài đặt WSL2 + mở 28GB RAM (.wslconfig) + bật High Performance
make wsl

# Kiểm tra trạng thái toàn bộ hệ thống (Windows + WSL2 + Model + Binary)
make status

# Mở giao diện LLM Monitor (CPU) TUI
make tui
```

## Cách 2: Dùng PowerShell `ps\` (chạy ngay trên máy Windows mới tinh chưa có `make`)

Mở PowerShell tại thư mục gốc của repo:

```powershell
# Cài đặt trọn gói từ A -> Z (thêm -RunTui nếu muốn mở TUI ngay khi xong)
powershell -ExecutionPolicy Bypass -File .\ps\setup-all.ps1

# Kiểm tra trạng thái toàn hệ thống
powershell -ExecutionPolicy Bypass -File .\ps\status.ps1

# Khởi chạy Qwen4 TUI hằng ngày (có thể tùy biến -Port 8080 -Threads 14 -Ctx 133120 -NPredict 10240 -MtpMax 6)
powershell -ExecutionPolicy Bypass -File .\ps\start-tui.ps1
```
