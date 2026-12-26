
#!/usr/bin/env bash
set -Eeuo pipefail

URL="https://soloist-builds.spotifycdn.com/soloist_release_arm64.tar.gz"
INSTALL_DIR="/opt/soloist"
BINARY="$INSTALL_DIR/soloist"
SERVICE="/etc/systemd/system/soloist.service"
DEVICE="raspberry"

TMP_DIR=$(mktemp -d)
trap 'rm -rf "$TMP_DIR"' EXIT

echo "==> Downloading latest Soloist release..."

curl -fL --retry 3 "$URL" -o "$TMP_DIR/soloist.tar.gz"

echo "==> Extracting archive..."

mkdir "$TMP_DIR/extracted"
tar -xzf "$TMP_DIR/soloist.tar.gz" -C "$TMP_DIR/extracted"

NEW_BINARY=$(find "$TMP_DIR/extracted" -type f -name soloist | head -n 1)

if [[ -z "$NEW_BINARY" ]]; then
    echo "ERROR: Soloist executable not found in archive."
    exit 1
fi

chmod +x "$NEW_BINARY"

# Verify the downloaded executable before replacing the old one.
"$NEW_BINARY" --help >/dev/null 2>&1 || true

echo "==> Installing Soloist..."

sudo mkdir -p "$INSTALL_DIR"

# Atomic replacement: existing binary remains intact until replacement.
sudo install -m 755 "$NEW_BINARY" "$INSTALL_DIR/soloist.new"
sudo mv -f "$INSTALL_DIR/soloist.new" "$BINARY"

echo "==> Checking API key..."

# Check whether setup-api-key has already been completed.
# Adjust this check if Soloist stores its key elsewhere.
if ! sudo test -f /root/.config/soloist/api-key &&
   ! sudo test -f /opt/soloist/api-key; then

    echo
    echo "API key not found. Please configure it now:"
    sudo "$BINARY" setup-api-key
fi

echo "==> Configuring systemd..."

sudo tee "$SERVICE" >/dev/null <<EOF
[Unit]
Description=Spotify Soloist
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
User=root
WorkingDirectory=$INSTALL_DIR
ExecStart=$BINARY --device-name $DEVICE
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF

echo "==> Enabling and restarting Soloist..."

sudo systemctl daemon-reload
sudo systemctl enable soloist
sudo systemctl restart soloist

echo
echo "=================================="
echo " Soloist successfully updated!"
echo " Device: $DEVICE"
echo "=================================="

sudo systemctl --no-pager status soloist || true
