#!/usr/bin/env bash
# Provision the Ex 5 "production" box (Ubuntu 24.04, run by Vagrant as root):
# system updates, base tools, Docker Engine + Compose v2, deploy user in the
# docker group. Safe to re-run: each step checks before it changes anything.
#
#   vagrant provision                       # re-run on a running box
#   DEPLOY_USER=ubuntu sudo -E ./provision.sh   # by hand on another Ubuntu host
set -euo pipefail

DEPLOY_USER="${DEPLOY_USER:-vagrant}"
BASE_PACKAGES=(ca-certificates curl git make jq)
DOCKER_PACKAGES=(docker.io docker-compose-v2)

export DEBIAN_FRONTEND=noninteractive
APT_OPTS=(-y -q -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold)

log()  { printf '==> %s\n' "$*"; }
die()  { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
have() { command -v "$1" >/dev/null 2>&1; }

require_root() {
  [ "$(id -u)" -eq 0 ] || die "run as root (Vagrant's shell provisioner does this)"
}

require_ubuntu() {
  grep -qi '^ID=ubuntu' /etc/os-release || die "this script supports Ubuntu only"
}

missing_packages() {   # missing_packages <pkg>...: print the ones not installed
  local pkg
  for pkg in "$@"; do
    [ "$(dpkg-query -W -f='${Status}' "$pkg" 2>/dev/null)" = "install ok installed" ] || echo "$pkg"
  done
}

apt_install() {
  local missing
  mapfile -t missing < <(missing_packages "$@")
  if [ "${#missing[@]}" -eq 0 ]; then log "already installed: $*"; return; fi
  log "installing: ${missing[*]}"
  apt-get install "${APT_OPTS[@]}" "${missing[@]}"
}

update_system() {
  log "apt: update + upgrade"
  apt-get update -q
  apt-get upgrade "${APT_OPTS[@]}"
  if [ -f /var/run/reboot-required ]; then
    log "reboot required (kernel or libc update): run 'vagrant reload' when convenient"
  fi
}

install_base() {
  apt_install "${BASE_PACKAGES[@]}"
}

install_docker() {
  apt_install "${DOCKER_PACKAGES[@]}"
  if ! systemctl is-enabled --quiet docker || ! systemctl is-active --quiet docker; then
    log "docker: enabling and starting the service"
    systemctl enable --now docker
  fi
}

add_deploy_user_to_docker() {
  id "$DEPLOY_USER" >/dev/null 2>&1 || die "user '$DEPLOY_USER' does not exist"
  if [[ " $(id -nG "$DEPLOY_USER") " == *" docker "* ]]; then
    log "$DEPLOY_USER: already in the docker group"; return
  fi
  log "$DEPLOY_USER: adding to the docker group (takes effect on next login)"
  usermod -aG docker "$DEPLOY_USER"
}

verify() {
  have docker || die "docker missing after install"
  docker compose version >/dev/null || die "docker compose plugin missing after install"
  have make || die "make missing after install"
  log "ready: $(docker --version) | $(docker compose version) | $(make --version | head -1)"
}

main() {
  require_root
  require_ubuntu
  update_system
  install_base
  install_docker
  add_deploy_user_to_docker
  verify
}

main "$@"
