#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
mkdir -p /tmp/sp
printf '%s' 'PD9waHAKJGYgPSAiL2FwcC9hcHAvSHR0cC9Db250cm9sbGVycy9NaW5pR2FtZVdhbGxldDJDb250cm9sbGVyLnBocCI7CiRjID0gZmlsZV9nZXRfY29udGVudHMoJGYpOwokbGFtYSA9ICIgICAgICAgIFwkYW1vdW50ID0gKGludCkgXCRyZXF1ZXN0LT5pbnB1dCgnYmV0QW1vdW50JywgMCk7XG4gICAgICAgIFwkdHlwZSA9IChpbnQpIFwkcmVxdWVzdC0+aW5wdXQoJ3R5cGUnLCAwKTsiOwokYmFydSA9ICIgICAgICAgIFwkYW1vdW50ID0gKGludCkgXCRyZXF1ZXN0LT5pbnB1dCgnYmV0QW1vdW50JywgMCk7XG4gICAgICAgIGlmIChcJGFtb3VudCA8PSAwKSBcJGFtb3VudCA9IChpbnQpIFwkcmVxdWVzdC0+aW5wdXQoJ3dpbkFtb3VudCcsIDApO1xuICAgICAgICBpZiAoXCRhbW91bnQgPD0gMCkgXCRhbW91bnQgPSAoaW50KSBcJHJlcXVlc3QtPmlucHV0KCdhbW91bnQnLCAwKTtcbiAgICAgICAgXCR0eXBlID0gKGludCkgXCRyZXF1ZXN0LT5pbnB1dCgndHlwZScsIDApO1xuICAgICAgICBpZiAoXCR0eXBlID09PSAwICYmIChpbnQpIFwkcmVxdWVzdC0+aW5wdXQoJ3dpbkFtb3VudCcsIDApID4gMCkgXCR0eXBlID0gMjsiOwppZiAoc3RycG9zKCRjLCAkYmFydSkgIT09IGZhbHNlKSB7CiAgICBlY2hvICJzdWRhaFxuIjsKfSBlbHNlaWYgKHN0cnBvcygkYywgJGxhbWEpICE9PSBmYWxzZSkgewogICAgZmlsZV9wdXRfY29udGVudHMoJGYsIHN0cl9yZXBsYWNlKCRsYW1hLCAkYmFydSwgJGMpKTsKICAgIGVjaG8gIm9rXG4iOwp9IGVsc2UgewogICAgZWNobyAicG9sYSB0YWsga2V0ZW11XG4iOwp9Cg==' | base64 -d > /tmp/sp/patch_fruit.php
docker cp /tmp/sp/patch_fruit.php $C:/tmp/patch_fruit.php
docker exec $C php /tmp/patch_fruit.php
docker exec $C php -l /app/app/Http/Controllers/MiniGameWallet2Controller.php
docker exec $C sh -c "grep -n 'winAmount' /app/app/Http/Controllers/MiniGameWallet2Controller.php | cut -c1-150"
docker exec $C php artisan octane:reload >/dev/null 2>&1 || docker restart $C >/dev/null 2>&1
sleep 8
docker exec $C php artisan module:list 2>/dev/null | grep -c "\[Enabled\]"
docker exec $C sh -c 'curl -s -o /dev/null -w "settings=%{http_code} submit=" http://127.0.0.1:8000/api/mini-game/settings; curl -s -o /dev/null -w "%{http_code}\n" -X POST http://127.0.0.1:8000/api/mini-game/crazyfruit/wave/game/submitFlow'
