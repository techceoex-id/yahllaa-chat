#!/usr/bin/env bash
set -u
B64='Y29uc3QgZnMgPSByZXF1aXJlKCdmcycpOwpjb25zdCBwID0gJy9hcHAvc2VydmVyLmpzJzsKbGV0IHMgPSBmcy5yZWFkRmlsZVN5bmMocCwgJ3V0ZjgnKTsKbGV0IG4gPSAwOwpjb25zdCBhID0gInByb2Nlc3MuZW52LkFJX0NPTlRFWFR8fCcnIjsKaWYgKHMuaW5kZXhPZihhKSAhPT0gLTEpIHsKICBzID0gcy5zcGxpdChhKS5qb2luKCJwcm9jZXNzLmVudi5BSV9DT05URVhUfHwnaHR0cHM6Ly9hcGkueWFobGxhYWNoYXQubXkuaWQvYWktY29udGV4dC5qc29uJyIpOwogIG4rKzsKfQpjb25zdCBhbmNob3IgPSAiIGlmKGQubW9kdWxlcyYmZC5tb2R1bGVzLmxlbmd0aClzLnB1c2goJ01vZHVsIGFrdGlmOiAnK2QubW9kdWxlcy5qb2luKCcsICcpKycuJyk7IjsKY29uc3QgdmlwID0gYW5jaG9yICsgIlxuIGlmKGQudmlwJiZkLnZpcC5sZW5ndGgpcy5wdXNoKCdWSVAgKGhhcmdhIGRhbGFtIGtvaW4sIG1hc2EgYWt0aWYgaGFyaSk6ICcrZC52aXAubWFwKGZ1bmN0aW9uKHYpe3JldHVybiB2Lm5hbWUrJyAnK3JwKHYucHJpY2VfY29pbnMpKycga29pbi8nK3YuZGF5cysnIGhhcmknKyh2LmlzX29wZW49PT1mYWxzZT8nIChkaXR1dHVwKSc6JycpKyh2LnByaXZpbGVnZXMmJnYucHJpdmlsZWdlcy5sZW5ndGg/JyBoYWs6ICcrdi5wcml2aWxlZ2VzLmpvaW4oJywgJyk6JycpfSkuam9pbignOyAnKSsnLicpOyI7CmlmIChzLmluZGV4T2YoYW5jaG9yKSAhPT0gLTEgJiYgcy5pbmRleE9mKCdWSVAgKGhhcmdhIGRhbGFtIGtvaW4nKSA9PT0gLTEpIHsKICBzID0gcy5zcGxpdChhbmNob3IpLmpvaW4odmlwKTsKICBuKys7Cn0KY29uc3Qgcm9vbXMgPSAiaWYoZC5yb29tcyYmZC5yb29tcy5qdW1sYWghPW51bGwpcy5wdXNoKCdSb29tIHZvaWNlIHNhYXQgaW5pOiAnK2Qucm9vbXMuanVtbGFoKycuJyk7IjsKaWYgKHMuaW5kZXhPZihyb29tcykgIT09IC0xKSB7CiAgcyA9IHMuc3BsaXQocm9vbXMpLmpvaW4oImlmKGQucm9vbXMmJmQucm9vbXMuanVtbGFoIT1udWxsKXMucHVzaCgnUm9vbSB2b2ljZTogJytkLnJvb21zLmp1bWxhaCsnIHRvdGFsJysoZC5yb29tcy50ZXJidWthIT1udWxsPycsICcrZC5yb29tcy50ZXJidWthKycgdGVyYnVrYSc6JycpKycuJyk7Iik7CiAgbisrOwp9CmZzLndyaXRlRmlsZVN5bmMocCwgcyk7CmNvbnNvbGUubG9nKCdQQVRDSF9BUFBMSUVEPScgKyBuKTsK'
printf '%s' "$B64" | docker exec -i web-ai sh -c 'base64 -d > /tmp/ai-patch.js' || echo "A_tulis: gagal"
echo "A_ukuran=$(docker exec web-ai sh -c 'wc -c < /tmp/ai-patch.js')"
echo "B_patch=$(docker exec web-ai node /tmp/ai-patch.js 2>&1 | tail -3 | tr '\n' '|' | cut -c1-200)"
docker restart web-ai >/dev/null 2>&1
sleep 6
echo "C_jalan=$(docker logs --tail 3 web-ai 2>&1 | tail -1 | cut -c1-80)"
echo "D_tanya:"
curl -sS -m 60 -X POST https://ai.yahllaachat.my.id/api/chat -H 'Content-Type: application/json' -d '{"messages":[{"role":"user","content":"Berapa harga VIP 5 dan apa saja hak VIP 7? Jawab singkat."}]}' | head -c 800
echo
echo "DIAG_SELESAI"
