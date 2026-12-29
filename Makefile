# ==============================================================================
# Qwen4-35B-A3B (CPU 32GB + Embedded ANSI TUI) — Cross-Platform Makefile
# Chạy trực tiếp được từ cả Windows (PowerShell / CMD) lẫn Linux / WSL2!
# ==============================================================================

HF_REPO       ?= Dao-Dung/Qwen4-35B-A3B-abliterated-CPU32GB-GGUF
CFG_REPO      ?= https://github.com/interface-daodung/Qwen4-35B-A3B-abliterated-CPU32GB-GGUF.git
CFG_BRANCH    ?= feat/wsl-embedded-tui
ENGINE_REPO   ?= https://github.com/interface-daodung/ik_llama.cpp.git
ENGINE_COMMIT ?= bc40f75d

WSL_DISTRO    ?= Ubuntu-24.04
WSL_MEM       ?= 28GB
WSL_SWAP      ?= 8GB
FORCE         ?= 0

.DEFAULT_GOAL := help
.PHONY: help wsl cli deps download config build verify status tui run setup all

# ==============================================================================
# NHÁNH WINDOWS: Tự cài/cấu hình WSL2 và ủy quyền lệnh Make vào bên trong WSL2
# ==============================================================================
ifeq ($(OS),Windows_NT)

SHELL := powershell.exe
.SHELLFLAGS := -NoProfile -ExecutionPolicy Bypass -Command

PS_DIR := $(patsubst %/,%,$(dir $(abspath $(lastword $(MAKEFILE_LIST)))))/ps

help:
	@Write-Host ""
	@Write-Host "=== Qwen4-35B-A3B (WSL2 + Embedded TUI) Automation ===" -ForegroundColor Cyan
	@Write-Host "  make all        : Chay tron goi A->Z (Cai WSL -> Deps -> Download -> Patch & Build -> Mo TUI)"
	@Write-Host "  make setup      : Cai dat & build xong xuoi (khong tu mo TUI)"
	@Write-Host "  make wsl        : Kiem tra / tu cai WSL2 ($(WSL_DISTRO)), .wslconfig ($(WSL_MEM) RAM) & High Performance"
	@Write-Host "  make cli        : Cai lenh tat toan cuc 'llmtop' cho PowerShell / Win+R / Git Bash / WSL"
	@Write-Host "  make deps       : Cai goi build C++ (cmake, g++, git) & hf CLI trong WSL"
	@Write-Host "  make download   : [Buoc 1] Tai 2 shard GGUF + 3 file artifacts tu $(HF_REPO)"
	@Write-Host "  make config     : [Buoc 2] Clone/cap nhat bo patch & script ($(CFG_BRANCH)) vao ~/qwen4-cfg"
	@Write-Host "  make build      : [Buoc 3+4a] Clone ik_llama.cpp ($(ENGINE_COMMIT)), ap 2 patch, build llama-server"
	@Write-Host "  make verify     : Kiem tra SHA256 cua 2 file GGUF va 3 file artifacts"
	@Write-Host "  make status     : Kiem tra trang thai toan bo he thong (Windows + WSL2 + Model + Binary)"
	@Write-Host "  make tui        : [Buoc 4b] Khoi chay Qwen4 voi giao dien TUI (~/run-qwen4.sh --tui)"
	@Write-Host "  make run        : Khoi chay Qwen4 server che do headless (khong TUI)"
	@Write-Host ""
	@Write-Host "  (Neu may Windows moi chua co lenh 'make', chay: .\ps\setup-all.ps1)" -ForegroundColor Yellow
	@Write-Host ""

wsl:
	@& "$(PS_DIR)/install-wsl.ps1" -Distro "$(WSL_DISTRO)" -Memory "$(WSL_MEM)" -Swap "$(WSL_SWAP)"

cli:
	@& "$(PS_DIR)/install-cli.ps1" -Distro "$(WSL_DISTRO)"

deps download config build verify tui run:
	@& "$(PS_DIR)/wsl-make.ps1" -Distro "$(WSL_DISTRO)" -Target "$@" -Force "$(FORCE)" -HfRepo "$(HF_REPO)" -CfgRepo "$(CFG_REPO)" -CfgBranch "$(CFG_BRANCH)" -EngineRepo "$(ENGINE_REPO)" -EngineCommit "$(ENGINE_COMMIT)"

status:
	@& "$(PS_DIR)/status.ps1" -Distro "$(WSL_DISTRO)"

setup: wsl
	@& "$(PS_DIR)/wsl-make.ps1" -Distro "$(WSL_DISTRO)" -Target "setup" -Force "$(FORCE)" -HfRepo "$(HF_REPO)" -CfgRepo "$(CFG_REPO)" -CfgBranch "$(CFG_BRANCH)" -EngineRepo "$(ENGINE_REPO)" -EngineCommit "$(ENGINE_COMMIT)"
	@& "$(PS_DIR)/install-cli.ps1" -Distro "$(WSL_DISTRO)"

all: setup tui

# ==============================================================================
# NHÁNH LINUX / WSL2: Thực thi trực tiếp các bước cài đặt, tải, patch, build, TUI
# ==============================================================================
else

SHELL := /usr/bin/env bash
.SHELLFLAGS := -euo pipefail -c

MODELS_DIR    := $(HOME)/models
ART_DIR       := $(HOME)/qwen4_artifacts
PACK_DIR      := $(HOME)/qwen4-pack
CFG_DIR       := $(HOME)/qwen4-cfg
ENGINE_DIR    := $(HOME)/ik_llama_qwen4
LAUNCHER      := $(HOME)/run-qwen4.sh
MKFILE_DIR    := $(patsubst %/,%,$(dir $(abspath $(lastword $(MAKEFILE_LIST)))))

SHARD1        := $(MODELS_DIR)/Qwen4-35B-A3B-abliterated-v1.0-MIX-Q4_K-00001-of-00002.gguf
SHARD2        := $(MODELS_DIR)/Qwen4-35B-A3B-abliterated-v1.0-MIX-Q4_K-00002-of-00002.gguf

help:
	@echo ""
	@echo "=== Qwen4-35B-A3B (Linux / WSL2 + Embedded TUI) Automation ==="
	@echo "  make all        : Chạy trọn gói A->Z (deps -> download -> config -> build -> tui)"
	@echo "  make setup      : Chạy deps -> download -> config -> build (không mở TUI)"
	@echo "  make deps       : Cài đặt cmake, build-essential, git, curl và hf CLI"
	@echo "  make download   : [Bước 1] Tải weights + 3 file artifacts từ $(HF_REPO)"
	@echo "  make config     : [Bước 2] Tải bộ patch + script nhánh $(CFG_BRANCH) vào $(CFG_DIR)"
	@echo "  make build      : [Bước 3+4a] Tải ik_llama.cpp ($(ENGINE_COMMIT)), áp 2 patch & build llama-server"
	@echo "  make verify     : Kiểm tra SHA256 của 2 file GGUF và 3 file artifacts"
	@echo "  make status     : Kiểm tra trạng thái RAM, công cụ, model, artifacts và binary"
	@echo "  make tui        : [Bước 4b] Chạy $(LAUNCHER) --tui"
	@echo "  make run        : Chạy $(LAUNCHER) (headless server)"
	@echo ""

wsl:
	@echo "[OK] Đang chạy trực tiếp bên trong môi trường Linux / WSL2."

cli:
	@SRC_CFG="$(CFG_DIR)"; \
	[[ -f "$$SRC_CFG/scripts/llmtop-wsl.sh" ]] || SRC_CFG="$(MKFILE_DIR)"; \
	mkdir -p "$$HOME/.local/bin"; \
	tr -d '\r' < "$$SRC_CFG/scripts/llmtop-wsl.sh" > "$$HOME/.local/bin/llmtop"; \
	chmod +x "$$HOME/.local/bin/llmtop"; \
	if ! grep -q '\.local/bin' "$$HOME/.bashrc" 2>/dev/null; then \
		printf '\nexport PATH="$$HOME/.local/bin:$$PATH"\n' >> "$$HOME/.bashrc"; \
	fi; \
	echo "[OK] Đã cài lệnh 'llmtop' tại $$HOME/.local/bin/llmtop"

deps:
	@echo "=== [0/4] Kiểm tra & cài đặt công cụ build + Hugging Face CLI ==="
	@NEED_APT=0; \
	for cmd in git cmake g++ make curl; do \
		command -v "$$cmd" >/dev/null 2>&1 || NEED_APT=1; \
	done; \
	if [[ "$$NEED_APT" == "1" ]]; then \
		echo "[APT] Đang cài đặt build-essential, cmake, git, curl, ca-certificates..."; \
		sudo apt-get update && sudo apt-get install -y build-essential cmake git curl ca-certificates; \
	else \
		echo "[OK] Đã có đủ git, cmake, g++, make, curl."; \
	fi
	@export PATH="$$HOME/.local/bin:$$PATH"; \
	if ! command -v hf >/dev/null 2>&1; then \
		echo "[HF] Đang cài đặt Hugging Face CLI (hf)..."; \
		curl -LsSf https://hf.co/cli/install.sh | bash; \
	else \
		echo "[OK] Đã có hf CLI: $$(command -v hf)"; \
	fi

download: deps
	@echo "=== [1/4] Tải weights + 3 file artifacts từ $(HF_REPO) ==="
	@export PATH="$$HOME/.local/bin:$$PATH"; \
	mkdir -p "$(MODELS_DIR)" "$(ART_DIR)"; \
	if [[ "$(FORCE)" != "1" && -f "$(SHARD1)" && -f "$(SHARD2)" && -f "$(ART_DIR)/scr512.bin" && -f "$(ART_DIR)/dbasis256.bin" && -f "$(ART_DIR)/py65536.txt" ]]; then \
		echo "[OK] Đã có đủ 2 file GGUF trong $(MODELS_DIR) và 3 artifacts trong $(ART_DIR). Bỏ qua tải lại (dùng FORCE=1 để tải đè)."; \
	else \
		echo "[HF] Đang tải $(HF_REPO) về $(PACK_DIR)..."; \
		hf download "$(HF_REPO)" --local-dir "$(PACK_DIR)"; \
		compgen -G "$(PACK_DIR)/*.gguf" >/dev/null && mv -f "$(PACK_DIR)"/*.gguf "$(MODELS_DIR)/"; \
		compgen -G "$(PACK_DIR)/artifacts/*" >/dev/null && mv -f "$(PACK_DIR)/artifacts"/* "$(ART_DIR)/"; \
		rm -rf "$(PACK_DIR)"; \
		echo "[OK] Đã chuyển weights vào $(MODELS_DIR) và artifacts vào $(ART_DIR)."; \
	fi

config: deps
	@echo "=== [2/4] Đồng bộ bộ patch + script từ $(CFG_REPO) ($(CFG_BRANCH)) ==="
	@if [[ -d "$(CFG_DIR)/.git" ]]; then \
		echo "[GIT] Cập nhật $(CFG_DIR) nhánh $(CFG_BRANCH)..."; \
		git -C "$(CFG_DIR)" fetch origin "$(CFG_BRANCH)"; \
		git -C "$(CFG_DIR)" checkout "$(CFG_BRANCH)"; \
		git -C "$(CFG_DIR)" reset --hard "origin/$(CFG_BRANCH)"; \
	else \
		rm -rf "$(CFG_DIR)"; \
		git clone -b "$(CFG_BRANCH)" "$(CFG_REPO)" "$(CFG_DIR)"; \
	fi
	@echo "[OK] Bộ patch & script sẵn sàng tại $(CFG_DIR)."

build: deps
	@echo "=== [3/4] Chuẩn bị mã nguồn ik_llama.cpp ($(ENGINE_COMMIT)) + Áp 2 bản patch ==="
	@SRC_CFG="$(CFG_DIR)"; \
	if [[ ! -f "$$SRC_CFG/patches/0001-qwen4-stack-vs-ik_llama-bc40f75.patch" ]]; then \
		if [[ -f "$(MKFILE_DIR)/patches/0001-qwen4-stack-vs-ik_llama-bc40f75.patch" ]]; then \
			SRC_CFG="$(MKFILE_DIR)"; \
		else \
			$(MAKE) config; \
			SRC_CFG="$(CFG_DIR)"; \
		fi; \
	fi; \
	P1="$$SRC_CFG/patches/0001-qwen4-stack-vs-ik_llama-bc40f75.patch"; \
	P2="$$SRC_CFG/patches/0002-feat-server-embed-zero-HTTP-ANSI-TUI-monitor-with-MT.patch"; \
	if [[ "$(FORCE)" == "1" || ! -d "$(ENGINE_DIR)" ]]; then \
		rm -rf "$(ENGINE_DIR)"; \
		git clone "$(ENGINE_REPO)" "$(ENGINE_DIR)"; \
		cd "$(ENGINE_DIR)" && git checkout "$(ENGINE_COMMIT)"; \
		git -C "$(ENGINE_DIR)" apply "$$P1"; \
		git -C "$(ENGINE_DIR)" apply "$$P2"; \
		echo "[OK] Đã clone mới commit $(ENGINE_COMMIT) và áp thành công 2 bản patch."; \
	else \
		echo "[INFO] Thư mục $(ENGINE_DIR) đã tồn tại, kiểm tra trạng thái patch..."; \
		if git -C "$(ENGINE_DIR)" apply --check "$$P1" >/dev/null 2>&1; then \
			git -C "$(ENGINE_DIR)" apply "$$P1"; \
			echo "[OK] Đã áp patch 0001 (Qwen4 stack)."; \
		else \
			echo "[OK] Patch 0001 đã có sẵn."; \
		fi; \
		if [[ ! -f "$(ENGINE_DIR)/examples/server/server-tui.cpp" ]]; then \
			git -C "$(ENGINE_DIR)" apply "$$P2"; \
			echo "[OK] Đã áp patch 0002 (Embedded ANSI TUI)."; \
		else \
			echo "[OK] Patch 0002 (Embedded ANSI TUI) đã có sẵn."; \
		fi; \
	fi; \
	echo "=== [4/4] Build Release llama-server (-DGGML_NATIVE=ON) & cài đặt launcher ==="; \
	cd "$(ENGINE_DIR)" && cmake -B build -DCMAKE_BUILD_TYPE=Release -DGGML_NATIVE=ON && \
		cmake --build build --config Release -j "$$(nproc)" --target llama-server; \
	cp "$$SRC_CFG/scripts/run-qwen4-wsl.sh" "$(LAUNCHER)" && chmod +x "$(LAUNCHER)"; \
	if [[ -f "$$SRC_CFG/scripts/llmtop-wsl.sh" ]]; then \
		mkdir -p "$$HOME/.local/bin"; \
		tr -d '\r' < "$$SRC_CFG/scripts/llmtop-wsl.sh" > "$$HOME/.local/bin/llmtop"; \
		chmod +x "$$HOME/.local/bin/llmtop"; \
	fi; \
	echo "[OK] Binary : $(ENGINE_DIR)/build/bin/llama-server"; \
	echo "[OK] Script : $(LAUNCHER) (lệnh tắt: llmtop)"

verify:
	@SRC_CFG="$(CFG_DIR)"; \
	[[ -x "$$SRC_CFG/scripts/verify.sh" ]] || SRC_CFG="$(MKFILE_DIR)"; \
	echo "=== Kiểm tra SHA256 của Artifacts (nhanh) & GGUF (~30 GB, mất vài phút) ==="; \
	bash "$$SRC_CFG/scripts/verify.sh" --artifacts "$(ART_DIR)" --models "$(MODELS_DIR)"

status:
	@echo "=== Trạng thái môi trường Linux / WSL2 ==="
	@uname -sr
	@free -h
	@echo ""
	@check_item() { if [[ -e "$$2" ]]; then printf "  [OK] %-26s : %s\n" "$$1" "$$2"; else printf "  [!!] %-26s : THIẾU (%s)\n" "$$1" "$$2"; fi; }; \
	check_item "GGUF Shard 1 (18.8 GB)" "$(SHARD1)"; \
	check_item "GGUF Shard 2 (11.5 GB)" "$(SHARD2)"; \
	check_item "Artifact scr512.bin"    "$(ART_DIR)/scr512.bin"; \
	check_item "Artifact dbasis256.bin" "$(ART_DIR)/dbasis256.bin"; \
	check_item "Artifact py65536.txt"   "$(ART_DIR)/py65536.txt"; \
	check_item "Embedded TUI Source"    "$(ENGINE_DIR)/examples/server/server-tui.cpp"; \
	check_item "Binary llama-server"    "$(ENGINE_DIR)/build/bin/llama-server"; \
	check_item "Launcher run-qwen4.sh"  "$(LAUNCHER)"

tui:
	@exec "$(LAUNCHER)" --tui

run:
	@exec "$(LAUNCHER)"

setup: deps download config build
	@echo ""
	@echo "=== HOÀN TẤT CÀI ĐẶT! Gõ 'make tui' hoặc '~/run-qwen4.sh --tui' để chạy ==="

all: setup tui

endif
