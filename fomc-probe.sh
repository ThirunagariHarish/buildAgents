#!/usr/bin/env bash
# Read-only: the Fed's published meeting dates for 2026 and 2027, from its public calendar page.
set -uo pipefail
curl -s -L --max-time 40 -A 'Mozilla/5.0 (compatible; reader)' -o /tmp/f.html -w 'calendar page %{http_code} %{size_download}b\n' https://www.federalreserve.gov/monetarypolicy/fomccalendars.htm
node -e '(function(){const h=require("fs").readFileSync("/tmp/f.html","utf8");const parts=h.split(/<h4[^>]*>\s*<a[^>]*>\s*(\d{4}) FOMC Meetings/);for(let i=1;i<parts.length;i+=2){const y=parts[i];if(y<"2026")continue;const body=parts[i+1];const m=[...body.matchAll(/fomc-meeting__month[^>]*>\s*<strong>([^<]+)<\/strong>[\s\S]*?fomc-meeting__date[^>]*>([^<]+)</g)].map(x=>x[1].trim()+" "+x[2].trim());console.log(y+": "+m.join("; "))}})()' 2>&1 | head -6
