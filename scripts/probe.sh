#!/bin/sh
echo "A_announce=$(grep -rn "announce" Modules/LuckyCashback --include=*.php 2>/dev/null | head -8 | cut -c1-150 | tr "\n" "|")"
echo "B_push=$(grep -rn "sendToStream\|push_stream_data\|SendCustomCommand\|RoomStreamPush" Modules/LuckyCashback --include=*.php 2>/dev/null | head -8 | cut -c1-150 | tr "\n" "|")"
echo "C_files=$(ls Modules/LuckyCashback/Services 2>/dev/null | tr "\n" " ")"
