#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
. "$SCRIPT_DIR/Alsa/pipewire-setup.sh"

URL="https://soloist-builds.spotifycdn.com/soloist_release_arm64.tar.gz"
INSTALL_DIR="/opt/soloist"
BINARY="$INSTALL_DIR/soloist"
SERVICE="/etc/systemd/system/soloist.service"
DEVICE="raspberry"

TMP_DIR=$(mktemp -d)
trap 'rm -rf "$TMP_DIR"' EXIT

# Ensure root
if [[ $EUID -ne 0 ]]; then
    echo "Run with sudo: sudo update-soloist"
    exit 1
fi

echo "==> Checking architecture..."

if [[ "$(dpkg --print-architecture)" != "arm64" ]]; then
    echo "ERROR: This release requires ARM64 Debian."
    exit 1
fi

echo "==> Checking dependencies..."

MISSING=()

ldconfig -p | grep -F 'libatomic.so.1' >/dev/null || MISSING+=(libatomic1)
command -v curl >/dev/null || MISSING+=(curl)

if ((${#MISSING[@]})); then
    echo "Installing missing packages: ${MISSING[*]}"
    apt-get update
    apt-get install -y "${MISSING[@]}"
fi

echo "==> Checking PipeWire..."
setup_pipewire

echo "==> Downloading latest Soloist..."

curl -fL --retry 3 "$URL" -o "$TMP_DIR/soloist.tar.gz"

echo "==> Extracting..."

mkdir "$TMP_DIR/extracted"
tar -xzf "$TMP_DIR/soloist.tar.gz" -C "$TMP_DIR/extracted"

NEW_BINARY=$(find "$TMP_DIR/extracted" -type f -name soloist -print -quit)

if [[ -z "$NEW_BINARY" ]]; then
    echo "ERROR: Soloist executable not found."
    exit 1
fi

chmod +x "$NEW_BINARY"

# Check shared libraries before replacing current binary.
MISSING_LIBS=$(ldd "$NEW_BINARY" | grep -F "not found" || true)
if [[ -z "$MISSING_LIBS" ]]; then
    echo "==> Dependencies OK"
else
    echo "ERROR: Missing shared libraries:"
    echo "$MISSING_LIBS"
    exit 1
fi

echo "==> Installing Soloist..."

mkdir -p "$INSTALL_DIR"
install -m 755 "$NEW_BINARY" "$INSTALL_DIR/soloist.new"
mv -f "$INSTALL_DIR/soloist.new" "$BINARY"

echo "==> Checking API key..."

if [[ ! -f /root/.local/share/soloist/credentials/api_key && ! -f /root/.config/soloist/api-key && ! -f "$INSTALL_DIR/api-key" ]]; then
    echo "API key not found. Configure it now:"
    "$BINARY" setup-api-key
fi

echo "==> Configuring systemd..."

cat > "$SERVICE" <<EOF
[Unit]
Description=Spotify Soloist
After=network-online.target soloist-pipewire.service
Wants=network-online.target soloist-pipewire.service

[Service]
Type=simple
User=root
Environment=XDG_RUNTIME_DIR=$PIPEWIRE_RUNTIME_DIR
WorkingDirectory=$INSTALL_DIR
ExecStart=$BINARY --device-name $DEVICE --initial-volume 100
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF

echo "==> Starting Soloist..."

systemctl daemon-reload
systemctl enable soloist-pipewire
systemctl enable soloist
systemctl restart soloist-pipewire
systemctl restart soloist

echo
echo "Soloist updated successfully!"
echo "Device name: $DEVICE"
echo
systemctl --no-pager status soloist || true
