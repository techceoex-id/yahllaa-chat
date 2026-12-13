#!/bin/sh
F=$(find / -path /proc -prune -o -name VipService.php -path "*Modules/Vip/*" -print 2>/dev/null | head -1)
echo "FILE=$F"
[ -n "$F" ] && echo "MD5=$(md5sum "$F" | cut -d' ' -f1)"
[ -n "$F" ] && grep -n "'on' =>" "$F" | cut -c1-200
