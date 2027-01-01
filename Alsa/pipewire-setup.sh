#!/usr/bin/env bash

PIPEWIRE_SERVICE="/etc/systemd/system/soloist-pipewire.service"
PIPEWIRE_RUNTIME_DIR="/run/soloist-pipewire"

setup_pipewire() {
    if ! command -v pipewire >/dev/null || ! command -v wireplumber >/dev/null || ! command -v dbus-run-session >/dev/null || ! ldconfig -p | grep -F 'libpipewire-0.3.so.0' >/dev/null; then
        echo "==> Installing PipeWire..."
        apt-get update
        apt-get install -y --no-install-recommends pipewire wireplumber dbus
    fi

    cat > "$PIPEWIRE_SERVICE" <<EOF
[Unit]
Description=PipeWire audio daemon
After=sound.target
Wants=sound.target

[Service]
Type=simple
Environment=XDG_RUNTIME_DIR=$PIPEWIRE_RUNTIME_DIR
RuntimeDirectory=soloist-pipewire
RuntimeDirectoryMode=0700
ExecStart=/usr/bin/dbus-run-session -- /bin/sh -c '/usr/bin/pipewire & exec /usr/bin/wireplumber'
ExecStartPost=-/usr/bin/timeout 10 /bin/sh -c 'until /usr/bin/wpctl set-volume @DEFAULT_AUDIO_SINK@ 1.0 2>/dev/null; do sleep 0.1; done'
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF

    # Komplete Audio 6 v1 supports 44.1, 48, 88.2 and 96 kHz.
    install -d -m 0755 /etc/pipewire/pipewire.conf.d
    cat > /etc/pipewire/pipewire.conf.d/10-ka6-rates.conf <<EOF
context.properties = {
    default.clock.rate = 48000
    default.clock.allowed-rates = [ 44100 48000 88200 96000 ]
}
EOF
}
