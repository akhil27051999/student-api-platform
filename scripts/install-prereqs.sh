#!/usr/bin/env bash
# Install what this repo needs locally: git, make, curl, docker + compose v2.
# Supports macOS (Homebrew) and Ubuntu (apt). Safe to re-run: installed tools are skipped.
set -euo pipefail

log()  { printf '==> %s\n' "$*"; }
have() { command -v "$1" >/dev/null 2>&1; }

detect_os() {
  case "$(uname -s)" in
    Darwin) echo macos ;;
    Linux)  if grep -qi ubuntu /etc/os-release 2>/dev/null; then echo ubuntu; else echo unsupported; fi ;;
    *)      echo unsupported ;;
  esac
}

apt_install() {
  sudo apt-get update -qq
  sudo apt-get install -y "$@"
}

install_brew() {
  [ "$OS" = macos ] || return 0
  if have brew; then log "brew: already installed"; return; fi
  log "brew: installing"
  /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
}

install_make() {
  if have make; then log "make: already installed"; return; fi
  log "make: installing"
  case "$OS" in
    macos)  xcode-select --install ;;   # make ships with the Xcode Command Line Tools
    ubuntu) apt_install make ;;
  esac
}

install_simple() {   # install_simple <command>: same package name on brew and apt
  if have "$1"; then log "$1: already installed"; return; fi
  log "$1: installing"
  case "$OS" in
    macos)  brew install "$1" ;;
    ubuntu) apt_install "$1" ;;
  esac
}

install_docker() {
  if have docker && docker compose version >/dev/null 2>&1; then
    log "docker + compose: already installed"; return
  fi
  log "docker: installing"
  case "$OS" in
    macos)
      brew install docker docker-compose colima
      mkdir -p "$HOME/.docker/cli-plugins"
      ln -sfn "$(brew --prefix)/opt/docker-compose/bin/docker-compose" "$HOME/.docker/cli-plugins/docker-compose"
      colima start ;;
    ubuntu)
      apt_install docker.io docker-compose-v2
      sudo usermod -aG docker "$USER"
      log "docker: log out and back in to use docker without sudo" ;;
  esac
}

main() {
  OS=$(detect_os)
  if [ "$OS" = unsupported ]; then echo "Unsupported OS: $(uname -s)" >&2; exit 1; fi
  install_brew
  install_simple git
  install_simple curl
  install_make
  install_docker
  log "ready: $(docker --version) | $(docker compose version)"
}

main "$@"