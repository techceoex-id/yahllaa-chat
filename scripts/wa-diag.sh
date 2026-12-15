#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
docker exec $C php artisan tinker --execute='
$u=\App\Models\User::query()->find(4);
$tok = $u->createToken("diag-special-id")->plainTextToken;
file_put_contents("/tmp/tok.txt", $tok);
echo "token dibuat\n";
' 2>&1 | tail -3
TOK=$(docker exec $C sh -lc 'cat /tmp/tok.txt')
echo "== jawaban HTTP produksi =="
docker exec $C sh -c "curl -s -H 'Accept: application/json' -H 'Authorization: Bearer $TOK' http://127.0.0.1:8000/api/v2/special-ids | head -c 1200"
echo
echo "== bersihkan token =="
docker exec $C php artisan tinker --execute='
\Laravel\Sanctum\PersonalAccessToken::where("name","diag-special-id")->delete();
echo "token dihapus\n";
' 2>&1 | tail -2
