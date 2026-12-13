cd ~/Developer/iina-trailer
m() { python3 -I tools/mpv.py "$@" >/dev/null }
active() { osascript -e 'tell application "System Events" to get name of first process whose frontmost is true' }
wid() { tools/wid | cut -d' ' -f1 }
menu() { osascript -e "tell application \"System Events\" to tell (first process whose bundle identifier is \"com.colliderli.iina\") to click menu item \"$2\" of menu \"$1\" of menu bar item \"$1\" of menu bar 1" >/dev/null; python3 -c 'import time;print("MENU",time.time())' }
still() { ffmpeg -y -loglevel error -ss $2 -i clips/$1.mov -frames:v 1 -vf scale=1280:-1 clips/$1-still.png }
