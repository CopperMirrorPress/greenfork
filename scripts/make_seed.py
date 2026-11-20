"""Build supabase/seed.sql from exported prototype listings (one JSON file per restaurant).
Usage: python3 scripts/make_seed.py <dir-of-json> > supabase/seed.sql
Only live, non-sample listings are included."""
import json, glob, os, sys

def q(v):
    if v is None: return 'null'
    if isinstance(v, bool): return 'true' if v else 'false'
    if isinstance(v, (int, float)): return str(v)
    return "'" + str(v).replace("'", "''") + "'"
def arr(a): return "array[" + ",".join(q(x) for x in a) + "]::text[]" if a else "'{}'::text[]"
def js(o): return q(json.dumps(o, ensure_ascii=False)) + "::jsonb"

rows = []
for f in sorted(glob.glob(os.path.join(sys.argv[1], '*.json'))):
    d = json.load(open(f)); rid = os.path.splitext(os.path.basename(f))[0]
    if d.get('status') == 'hidden' or d.get('sample'): continue
    s = {k: int(d.get('s', {}).get(k, 0)) for k in ['footprint','sourcing','neighborhood','workplace','certified']}
    t = d.get('type') if d.get('type') in ('Restaurant','Café','Bakery') else 'Restaurant'
    rows.append("(" + ",".join([q(rid), q(d['name']), q(t), q(d.get('metro','')), q(d.get('city','')), q(d.get('hood','')),
        q(d.get('addr','')), q(d.get('cuisine','')), q(d.get('price','')), q(d.get('web','')), q(d.get('about','')),
        js(s), q(bool(d.get('feeds'))), arr(d.get('certs') or []), js(d.get('ev') or {}), js(d.get('sources') or []),
        arr(d.get('heritage') or []), q(bool(d.get('verified'))), q(d.get('source','public-research')), q('live'),
        q(bool(d.get('premium'))), q(d.get('researchedAt')), q(d.get('openCheck','')), q(d.get('createdAt'))]) + ")")
print("-- GreenFork launch listings, scored from public research (all marked Unverified).\n"
      "insert into public.restaurants (id,name,type,metro,city,hood,addr,cuisine,price,web,about,s,feeds,certs,ev,sources,"
      "heritage,verified,source,status,premium,researched_at,open_check,created_at) values\n" + ",\n".join(rows) +
      "\non conflict (id) do nothing;")
print(f"-- {len(rows)} listings", file=sys.stderr)
