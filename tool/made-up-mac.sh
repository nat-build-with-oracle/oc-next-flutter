#!/bin/bash
# A Mac with made-up computers, and its door open on a port of this computer alone. Its key is the word "stage".
#   tool/made-up-mac.sh PATH/TO/OracleOne PORT [SECONDS]
set -euo pipefail
one="$1"; port="$2"; most="${3:-600}"
case "$port" in 4749 | 4750) echo "$port is the door of a real Mac" >&2; exit 1 ;; esac
if nc -z 127.0.0.1 "$port" 2> /dev/null; then echo "somebody is at $port already" >&2; exit 1; fi
# --do makes the whole app made-up: nothing of a real person is read. OC_NEXT_SHARE: no chat goes to the server for friends
OC_NEXT_DATA="$(mktemp -d)" OC_NEXT_SHARE=http://127.0.0.1:9 exec "$one" --lang en --size 900x700 --limit "$most" --door "$port" --do "until=listed;wait=$most"
