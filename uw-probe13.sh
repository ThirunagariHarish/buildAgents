#!/usr/bin/env bash
# Read-only, second pass: futures, ready-made gamma levels, the probability distribution, the daily report and the stock screener. Field names and one short sample each.
set -uo pipefail
KC="kubectl --kubeconfig ${KCFG} --request-timeout=60s"
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
T=$($KC -n selfagentbot get secret selfagentbot-credentials -o jsonpath='{.data.UNUSUAL_WHALES_API_TOKEN}' | base64 -d | tr -d '\r\n ')
B=https://api.unusualwhales.com
SHOW='(function(){let j;try{j=JSON.parse(require("fs").readFileSync(process.argv[1]))}catch{console.log("   not json: "+require("fs").readFileSync(process.argv[1],"utf8").slice(0,+process.argv[2]||160).replace(/\s+/g," "));return}let d=j.data!==undefined?j.data:j;const top=Object.keys(j).slice(0,12).join(",");if(Array.isArray(d)){const f=d[0]||{};console.log("   top["+top+"] rows "+d.length+" keys "+Object.keys(f).join(","));console.log("   first "+JSON.stringify(f).slice(0,+process.argv[2]||340));if(d.length>1)console.log("   last "+JSON.stringify(d[d.length-1]).slice(0,260))}else{console.log("   top["+top+"] object keys "+Object.keys(d||{}).slice(0,80).join(","));console.log("   body "+JSON.stringify(d).slice(0,+process.argv[2]||340))}})()'
P() { echo "$1 -> $(curl -s -g --max-time 60 -o "$TMP/r" -w '%{http_code} %{size_download}b %{time_total}s' -H "Authorization: Bearer $T" -H 'Accept: application/json' "$B$1")"; node -e "$SHOW" "$TMP/r" "${2:-340}" 2>&1 | head -4; }
echo "now ET $(TZ=America/New_York date '+%a %F %T')"
echo "## futures"
P "/api/futures/contracts" 600
node -e '(function(){const j=JSON.parse(require("fs").readFileSync(process.argv[1]));const d=j.data||[];const k=Object.keys(d[0]||{});const sym=k.find(x=>/symbol|contract|ticker|code/i.test(x));const root=k.find(x=>/root|product|underlying|group/i.test(x));console.log("   symbol field "+sym+" root field "+root);const want=/^(ES|NQ|RTY|YM|VX|ZN|ZB|ZT|CL|GC|DX|6E|BTC|MES|MNQ)/;const hit=d.filter(r=>want.test(String(r[sym]||""))||want.test(String(r[root]||"")));console.log("   matches "+hit.length+": "+hit.slice(0,40).map(r=>r[sym]).join(" "));console.log("   sample "+JSON.stringify(hit[0]||d[0]).slice(0,500))})()' "$TMP/r" 2>&1 | head -4
cp "$TMP/r" "$TMP/contracts"
ES=$(node -e '(function(){const j=JSON.parse(require("fs").readFileSync(process.argv[1]));const d=j.data||[];const k=Object.keys(d[0]||{});const sym=k.find(x=>/symbol|contract|ticker|code/i.test(x));const hit=d.map(r=>String(r[sym]||"")).filter(s=>/^ES[FGHJKMNQUVXZ]\d/.test(s)).sort();console.log(hit[0]||"")})()' "$TMP/contracts" 2>/dev/null)
echo "front ES guess: [$ES]"
for C in "$ES" ES ESZ6 ESZ26 ESH7 "ES1!" NQZ6 VXZ6 ZNZ6 CLF7 GCZ6; do [ -n "$C" ] && { P "/api/futures/$C/stats" 400; P "/api/futures/$C/candles" 300; }; done 2>&1 | head -70
P "/api/futures/flow?limit=2" 300
P "/api/futures/display_factors" 300
echo "## ready-made levels and distribution"
for TK in SPY SPX; do
P "/api/stock/$TK/gex-levels" 700
P "/api/stock/$TK/interpolated-iv/distribution" 700
P "/api/stock/$TK/volatility/term-structure/distribution" 500
P "/api/stock/$TK/volatility/context" 600
P "/api/stock/$TK/volatility/character" 500
P "/api/stock/$TK/volatility/anomaly" 400
P "/api/stock/$TK/volatility/option-sentiment" 400
P "/api/stock/$TK/volatility/variance-risk-premium" 300
P "/api/stock/$TK/option-stance" 500
P "/api/stock/$TK/options-pulse" 500
P "/api/stock/$TK/quote" 400
P "/api/stock/$TK/historical-risk-reversal-skew?delta=25&expiry=$(date -u -d 'next friday' +%F)" 300
P "/api/stock/$TK/option/stock-price-levels" 300
P "/api/stock/$TK/stock-volume-price-levels" 300
P "/api/stock/$TK/unusualness" 400
P "/api/stock/$TK/greek-flow" 300
done
P "/api/stock/SPXW/expiry-breakdown" 200
P "/api/stock/SPXW/volatility/term-structure" 300
P "/api/group-flow/mag7/greek-flow" 300
P "/api/net-flow/expiry" 300
echo "## market"
P "/api/market/daily-report" 1500
P "/api/economy/cpi" 300; P "/api/economy/fed-funds" 200; P "/api/economy/treasury-yield" 300; P "/api/economy/vix" 200
P "/api/commodities/wti" 300; P "/api/commodities/gold" 300; P "/api/commodities/crude-oil" 200
P "/api/crypto/BTC-USD/state" 300; P "/api/crypto/BTCUSD/state" 300
P "/api/seasonality/market" 400
P "/api/lit-flow/recent?limit=2" 200
P "/api/stock/SPY/flow-recent?limit=2" 200
echo "## stock screener"
curl -s -g --max-time 60 -o "$TMP/r" -H "Authorization: Bearer $T" "$B/api/screener/stocks?limit=3&order=bogus"
echo "order variants: $(tr -d '`' < "$TMP/r" | sed -E 's/.*expected one of //' | cut -c1-9000)"
curl -s -g --max-time 60 -o "$TMP/r" -H "Authorization: Bearer $T" "$B/api/screener/stocks?limit=3&order=volume&order_direction=desc&min_marketcap=1000000000"
node -e '(function(){const d=JSON.parse(require("fs").readFileSync(process.argv[1])).data||[];const f=d[0]||{};const k=Object.keys(f).sort();console.log("all keys ("+k.length+"): "+k.join(","));const pick=k.filter(x=>/pre|post|after|gap|perc|volume$|^volume|close|price|open|high|low|ticker|name|marketcap|sector|earn|issue|type|time|date|last|bid$|ask$/.test(x)&&!/gex|oi|option|call|put|insider|growth|week_|month|year|eps|dividend|iv|vol_/.test(x));const o={};for(const x of pick)o[x]=f[x];console.log("price-like fields of row 1: "+JSON.stringify(o).slice(0,1800))})()' "$TMP/r"
for Q in "order=volume&order_direction=desc&min_marketcap=1000000000" "order=relative_volume&order_direction=desc&min_marketcap=1000000000&min_volume=500000" "order=perc_change&order_direction=desc&min_marketcap=1000000000&min_volume=200000" "order=perc_change&order_direction=asc&min_marketcap=1000000000&min_volume=200000" "order=premium&order_direction=desc" "order=net_premium&order_direction=desc" "order=implied_move_perc&order_direction=desc&min_marketcap=5000000000" "min_change=0.03&min_marketcap=1000000000&order=volume&order_direction=desc" "is_s_p_500=true&order=perc_change&order_direction=desc" "issue_types[]=Common%20Stock&order=relative_volume&order_direction=desc&min_marketcap=2000000000"; do
  echo "screener ?$Q -> $(curl -s -g --max-time 60 -o "$TMP/r" -w '%{http_code} %{time_total}s' -H "Authorization: Bearer $T" "$B/api/screener/stocks?limit=8&$Q")"
  node -e '(function(){let j;try{j=JSON.parse(require("fs").readFileSync(process.argv[1]))}catch{console.log("   "+require("fs").readFileSync(process.argv[1],"utf8").slice(0,200));return}const d=j.data||[];console.log("   rows "+d.length+": "+d.map(r=>r.ticker+" "+(r.perc_change!==undefined?(100*r.perc_change).toFixed(1)+"%":"")+" rv"+(r.relative_volume?(+r.relative_volume).toFixed(1):"?")+" v"+(r.volume?Math.round(r.volume/1e6)+"m":"?")).join("; "))})()' "$TMP/r" 2>&1 | head -2
done
P "/api/screener/stocks/dsl?query=relative_volume%20%3E%203&limit=3" 300
P "/api/short_screener?limit=2" 300
P "/api/screener/analysts?limit=2" 400
