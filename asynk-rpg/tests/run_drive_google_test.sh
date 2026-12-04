#!/usr/bin/env bash
# Drive-Test ueber den echten Google-Codepfad (Anmeldung per Geraete-Code,
# Hochladen, Freigeben, oeffentlich Lesen) gegen den nachgebauten Server
# tests/fake_google.py. Braucht Python 3.
#   GODOT=/pfad/zu/godot_console tests/run_drive_google_test.sh
set -u
cd "$(dirname "$0")/.."
PORT="${FAKE_GOOGLE_PORT:-47300}"
python tests/fake_google.py "$PORT" &
SERVER=$!
sleep 1
export ASYNK_GOOGLE_API="http://127.0.0.1:$PORT"
export ASYNK_GOOGLE_OAUTH="http://127.0.0.1:$PORT"
bash tests/run_drive_test.sh
RC=$?
echo "Server: $(curl -s "http://127.0.0.1:$PORT/stats")"
kill $SERVER 2>/dev/null
exit $RC
