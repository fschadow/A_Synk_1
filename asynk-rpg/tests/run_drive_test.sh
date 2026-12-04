#!/usr/bin/env bash
# Startet den Drive-Test: Host und Gast als zwei Godot-Prozesse, die ueber einen
# gemeinsamen Ordner spielen; vergleicht am Ende die Spielstaende.
#   GODOT=/pfad/zu/godot_console tests/run_drive_test.sh
set -u
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
OUT="$(mktemp -d)"
DIR="$(cd "$OUT" && pwd -W 2>/dev/null || pwd)/drive"
mkdir -p "$OUT/drive"
ASYNK_DRIVE_DIR="$DIR" "$GODOT" --headless --path . res://tests/test_drive.tscn -- --role=host > "$OUT/host.txt" 2>&1 &
HOST=$!
ASYNK_DRIVE_DIR="$DIR" "$GODOT" --headless --path . res://tests/test_drive.tscn -- --role=guest > "$OUT/guest.txt" 2>&1
GUEST_RC=$?
wait $HOST
HOST_RC=$?
cat "$OUT/host.txt" "$OUT/guest.txt" | grep -E "FEHLER|Drive-Test|SCRIPT ERROR|ERROR"
H=$(grep "^SUMMARY:" "$OUT/host.txt")
G=$(grep "^SUMMARY:" "$OUT/guest.txt")
if [ -n "$H" ] && [ "$H" = "$G" ]; then echo "Spielstaende gleich"; else echo "Spielstaende VERSCHIEDEN:"; echo "H $H"; echo "G $G"; HOST_RC=1; fi
echo "Logs: $OUT"
[ $HOST_RC -eq 0 ] && [ $GUEST_RC -eq 0 ]
