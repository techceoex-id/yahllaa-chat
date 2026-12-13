#!/bin/sh
echo "A_job=$(cat Modules/VoiceRooms/Jobs/PushStreamDataJob.php | grep -v "^\s*//\|^\s*\*\|^\s*/\*" | sed -n '1,70p' | cut -c1-120 | tr "\n" "|")"
echo "B_antre=$(php artisan tinker --execute='echo "queue=".config("queue.default")." jobs=".\DB::table("jobs")->count()." gagal_hari_ini=".\DB::table("failed_jobs")->where("failed_at",">=",now()->startOfDay())->count();' 2>&1 | tail -1)"
