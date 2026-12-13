#!/usr/bin/env bash
set -u
B64='Y29uc3QgZnMgPSByZXF1aXJlKCdmcycpOwpjb25zdCBwID0gcHJvY2Vzcy5hcmd2WzJdIHx8ICcvYXBwL3NlcnZlci5qcyc7CmxldCBzID0gZnMucmVhZEZpbGVTeW5jKHAsICd1dGY4Jyk7CmxldCBuID0gMDsKY29uc3QgYSA9ICJwcm9jZXNzLmVudi5BSV9DT05URVhUfHwnJyI7CmlmIChzLmluZGV4T2YoYSkgIT09IC0xKSB7CiAgcyA9IHMuc3BsaXQoYSkuam9pbigicHJvY2Vzcy5lbnYuQUlfQ09OVEVYVHx8J2h0dHBzOi8vYXBpLnlhaGxsYWFjaGF0Lm15LmlkL2FpLWNvbnRleHQuanNvbiciKTsKICBuKys7Cn0KY29uc3QgYW5jaG9yID0gIiBpZihkLm1vZHVsZXMmJmQubW9kdWxlcy5sZW5ndGgpcy5wdXNoKCdNb2R1bCBha3RpZjogJytkLm1vZHVsZXMuam9pbignLCAnKSsnLicpOyI7CmNvbnN0IHZpcCA9IGFuY2hvciArICJcbiBpZihkLnZpcCYmZC52aXAubGVuZ3RoKXMucHVzaCgnVklQIChoYXJnYSBkYWxhbSBrb2luLCBtYXNhIGFrdGlmIGhhcmkpOiAnK2QudmlwLm1hcChmdW5jdGlvbih2KXtyZXR1cm4gdi5uYW1lKycgJytycCh2LnByaWNlX2NvaW5zKSsnIGtvaW4vJyt2LmRheXMrJyBoYXJpJysodi5pc19vcGVuPT09ZmFsc2U/JyAoZGl0dXR1cCknOicnKSsodi5wcml2aWxlZ2VzJiZ2LnByaXZpbGVnZXMubGVuZ3RoPycgaGFrOiAnK3YucHJpdmlsZWdlcy5qb2luKCcsICcpOicnKX0pLmpvaW4oJzsgJykrJy4nKTsiOwppZiAocy5pbmRleE9mKGFuY2hvcikgIT09IC0xICYmIHMuaW5kZXhPZignVklQIChoYXJnYSBkYWxhbSBrb2luJykgPT09IC0xKSB7CiAgcyA9IHMuc3BsaXQoYW5jaG9yKS5qb2luKHZpcCk7CiAgbisrOwp9CmNvbnN0IHJvb21zID0gImlmKGQucm9vbXMmJmQucm9vbXMuanVtbGFoIT1udWxsKXMucHVzaCgnUm9vbSB2b2ljZSBzYWF0IGluaTogJytkLnJvb21zLmp1bWxhaCsnLicpOyI7CmlmIChzLmluZGV4T2Yocm9vbXMpICE9PSAtMSkgewogIHMgPSBzLnNwbGl0KHJvb21zKS5qb2luKCJpZihkLnJvb21zJiZkLnJvb21zLmp1bWxhaCE9bnVsbClzLnB1c2goJ1Jvb20gdm9pY2U6ICcrZC5yb29tcy5qdW1sYWgrJyB0b3RhbCcrKGQucm9vbXMudGVyYnVrYSE9bnVsbD8nLCAnK2Qucm9vbXMudGVyYnVrYSsnIHRlcmJ1a2EnOicnKSsnLicpOyIpOwogIG4rKzsKfQpmcy53cml0ZUZpbGVTeW5jKHAsIHMpOwpjb25zb2xlLmxvZygnUEFUQ0hfQVBQTElFRD0nICsgbik7Cg=='
printf '%s' "$B64" | base64 -d > /tmp/ai-patch.js
echo "A_tulis=$(wc -c < /tmp/ai-patch.js)"
echo "B_host_file=$(ls -la /opt/web-ai/server.js | awk '{print $5, $1}')"
docker run --rm -v /opt/web-ai:/w -v /tmp:/tmp node:20-alpine node /tmp/ai-patch.js /w/server.js 2>&1 | tail -2 | sed 's/^/C_patch: /'
docker restart web-ai >/dev/null 2>&1
sleep 7
echo "D_jalan=$(docker logs --tail 3 web-ai 2>&1 | tail -1 | cut -c1-80)"
echo "E_tanya:"
curl -sS -m 60 -X POST https://ai.yahllaachat.my.id/api/chat -H 'Content-Type: application/json' -d '{"messages":[{"role":"user","content":"Berapa harga VIP 5 dan apa saja hak VIP 7? Jawab singkat."}]}' | head -c 800
echo
echo "DIAG_SELESAI"
