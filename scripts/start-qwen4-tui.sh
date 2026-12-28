#!/usr/bin/env bash
# Khởi chạy Qwen4 llama-server kèm giao diện TUI nhúng trực tiếp trong WSL2.
# Có thể gọi từ Git Bash trên Windows (./start-qwen4-tui.sh) hoặc trực tiếp trong WSL.
set -euo pipefail

if grep -qiE "(microsoft|wsl)" /proc/version 2>/dev/null; then
  exec "$HOME/run-qwen4.sh" --tui "$@"
else
  exec wsl.exe -d Ubuntu-24.04 -- bash -lc "~/run-qwen4.sh --tui $*"
fi
