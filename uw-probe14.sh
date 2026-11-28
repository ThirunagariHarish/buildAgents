#!/usr/bin/env bash
# Read-only: can a whole expiry's option chain (open interest and volatility per contract) be read in a few calls? Counts and field names only.
set -uo pipefail
KC="kubectl --kubeconfig ${KCFG} --request-timeout=60s"
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
T=$($KC -n selfagentbot get secret selfagentbot-credentials -o jsonpath='{.data.UNUSUAL_WHALES_API_TOKEN}' | base64 -d | tr -d '\r\n ')
B=https://api.unusualwhales.com
P() { echo "$1 -> $(curl -s -g --max-time 60 -o "$TMP/r" -w '%{http_code} %{size_download}b %{time_total}s' -H "Authorization: Bearer $T" -H 'Accept: application/json' "$B$1")"
  node -e '(function(){let j;try{j=JSON.parse(require("fs").readFileSync(process.argv[1]))}catch{console.log("   not json: "+require("fs").readFileSync(process.argv[1],"utf8").slice(0,200).replace(/\s+/g," "));return}const d=Array.isArray(j.data)?j.data:[];const sy=d.map(r=>String(r.option_symbol||""));const ks=sy.map(s=>Number(s.slice(-8))/1000).filter(Number.isFinite);const ex=[...new Set(sy.map(s=>s.slice(-15,-9)))];const oi=d.filter(r=>Number(r.open_interest)>0).length;const iv=d.filter(r=>Number(r.implied_volatility)>0).length;console.log("   rows "+d.length+" expiries "+ex.slice(0,6).join(",")+(ex.length>6?"…("+ex.length+")":"")+" strikes "+(ks.length?Math.min(...ks)+".."+Math.max(...ks):"-")+" calls "+sy.filter(s=>s.slice(-9,-8)==="C").length+" with_oi "+oi+" with_iv "+iv+" keys "+Object.keys(d[0]||{}).slice(0,12).join(","))})()' "$TMP/r" 2>&1 | head -2; }
E1=2026-11-30; E2=2026-12-01; E3=2026-12-18
P "/api/stock/SPY/option-contracts?expiry=$E1&limit=500"
P "/api/stock/SPY/option-contracts?expiry=$E1&limit=1000"
P "/api/stock/SPY/option-contracts?expiry=$E1&limit=500&page=2"
P "/api/stock/SPY/option-contracts?expiry=$E1&limit=500&exclude_zero_oi_chains=true"
P "/api/stock/SPY/option-contracts?expiry=$E1&limit=500&exclude_zero_vol_chains=true"
P "/api/stock/SPY/option-contracts?expiry=$E3&limit=500&exclude_zero_oi_chains=true"
P "/api/stock/SPY/option-contracts?limit=500&exclude_zero_oi_chains=true"
P "/api/stock/SPXW/option-contracts?expiry=$E1&limit=500&exclude_zero_oi_chains=true"
P "/api/stock/SPX/option-contracts?expiry=$E1&limit=500&exclude_zero_oi_chains=true"
P "/api/stock/SPX/option-contracts?expiry=$E3&limit=500&exclude_zero_oi_chains=true"
P "/api/stock/SPX/option-contracts?expiry=$E3&limit=500&exclude_zero_oi_chains=true&page=2"
P "/api/stock/SPY/option-chains?date=2026-11-27"
echo "expiry-strike exposures:"
for Q in "expirations[]=$E1&limit=500" "expirations[]=$E1&expirations[]=$E2&limit=500" "expirations[]=$E1&min_strike=700&max_strike=760&limit=500"; do
  echo "SPY spot-exposures/expiry-strike?$Q -> $(curl -s -g --max-time 60 -o "$TMP/r" -w '%{http_code} %{size_download}b' -H "Authorization: Bearer $T" "$B/api/stock/SPY/spot-exposures/expiry-strike?$Q")"
  node -e '(function(){const d=JSON.parse(require("fs").readFileSync(process.argv[1])).data||[];const ks=d.map(r=>Number(r.strike));console.log("   rows "+d.length+" expiries "+[...new Set(d.map(r=>r.expiry))].join(",")+" strikes "+Math.min(...ks)+".."+Math.max(...ks)+" price "+(d[0]||{}).price+" time "+(d[0]||{}).time)})()' "$TMP/r" 2>&1 | head -1
done
echo "SPX strikes by spot-exposures/strike:"; for Q in "limit=500" "min_strike=6900&max_strike=7700&limit=500"; do curl -s -g --max-time 60 -o "$TMP/r" -H "Authorization: Bearer $T" "$B/api/stock/SPX/spot-exposures/strike?$Q"; node -e '(function(){const d=JSON.parse(require("fs").readFileSync(process.argv[1])).data||[];const ks=d.map(r=>Number(r.strike));console.log("   "+process.argv[2]+": rows "+d.length+" strikes "+Math.min(...ks)+".."+Math.max(...ks)+" price "+(d[0]||{}).price+" time "+(d[0]||{}).time)})()' "$TMP/r" "$Q" 2>&1 | head -1; done
