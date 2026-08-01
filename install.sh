#!/bin/bash

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

os_id=""
if [[ -r /etc/os-release ]]; then
  # shellcheck disable=SC1091
  . /etc/os-release
  os_id="${ID:-}"
fi

run_as_root() {
  if (( EUID == 0 )); then
    "$@"
  else
    sudo "$@"
  fi
}

append_if_missing() {
  local file_path="$1"
  local line="$2"

  touch "$file_path"
  if ! grep -qxF "$line" "$file_path"; then
    printf '%s\n' "$line" >> "$file_path"
  fi
}

install_system_deps() {
  case "$os_id" in
    ubuntu|debian)
      run_as_root apt-get update
      run_as_root apt-get install -y build-essential curl file git
      ;;
    arch|manjaro|endeavouros)
      run_as_root pacman -S --needed --noconfirm curl git
      ;;
  esac
}

configure_bash_profile() {
  append_if_missing "$HOME/.bash_profile" '[[ -f ~/.bashrc ]] && . ~/.bashrc'
  append_if_missing "$HOME/.bash_profile" 'eval "$(mise activate bash --shims)"'
}

backup_stow_targets() {
  local target backup

  for target in "$HOME/.bashrc" "$HOME/.ssh/config"; do
    if [[ -f "$target" && ! -L "$target" ]]; then
      backup="${target}.backup.$(date +%Y%m%d%H%M%S)"
      mv "$target" "$backup"
      printf 'Backed up %s to %s\n' "$target" "$backup"
    fi
  done
}

install_stow() {
  if command -v pacman >/dev/null 2>&1; then
    run_as_root pacman -S --needed --noconfirm stow
    return 0
  fi

  if command -v apt-get >/dev/null 2>&1; then
    run_as_root apt-get update
    run_as_root apt-get install -y stow
    return 0
  fi

  printf 'Auto-install for GNU Stow is only implemented for pacman and apt-get.\n' >&2
  return 1
}

install_mise() {
  if ! command -v curl >/dev/null 2>&1; then
    printf 'curl is required to install mise automatically.\n' >&2
    return 1
  fi

  curl -fsSL https://mise.run | sh
  export PATH="$HOME/.local/bin:$PATH"
}

if ! command -v stow >/dev/null 2>&1; then
  install_stow
fi

install_system_deps

if ! command -v mise >/dev/null 2>&1; then
  install_mise
fi

if ! command -v mise >/dev/null 2>&1; then
  printf 'mise install completed but mise is still not on PATH. Reopen your shell and try again.\n' >&2
  exit 1
fi

configure_bash_profile
backup_stow_targets

stow --dir="$ROOT_DIR" --target="$HOME" --adopt --restow opencode agents mise git bash ssh

mise install
mise exec -- rtk init -g --opencode
mise exec -- rtk init -g --codex

(cd "$ROOT_DIR/agents" && mise exec -- npx skills experimental_install)
