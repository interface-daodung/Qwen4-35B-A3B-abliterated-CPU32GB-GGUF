@echo off
REM Khoi chay Qwen4 llama-server kem giao dien LLM Monitor (CPU) TUI trong WSL2
wsl.exe -d Ubuntu-24.04 -- bash -lc "~/run-qwen4.sh --tui %*"
