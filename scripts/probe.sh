#!/bin/sh
F=$(grep -rl "class MicrophoneController" Modules/VoiceRooms --include=*.php | head -1)
echo "FILE=$F"
grep -n "function kickMicrophone" -A30 "$F" | grep -E "function kickMicrophone|kickProtected|banProtected|apiResponse|RoomExpulsion" | cut -c1-160
echo "GUARD=$(grep -c "kickProtected\|banProtected" "$F")"
