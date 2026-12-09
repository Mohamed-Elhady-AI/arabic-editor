#!/usr/bin/env bash
# Debian/Ubuntu x86_64; requires passwordless sudo and fast internet.
# Time limit is enforced, not a guarantee that installation can succeed in five minutes.
set -Eeuo pipefail
if [[ ${SETUP_INTERNAL:-0} != 1 ]]; then
  exec timeout --signal=TERM --kill-after=3s 295s env SETUP_INTERNAL=1 bash "$0"
fi
export DEBIAN_FRONTEND=noninteractive
[[ $(uname -m) == x86_64 ]] || { echo 'Requires x86_64' >&2; exit 1; }
command -v apt-get >/dev/null || { echo 'Requires Debian/Ubuntu apt' >&2; exit 1; }
sudo -n true || { echo 'Requires passwordless sudo' >&2; exit 1; }
start=$SECONDS
log() { printf '[%3ss] %s\n' "$((SECONDS-start))" "$*"; }
trap 'echo "Installation failed or exceeded the 295-second deadline; check partial installs." >&2' ERR
GHIDRA_INSTALL_DIR=/opt/ghidra_12.1.4_PUBLIC
export GHIDRA_INSTALL_DIR
REA_VERSION=7.0.0
ZIP=ghidra_12.1.4_PUBLIC_20260921.zip
SHA256=ddac49f903da9d5bac833e5cc79395098b9c33cfd3279be5f31bd00387d2d4db
URL="https://github.com/NationalSecurityAgency/ghidra/releases/download/Ghidra_12.1.4_build/$ZIP"
log 'Installing build tools, Wine, Java and download utilities'
sudo -n apt-get update -qq
sudo -n apt-get install -y -qq --no-install-recommends ca-certificates curl unzip openjdk-21-jdk mingw-w64 wine wine64 nodejs npm
# REA requires supported even-numbered Node (22 >=22.19 or 24 >=24.11).
node_ok() {
  command -v node >/dev/null && node -e 'const [a,b]=process.versions.node.split(".").map(Number);process.exit(!((a===22&&b>=19)||(a===24&&b>=11)||a>=26&&a%2===0))'
}
if ! node_ok; then
  log 'Installing Node.js 22 from NodeSource'
  curl -fsSL --retry 2 https://deb.nodesource.com/setup_22.x -o /tmp/rea-nodesource-setup.sh
  sudo -n bash /tmp/rea-nodesource-setup.sh
  sudo -n apt-get install -y -qq nodejs
  node_ok || { echo 'Unsupported Node.js version' >&2; exit 1; }
fi
log "Installing rea-agents@$REA_VERSION"
sudo -n npm install --global --no-audit --no-fund "rea-agents@$REA_VERSION"
if [[ ! -d "$GHIDRA_INSTALL_DIR" ]]; then
  log "Downloading Ghidra 12.1.4 ($ZIP; roughly 543 MB)"
  work=$(mktemp -d)
  trap 'rm -rf "${work:-}"' EXIT
  curl -fL --retry 2 --connect-timeout 10 -o "$work/$ZIP" "$URL"
  printf '%s  %s\n' "$SHA256" "$work/$ZIP" | sha256sum --check --status
  log 'Extracting verified Ghidra archive'
  sudo -n unzip -q "$work/$ZIP" -d /opt
else
  log 'Ghidra directory already present; skipping download (not reverified)'
fi
[[ -x "$GHIDRA_INSTALL_DIR/ghidraRun" ]] || { echo 'Ghidra installation incomplete' >&2; exit 1; }
# Use the session display rather than starting Xvfb; DISPLAY=:0 is the fallback.
export DISPLAY="${DISPLAY:-:0}"
export JAVA_HOME="$(dirname "$(dirname "$(readlink -f "$(command -v javac)")")")"
log "Done. Ghidra: $GHIDRA_INSTALL_DIR | REA: $REA_VERSION | Wine DISPLAY: $DISPLAY"
printf 'For this shell: export GHIDRA_INSTALL_DIR=%q JAVA_HOME=%q DISPLAY=%q\n' "$GHIDRA_INSTALL_DIR" "$JAVA_HOME" "$DISPLAY"
