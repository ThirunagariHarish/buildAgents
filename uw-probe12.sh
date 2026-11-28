#!/usr/bin/env bash
# Read-only: which vendor and free public endpoints can feed a morning brief. Statuses, field names and one short sample row each.
set -uo pipefail
KC="kubectl --kubeconfig ${KCFG} --request-timeout=60s"
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
T=$($KC -n selfagentbot get secret selfagentbot-credentials -o jsonpath='{.data.UNUSUAL_WHALES_API_TOKEN}' | base64 -d | tr -d '\r\n ')
B=https://api.unusualwhales.com
SHOW='(function(){let j;try{j=JSON.parse(require("fs").readFileSync(process.argv[1]))}catch{console.log("   not json: "+require("fs").readFileSync(process.argv[1],"utf8").slice(0,160).replace(/\s+/g," "));return}let d=j.data!==undefined?j.data:j;const top=Object.keys(j).join(",");if(Array.isArray(d)){const f=d[0]||{};console.log("   top["+top+"] rows "+d.length+" keys "+Object.keys(f).join(","));console.log("   first "+JSON.stringify(f).slice(0,+process.argv[2]||340));if(d.length>1)console.log("   last "+JSON.stringify(d[d.length-1]).slice(0,200))}else{console.log("   top["+top+"] object keys "+Object.keys(d||{}).slice(0,60).join(","));console.log("   body "+JSON.stringify(d).slice(0,+process.argv[2]||340))}})()'
P() { echo "$1 -> $(curl -s --max-time 60 -o "$TMP/r" -w '%{http_code} %{size_download}b' -H "Authorization: Bearer $T" -H 'Accept: application/json' "$B$1")"; node -e "$SHOW" "$TMP/r" "${2:-340}" 2>&1 | head -4; }
FRI=$(date -u -d "last friday" +%Y-%m-%d); [ "$(date -u +%u)" = 5 ] && FRI=$(date -u +%Y-%m-%d)
echo "now ET $(TZ=America/New_York date '+%a %F %T'); last friday $FRI"
echo "## api list"
curl -s --max-time 60 -o "$TMP/o" -w 'openapi %{http_code} %{size_download}b\n' "$B/api/openapi"
node -e '(function(){const t=require("fs").readFileSync(process.argv[1],"utf8");let p=[];try{p=Object.keys(JSON.parse(t).paths||{})}catch{p=[...new Set((t.match(/^\s{2}\/api\/[^:\s]+/gm)||[]).map(s=>s.trim()))]}console.log("paths "+p.length);console.log(p.join(" "))})()' "$TMP/o" 2>&1 | cut -c1-9000
echo "## SPY and SPX gamma"
for TK in SPY SPX; do
P "/api/stock/$TK/spot-exposures/strike"
P "/api/stock/$TK/spot-exposures"
P "/api/stock/$TK/greek-exposure"
P "/api/stock/$TK/greek-exposure/strike"
P "/api/stock/$TK/greek-exposure/expiry"
P "/api/stock/$TK/max-pain"
P "/api/stock/$TK/interpolated-iv"
P "/api/stock/$TK/volatility/term-structure"
P "/api/stock/$TK/volatility/stats"
P "/api/stock/$TK/iv-rank"
P "/api/stock/$TK/stock-state"
P "/api/stock/$TK/ohlc/1d?limit=5"
P "/api/stock/$TK/expiry-breakdown"
P "/api/stock/$TK/oi-per-strike"
P "/api/stock/$TK/flow-per-strike"
P "/api/stock/$TK/nope"
P "/api/stock/$TK/oi-change"
done
EXP=$(node -e 'const j=JSON.parse(require("fs").readFileSync(process.argv[1]));console.log(((j.data||[])[0]||{}).expires||((j.data||[])[0]||{}).expiry||"")' <(curl -s --max-time 60 -H "Authorization: Bearer $T" "$B/api/stock/SPY/expiry-breakdown") 2>/dev/null)
echo "nearest SPY expiry seen: $EXP"
P "/api/stock/SPY/spot-exposures/expiry-strike?expirations[]=$EXP"
P "/api/stock/SPY/atm-chains?expirations[]=$EXP"
P "/api/stock/SPY/option-contracts?expiry=$EXP&limit=5"
P "/api/stock/VIX/stock-state"; P "/api/stock/VIX/ohlc/1d?limit=3"; P "/api/stock/VIX/volatility/term-structure"
echo "## history and pre-market bars"
curl -s --max-time 60 -o "$TMP/r" -H "Authorization: Bearer $T" "$B/api/stock/SPY/ohlc/1d?limit=2500"
node -e '(function(){const d=JSON.parse(require("fs").readFileSync(process.argv[1])).data||[];const mt={};for(const r of d)mt[r.market_time]=(mt[r.market_time]||0)+1;console.log("SPY 1d rows "+d.length+" market_time "+JSON.stringify(mt)+" span "+String((d[d.length-1]||{}).start_time).slice(0,10)+" .. "+String((d[0]||{}).start_time).slice(0,10)+" keys "+Object.keys(d[0]||{}).join(","))})()' "$TMP/r"
curl -s --max-time 60 -o "$TMP/r" -H "Authorization: Bearer $T" "$B/api/stock/SPY/ohlc/1m?date=$FRI&limit=2500"
node -e '(function(){const d=JSON.parse(require("fs").readFileSync(process.argv[1])).data||[];const mt={};const vol={};for(const r of d){mt[r.market_time]=(mt[r.market_time]||0)+1;vol[r.market_time]=(vol[r.market_time]||0)+Number(r.volume||0)}console.log("SPY 1m friday rows "+d.length+" by session "+JSON.stringify(mt)+" volume "+JSON.stringify(vol)+" span "+String((d[d.length-1]||{}).start_time).slice(0,16)+" .. "+String((d[0]||{}).start_time).slice(0,16))})()' "$TMP/r"
for TK in TLT UUP GLD USO HYG VIXY IBIT IWM QQQ DIA; do printf "%s 1d -> %s; " $TK "$(curl -s --max-time 60 -o /dev/null -w '%{http_code}' -H "Authorization: Bearer $T" "$B/api/stock/$TK/ohlc/1d?limit=5")"; done; echo
echo "## movers, screeners, positioning"
P "/api/screener/stocks?limit=5"  700
P "/api/screener/stocks?limit=5&order=premarket_volume&order_direction=desc" 200
P "/api/screener/stocks?limit=5&order=relative_volume&order_direction=desc" 200
P "/api/screener/stocks?limit=5&order=perc_change&order_direction=desc&min_marketcap=2000000000" 200
P "/api/screener/option-contracts?limit=3" 500
P "/api/market/top-net-impact?limit=5"
P "/api/market/oi-change?limit=5" 500
P "/api/market/total-options-volume?limit=3"
P "/api/market/spike"
P "/api/market/correlations?tickers=SPY,TLT,UUP,GLD,USO&interval=3M"
P "/api/market/movers"
P "/api/market/market-tide"
P "/api/market/sector-etfs" 260
P "/api/market/insider-buy-sells?limit=2" 160
P "/api/market/fda-calendar?limit=2" 200
echo "## calendar, earnings, news"
curl -s --max-time 60 -o "$TMP/r" -H "Authorization: Bearer $T" "$B/api/market/economic-calendar"
node -e '(function(){const d=JSON.parse(require("fs").readFileSync(process.argv[1])).data||[];const ty={};for(const r of d)ty[r.type]=(ty[r.type]||0)+1;console.log("calendar rows "+d.length+" keys "+Object.keys(d[0]||{}).join(",")+" types "+JSON.stringify(ty)+" span "+String((d[0]||{}).time).slice(0,10)+" .. "+String((d[d.length-1]||{}).time).slice(0,10));for(const t of Object.keys(ty)){const r=d.find(x=>x.type===t);console.log("   "+t+": "+JSON.stringify(r).slice(0,260))}})()' "$TMP/r"
P "/api/earnings/premarket?date=$(date -u -d 'next monday' +%F)&limit=3" 500
P "/api/earnings/afterhours?date=$(date -u -d 'next monday' +%F)&limit=3" 200
P "/api/news/headlines?limit=3" 400
P "/api/news/headlines?limit=3&major_only=true" 300
P "/api/news/headlines?limit=3&search_term=Fed" 300
P "/api/darkpool/SPY?limit=2" 300
P "/api/stock/SPY/net-prem-ticks" 240
P "/api/stock/SPY/options-volume?limit=2" 500
P "/api/stock/SPY/volume-oi-expiry" 240
P "/api/stock/SPY/info" 400
echo "## free public sources"
PUB() { echo "$1 -> $(curl -s -L --max-time 40 -A 'Mozilla/5.0 (compatible; data-check)' -o "$TMP/p" -w '%{http_code} %{size_download}b %{content_type}' "$1")"; head -c ${2:-420} "$TMP/p" | tr '\n\r' '  ' | cut -c1-${2:-420}; echo; }
PUB "https://www.federalreserve.gov/feeds/speeches.xml" 700
PUB "https://www.federalreserve.gov/feeds/press_monetary.xml" 500
PUB "https://www.federalreserve.gov/feeds/s_t_testimony.xml" 300
PUB "https://fred.stlouisfed.org/graph/fredgraph.csv?id=VIXCLS&cosd=$(date -u -d '10 days ago' +%F)" 300
PUB "https://cdn.cboe.com/api/global/delayed_quotes/quotes/_VIX.json" 500
PUB "https://cdn.cboe.com/api/global/delayed_quotes/quotes/_SPX.json" 300
PUB "https://cdn.cboe.com/api/global/delayed_quotes/options/_SPX.json" 300
PUB "https://www.cboe.com/us/options/market_statistics/daily/" 120
PUB "https://home.treasury.gov/resource-center/data-chart-center/interest-rates/daily-treasury-rates.csv/all/$(date -u +%Y%m)?type=daily_treasury_yield_curve&field_tdr_date_value_month=$(date -u +%Y%m)&page&_format=csv" 300
