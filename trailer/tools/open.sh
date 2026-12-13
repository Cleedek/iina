#!/bin/zsh
# open.sh <1|2>: restart IINA with that episode and the mpv control socket
cd ~/Developer/iina-trailer; pkill -x IINA; sleep 1.5; rm -f /tmp/iina-trailer.sock
"/Users/filip/Developer/iina-trailer/build/Build/Products/Debug/IINA.app/Contents/MacOS/iina-cli" --no-stdin --mpv-input-ipc-server=/tmp/iina-trailer.sock "${@:2}" "$PWD/test-media/Charge/S01E0$1/Charge S01E0$1.mkv" >/dev/null 2>&1 &!
for i in {1..40}; do [ -S /tmp/iina-trailer.sock ] && break; sleep .25; done; sleep 1.5
