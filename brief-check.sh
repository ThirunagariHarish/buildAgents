#!/usr/bin/env bash
# Read-only: after the Today brief deploys, wait for its job, then sign in and check the page's data. Counts, levels and statuses only.
set -uo pipefail
NS=unusual-options-detector
SITE=https://$NS.cashflowus.com
KC="kubectl --kubeconfig ${KCFG} --request-timeout=60s"; K="$KC -n $NS"
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
Q() { $K exec -i statefulset/$NS-db -c postgres -- sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -At -F " | "' 2>&1; }
echo "health: $(curl -s --max-time 20 $SITE/api/health | cut -c1-120); now ET: $(TZ=America/New_York date '+%a %T')"
for i in $(seq 1 ${WAIT:-40}); do
  N=$(echo "SELECT count(*) FROM brief_data" | Q); [ "${N:-0}" -ge "${NEED:-8}" ] 2>/dev/null && break; sleep 15
done
echo "documents: $(echo "SELECT key, to_char(now() - read_at, 'HH24:MI:SS'), pg_column_size(data) FROM brief_data ORDER BY key" | Q | tr '\n' ';')"
echo "brief feeds: $(echo "SELECT key, to_char(now() - read_at, 'HH24:MI:SS') FROM markets_state WHERE key LIKE 'feed:brief%' ORDER BY 1" | Q | tr '\n' ';')"
echo "worker brief lines:"; $K logs deploy/$NS-worker --since=30m 2>/dev/null | grep -E '"msg":"brief' | tail -5 | cut -c1-420
$K get secret $NS-env -o json | node -e 'let s="";process.stdin.on("data",d=>s+=d).on("end",()=>{const d=JSON.parse(s).data;const v=k=>Buffer.from(d[k],"base64").toString();require("fs").writeFileSync(process.argv[1],JSON.stringify({email:v("FIRST_ADMIN_EMAIL"),password:v("FIRST_ADMIN_PASSWORD")}))})' "$TMP/l.json"
echo "admin sign-in: $(curl -s -o /dev/null -c "$TMP/jar" -w '%{http_code}' --max-time 20 -X POST "$SITE/api/auth/sign-in/email" -H 'Content-Type: application/json' -H "Origin: $SITE" --data-binary @"$TMP/l.json")"
rm -f "$TMP/l.json"
G() { curl -s -o "$TMP/r" -b "$TMP/jar" -w '%{http_code} %{time_total}s' --max-time 40 "$SITE$1"; }
J() { node -e '(function(){let j;try{j=JSON.parse(require("fs").readFileSync(process.argv[1]))}catch{console.log("not json");return}try{console.log(String(eval(process.argv[2])).slice(0,900))}catch(e){console.log("shape: "+String(e).slice(0,160))}})()' "$TMP/r" "$1"; }
echo "brief -> $(G /api/trader/brief)"
J '"phase="+j.phase+" session="+(j.session&&j.session.date)+" to_open="+j.minutes_to_open+" live="+j.live+" quotes_at="+String(j.quotes_at).slice(11,19)'
J '"indexes="+j.indexes.map(i=>i.ticker+":"+i.last+"/"+(i.change===null?"na":(100*i.change).toFixed(2))+"/"+i.session).join(",")+" spx="+(j.spx.level&&Math.round(j.spx.level))+" ratio="+(j.spx.ratio&&j.spx.ratio.toFixed(4))+" premarket="+JSON.stringify(j.premarket)+" last_session="+JSON.stringify(j.last_session)'
J '"range: spot="+j.range.spot+" move="+(j.range.move&&(100*j.range.move.pct).toFixed(2)+"% "+j.range.move.low.toFixed(2)+".."+j.range.move.high.toFixed(2)+" iv="+j.range.move.iv+" min="+j.range.move.minutes_left)+" expiry="+j.range.expiry+" vol_date="+j.range.vol_date+" iv30="+j.range.iv30+" rank="+j.range.iv_rank+" rv="+j.range.realised+" skew="+j.range.skew+" levels="+(j.range.odds?j.range.odds.levels.map(l=>l.key+":"+l.price.toFixed(1)+":"+(100*l.close_above).toFixed(0)).join(","):"none")+" record="+j.range.record.inside+"/"+j.range.record.graded'
for T in spy spx; do J '(function(v){const g=v.levels;return "near="+JSON.stringify(v.near)+" gamma '$T': as_of="+v.as_of+" "+(g?"spot="+g.spot.toFixed(1)+" regime="+g.regime+" call_wall="+g.call_wall+" put_wall="+g.put_wall+" flip="+(g.flip&&g.flip.toFixed(1))+" magnet="+g.magnet+" strikes="+g.strikes.length+" strike_range="+g.strikes[0].strike+".."+g.strikes[g.strikes.length-1].strike:"no levels")+" pct="+v.net_percentile+" nearest="+JSON.stringify(v.nearest_expiry)+" vendor="+JSON.stringify(v.vendor)})(j.gamma.'$T')'; done
J '"by_regime="+JSON.stringify(j.gamma.by_regime)+" gap="+j.gap.value+" basis="+j.gap.basis+" sessions="+j.gap.sessions+" since="+j.gap.since+" similar="+(j.gap.similar?JSON.stringify(j.gap.similar.all):"none")'
J '"cross="+j.cross.map(c=>c.ticker+":"+(c.change===null?"na":(100*c.change).toFixed(2))+":"+c.read.impact+":"+(c.link?c.link.corr.toFixed(2)+"/"+c.link.days:"nolink")).join(",")+" btc="+JSON.stringify(j.btc)+" yields="+JSON.stringify(j.yields)'
J '"events: date="+j.events.date+" today="+j.events.today.map(e=>e.event.slice(0,28)+":"+e.risk).join("|")+" ahead="+j.events.ahead.length+" exp="+j.events.expiration+" earn_before="+j.events.earnings_before.map(e=>e.ticker).join(",")+" earn_after="+j.events.earnings_after.map(e=>e.ticker).join(",")+" fed="+JSON.stringify({decision:j.fed.decision,blackout:j.fed.blackout,speeches:j.fed.speeches.length,headlines:j.fed.headlines.length,tones:j.fed.headlines.map(h=>h.tone[0]).join("")})'
J '"news="+j.news.items.length+" major="+j.news.items.filter(n=>n.major).length+" in_play="+j.in_play.rows.map(r=>r.ticker+":"+(100*r.gap).toFixed(1)+":"+(r.rel_volume===null?"na":(100*r.rel_volume).toFixed(0))+(r.earnings?":E":"")+(r.headline?":H":"")).join(",")'
J '"flow: date="+j.flow.date+" top="+j.flow.top.map(t=>t.ticker).join(",")+" impact="+j.flow.net_impact.map(t=>t.ticker+":"+Math.round(t.net_premium/1e6)).join(",")+" oi="+j.flow.oi.map(o=>o.ticker+" "+o.strike+o.option_type+" +"+o.oi_change+" "+(o.bought_share===null?"na":(100*o.bought_share).toFixed(0))).join(";")+" oi_date="+j.flow.oi_date+" chatter="+(j.chatter?j.chatter.length:"off")+" direction="+j.direction.lean+" macro="+(j.macro.summary||"").length'
echo "status -> $(G /api/trader/status) $(J '"market="+j.market+" late="+j.late+" brief="+j.feeds.filter(f=>f.key.startsWith("brief")).map(f=>f.key+":"+f.state).join(",")')"
for P in / /options "/options?view=swing" "/?view=swing" /direction /chatter /news /macro /status /me; do printf "%s -> %s; " "$P" "$(curl -s -o "$TMP/p" -b "$TMP/jar" -w '%{http_code}' --max-time 30 "$SITE$P")"; done; echo
echo "recent web errors: $($K logs deploy/$NS --since=15m 2>/dev/null | grep -i -E 'error|unhandled' | tail -4 | sed -E 's/[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+/<email>/g' | cut -c1-260)"
echo "recent worker errors: $($K logs deploy/$NS-worker --since=30m 2>/dev/null | grep -i -E 'failed|unhandled' | tail -5 | cut -c1-300)"
G /api/trader/brief >/dev/null; echo "ai -> $(J '"state="+j.ai.state+" error="+j.ai.error+" written="+String(j.ai.written_at).slice(0,19)+" model="+j.ai.model+" headlines="+j.ai.headlines+" lean="+(j.ai.output?j.ai.output.lean:"none")+" stories="+(j.ai.output?j.ai.output.stories.length:0)')"
echo "settings page -> $(curl -s -o "$TMP/p" -b "$TMP/jar" -w '%{http_code}' --max-time 30 "$SITE/admin/settings"); key row present: $(grep -c 'Anthropic API key' "$TMP/p")"
echo "in play detail: $(G /api/trader/brief >/dev/null; J 'j.in_play.rows.map(r=>r.ticker+" last="+r.last+" prev="+r.prev_close+" vol="+r.volume+" avg="+Math.round(r.avg30_volume||0)+" e="+r.earnings+" s="+r.score.toFixed(1)).join("; ")')"
echo "brief step lines (4h): $($K logs deploy/$NS-worker --since=4h 2>/dev/null | grep -E '"msg":"brief' | tail -4 | cut -c1-300 | tr '\n' ' ')"
echo "log doc: $(echo "SELECT jsonb_array_length(data->'rows'), data->'rows'->-1->>'date', data->'rows'->-1->>'spot', data->'rows'->-1->>'em_pct', data->'rows'->-1->>'low', data->'rows'->-1->>'high', data->'rows'->-1->>'regime', data->'rows'->-1->>'gap', data->'rows'->-1->>'close', to_char((data->'rows'->-1->>'logged_at')::timestamptz AT TIME ZONE 'America/New_York', 'HH24:MI') FROM brief_data WHERE key = 'log'" | Q | tr '\n' ';')"
echo "quotes cadence: $(echo "SELECT to_char(now() - read_at, 'MI:SS') FROM brief_data WHERE key = 'quotes'" | Q); vol/gamma dates: $(echo "SELECT key, data->>'date', data->>'as_of', to_char(now() - read_at, 'HH24:MI:SS') FROM brief_data WHERE key IN ('vol:SPY','gamma:SPY','gamma:SPX','flow') ORDER BY 1" | Q | tr '\n' ';')"
