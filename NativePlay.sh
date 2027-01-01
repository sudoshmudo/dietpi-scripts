#!/bin/bash

cd ~/git/dietpi-scripts
chmod +x Alsa.sh
./Alsa.sh

chmod +x Doppler.sh
./Doppler.sh

apt-get install -y mpv psmisc python3-pip gettext-base

if [ ! -d ~/git/native-play ]
then
    cd ~/git
    git clone https://github.com/sudoshmudo/native-play.git
fi

cd ~/git/native-play

cd ~/git/dietpi-scripts
doppler run -- envsubst < ./NativePlay/.env > ~/git/native-play/.env
chmod 600 ~/git/native-play/.env
cd ~/git/native-play

if [ -f requirements.txt ]
then
    python3 -m pip install --break-system-packages -r requirements.txt
else
    python3 -m pip install --break-system-packages python-dotenv websockets
fi

cd ~/git/dietpi-scripts
cp ./main.py ~/git/native-play/main.py
cp ./NativePlay/native-play.service /etc/systemd/system/native-play.service
systemctl daemon-reexec
systemctl daemon-reload
systemctl enable soloist-pipewire.service
systemctl enable native-play.service
systemctl restart soloist-pipewire.service
systemctl restart native-play.service
