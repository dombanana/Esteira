#!/usr/bin/env bash
# SO LEITURA -- releitura da parte 1 da 2.0 (agendada, 28/11 18h13). Reservas desde o corte (28/11 07h31):
# V1.0 (estadias de hoje em diante, mesmo resumo de 10 letras usado no bloqueio V10-...) x 2.0 (calendario, sem nome).
# Mostra so unidade, datas, tipo e origem. Avisos CANCEL-V10 e anuncios desconhecidos da 2.0. Nao muda nada.
set -u; exec 2>&1
echo "== V1.0 (estadias que valem de hoje em diante)"
cd /opt/PMS-Banana-AI/SISTEMA/api || exit 1
sudo -n /opt/esteira-nuvem/com-segredos env PMS_TRANSCRICAO_AQUECER=off PYTHONDONTWRITEBYTECODE=1 timeout 300 ../.venv/bin/python -u - <<'PY' 2>&1 | grep -vE '^(WARNING|INFO|DEBUG)'
import hashlib
from datetime import datetime, timezone
from zoneinfo import ZoneInfo
from app.main import build_state
from app.reservation.intents import OPERATIONAL_INSTANCES
from app.core.event import EventState
st = build_state(); s = st.store; tz = ZoneInfo(s.timezone); agora = datetime.now(timezone.utc)
H = lambda x: hashlib.sha256(("v20|" + str(x)).encode()).hexdigest()[:10]
for key, e in sorted(s.events.items(), key=lambda kv: kv[1].when.start):
    if e.instance in OPERATIONAL_INSTANCES or e.state not in (EventState.CONFIRMED, EventState.IN_PROGRESS) or e.when.end < agora:
        continue
    sp = getattr(e, "space", None) or getattr(e, "space_id", None) or ""
    cri = getattr(e, "created_at", None) or getattr(e, "created", None) or ""
    print(f"V10;{H(key)};{sp};{e.when.start.astimezone(tz).date()};{e.when.end.astimezone(tz).date()};{e.instance};{str(cri)[:16]}")
PY
echo; echo "== 2.0 (calendario da Ipiranga)"
ls -l /opt/dombanana-v11/dados 2>&1 | awk '{print "  "$1,$3,$NF}' | head -8
for f in /opt/dombanana-v11/dados/*.db /opt/dombanana-v11/dados/*/*.db /opt/dombanana-v11/dados/*.sqlite*; do
  [ -f "$f" ] || continue
  python3 - "$f" <<'PY' 2>&1 | head -80
import sqlite3, sys
f = sys.argv[1]
try:
    c = sqlite3.connect(f"file:{f}?mode=ro", uri=True); c.row_factory = sqlite3.Row
    t = [r[0] for r in c.execute("SELECT name FROM sqlite_master WHERE type IN ('table','view')")]
except Exception as ex:
    print(f"  {f}: nao abriu ({type(ex).__name__})"); sys.exit()
if "reservas" not in t:
    print(f"  {f}: sem reservas"); sys.exit()
print(f"  arquivo: {f}")
cols = [r[1] for r in c.execute("PRAGMA table_info(reservas)")]
print("  colunas:", [x for x in cols if x not in ("nome", "documento", "telefone", "email", "hospede")])
for r in c.execute("SELECT * FROM reservas ORDER BY 1"):
    d = dict(r)
    ref = str(d.get("ref") or "")
    if ref.startswith("V10-") or ref.startswith("equipe-bloq-virada"):
        continue
    print("  R20;" + ";".join(str(d.get(k, "")) for k in ("ref", "unidade", "chegada", "saida", "tipo", "estado", "origem", "canal", "criado_em")
                              ).replace(ref, ref[:4] + "…" if not ref.startswith(("V10", "equipe")) else ref))
for r in c.execute("SELECT tipo, estado, COUNT(*) n FROM reservas GROUP BY tipo, estado"):
    print(f"  total 2.0: {r['tipo']} {r['estado']}: {r['n']}")
if "config" in t:
    for r in c.execute("SELECT chave, valor FROM config WHERE chave LIKE '%alarme%' OR chave LIKE '%desconhec%'"):
        v = str(r["valor"])
        print(f"  config {r['chave']}: {len(v)} letras; CANCEL-V10 x{v.count('CANCEL-V10')}; desconhecido x{v.lower().count('desconhec')}")
for tab in [x for x in t if x.startswith(("diario", "h_diario", "n_diario"))]:
    cs = [r[1] for r in c.execute(f"PRAGMA table_info({tab})")]
    col = "o_que" if "o_que" in cs else cs[1]
    q = f"SELECT {col} o, COUNT(*) n FROM {tab} WHERE {col} LIKE '%CANCEL%' OR {col} LIKE '%desconhec%' OR {col} LIKE '%alarme%' GROUP BY {col}"
    for r in c.execute(q):
        print(f"  diario {tab}: {r['o']} x{r['n']}")
PY
done
echo; echo "== servicos: V1.0 $(systemctl is-active pms-banana-ai) | 2.0 $(systemctl is-active dbv11-integracao) | calendario $(systemctl is-active dbv11-calendario.timer)"
journalctl -u dbv11-calendario.service --since "-3h" --no-pager -o cat 2>/dev/null | grep -E '^\{' | tail -3
