#!/usr/bin/env bash
set -u
C=appgo-appgo-app-1
printf '%s' "IyEvYmluL3NoCkY9JChncmVwIC1ybCAiY2xhc3MgTWljcm9waG9uZUNvbnRyb2xsZXIiIE1vZHVsZXMvVm9pY2VSb29tcyAtLWluY2x1ZGU9Ki5waHAgfCBoZWFkIC0xKQplY2hvICJGSUxFPSRGIgpncmVwIC1uICJmdW5jdGlvbiBraWNrTWljcm9waG9uZSIgLUEzMCAiJEYiIHwgZ3JlcCAtRSAiZnVuY3Rpb24ga2lja01pY3JvcGhvbmV8a2lja1Byb3RlY3RlZHxiYW5Qcm90ZWN0ZWR8YXBpUmVzcG9uc2V8Um9vbUV4cHVsc2lvbiIgfCBjdXQgLWMxLTE2MAplY2hvICJHVUFSRD0kKGdyZXAgLWMgImtpY2tQcm90ZWN0ZWRcfGJhblByb3RlY3RlZCIgIiRGIikiCg==" | base64 -d > /tmp/probe.sh
docker cp /tmp/probe.sh "$C:/tmp/probe.sh" >/dev/null 2>&1
docker exec "$C" sh /tmp/probe.sh 2>&1 | cut -c1-400
echo "DIAG_SELESAI"
