#!/bin/bash

cd ~/git/dietpi-scripts

. ./Alsa/pipewire-setup.sh

# disable built-in audio card
cp ./Alsa/alsa-blacklist.conf /etc/modprobe.d/alsa-blacklist.conf

# set USB audio card as a default one
cp ./Alsa/alsa-base.conf /etc/modprobe.d/alsa-base.conf

# create user ALSA config
cp ./Alsa/.asoundrc ~/.asoundrc

if ! command -v aplay &> /dev/null
then
    /boot/dietpi/dietpi-software install 5
fi

# install loopback service + toggle API
if ! command -v fuser &> /dev/null
then
    apt-get install -y psmisc
fi

if [ -f ./Alsa/alsa-loop-api ]; then
    install -m 755 ./Alsa/alsa-loop-api /usr/local/bin/alsa-loop-api
elif command -v go &> /dev/null; then
    (cd ./Alsa && go build -o alsa-loop-api alsa-loop-api.go)
    install -m 755 ./Alsa/alsa-loop-api /usr/local/bin/alsa-loop-api
else
    echo "Missing ./Alsa/alsa-loop-api binary. Cross-compile it on your Mac:"
    echo "GOOS=linux GOARCH=arm64 go build -o Alsa/alsa-loop-api Alsa/alsa-loop-api.go"
    exit 1
fi

cp ./Alsa/alsa-loop.default /etc/default/alsa-loop
cp ./Alsa/alsa-loop.service /etc/systemd/system/alsa-loop.service
cp ./Alsa/alsa-loop-api.service /etc/systemd/system/alsa-loop-api.service

setup_pipewire

systemctl daemon-reexec
systemctl daemon-reload
systemctl disable alsa-loop.service
systemctl enable alsa-loop-api.service
systemctl enable soloist-pipewire.service
systemctl stop alsa-loop.service
systemctl restart soloist-pipewire.service
systemctl restart alsa-loop-api.service
