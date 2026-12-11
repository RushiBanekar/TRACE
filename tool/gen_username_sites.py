#!/usr/bin/env python3
"""Build assets/username/sites.json from three public rule sets.

Sources (clone them next to each other and pass --wmn/--sherlock/--maigret):
  WhatsMyName  wmn-data.json                         CC BY-SA 4.0
  Sherlock     sherlock_project/resources/data.json  MIT
  Maigret      maigret/resources/data.json           MIT
Policy: skip adult/dating categories, POST/PUT rules, rules carrying headers
with credentials/tokens, third-party mirror probes, disabled entries.
Output rule keys: n name, u url template ({u}), p display url, c category,
s source (w/s/m), t type (wmn|status|msg|url), ec/es/mc/ms, re regex, pr protection.
"""
import json, re, sys, argparse
from urllib.parse import urlparse

ap = argparse.ArgumentParser()
ap.add_argument('--wmn', default='/tmp/WhatsMyName/wmn-data.json')
ap.add_argument('--sherlock', default='/tmp/sh/sherlock_project/resources/data.json')
ap.add_argument('--maigret', default='/tmp/maigret/maigret/resources/data.json')
ap.add_argument('--out', default='assets/username/sites.json')
ap.add_argument('--maigret-max-rank', type=int, default=100000)
ap.add_argument('--known-out', default='')
ap.add_argument('--calibration', default='tool/calibration_sample.json')
a = ap.parse_args()
import os
bad = set()
if os.path.exists(a.calibration):
    for c in json.load(open(a.calibration)):
        if c['fake'] == 'found' or c['known'] == 'notFound': bad.add(c['s'] + '|' + c['n'])


UNOFFICIAL = ('api.x.com', 'api.twitter.com', 'graph.facebook.com', 'i.instagram.com')
MIRRORS = ('imginn', 'nitter', 'bibliogram', 'picuki', 'proxitok', 'invidious')
BAD_HDR = re.compile(r'auth|token|cookie|bearer|x-csrf|api-key', re.I)
skipped = {}
def skip(why): skipped[why] = skipped.get(why, 0) + 1

def host(u):
    h = (urlparse(u.replace('{account}', 'x').replace('{}', 'x').replace('{username}', 'x')).hostname or '').lower()
    return h[4:] if h.startswith('www.') else h

def sec_ok_hdr(h):
    return not h or not any(BAD_HDR.search(k) or BAD_HDR.search(str(v)) for k, v in h.items())

rules, seen, known = [], set(), {}
def add(r):
    if r['s'] + '|' + r['n'] in bad: skip('failed live calibration (false found or missed known account)'); return
    rules.append(r); seen.add(host(r['p']))

wmn = json.load(open(a.wmn))
for s in wmn['sites']:
    cat = s.get('cat', '')
    if 'nsfw' in cat.lower() or cat in ('dating',): skip('wmn adult/dating'); continue
    if s.get('post_body'): skip('wmn post'); continue
    if not sec_ok_hdr(s.get('headers')): skip('wmn credential header'); continue
    if any(m in s['uri_check'] for m in MIRRORS): skip('mirror'); continue
    if any(m in s['uri_check'] for m in UNOFFICIAL): skip('unofficial platform API'); continue
    if not s.get('e_string') and not s.get('m_string'): skip('wmn no string'); continue
    r = dict(n=s['name'], u=s['uri_check'].replace('{account}', '{u}'),
             p=(s.get('uri_pretty') or s['uri_check']).replace('{account}', '{u}'),
             c=cat, s='w', t='wmn', ec=s['e_code'], es=s.get('e_string', ''),
             mc=s['m_code'], ms=s.get('m_string', ''))
    if s.get('protection'): r['pr'] = s['protection']
    if s.get('strip_bad_char'): r['sb'] = s['strip_bad_char']
    if s.get('headers'): r['h'] = s['headers']
    add(r)
    if s.get('known'): known['w|'+s['name']] = s['known'][0]
n_w = len(rules)

sh = json.load(open(a.sherlock))
for name, v in sh.items():
    if not isinstance(v, dict) or 'url' not in v: continue
    if v.get('isNSFW'): skip('sherlock nsfw'); continue
    if v.get('request_method') not in (None, 'GET', 'HEAD'): skip('sherlock non-GET'); continue
    if v.get('request_payload'): skip('sherlock payload'); continue
    probe = v.get('urlProbe') or v['url']
    if any(m in probe for m in MIRRORS): skip('mirror'); continue
    if not sec_ok_hdr(v.get('headers')): skip('sherlock credential header'); continue
    if host(v['url']) in seen: skip('sherlock dup host'); continue
    et = v['errorType']
    if isinstance(et, list): skip('sherlock multi-type'); continue
    r = dict(n=name, u=probe.replace('{}', '{u}'), p=v['url'].replace('{}', '{u}'), c='', s='s')
    if et == 'status_code':
        r['t'] = 'status'
        if v.get('errorCode'): r['mc'] = v['errorCode']
    elif et == 'message':
        r['t'] = 'msg'; m = v['errorMsg']; r['ms'] = m if isinstance(m, list) else [m]
    elif et == 'response_url':
        r['t'] = 'url'; r['eu'] = v['errorUrl'].replace('{}', '{u}')
    else: skip('sherlock other type'); continue
    if v.get('regexCheck'): r['re'] = v['regexCheck']
    if v.get('headers'): r['h'] = v['headers']
    add(r)
    if v.get('username_claimed'): known['s|'+name] = v['username_claimed']
n_s = len(rules) - n_w

mg = json.load(open(a.maigret))['sites']
cands = []
for name, v in mg.items():
    if v.get('disabled'): skip('maigret disabled'); continue
    if 'url' not in v: skip('maigret engine-only'); continue
    ct = v.get('checkType')
    if ct not in ('message', 'response_url'): skip('maigret type'); continue
    if v.get('headers') or v.get('urlProbe') or v.get('requestMethod') or v.get('requestPayload'): skip('maigret probe/headers'); continue
    if v.get('requestHeadOnly') or v.get('ignore403'): pass
    tags = [t.lower() for t in v.get('tags', [])]
    if any(t in ('porn', 'erotic', 'dating', 'nsfw') for t in tags): skip('maigret adult/dating'); continue
    if any(m in v['url'] for m in MIRRORS): skip('mirror'); continue
    rank = v.get('alexaRank') or 10**9
    if rank > a.maigret_max_rank: skip('maigret low rank'); continue
    if host(v['url']) in seen: skip('maigret dup host'); continue
    if '{username}' not in v['url']: skip('maigret no template'); continue
    if ct == 'message' and not (v.get('presenseStrs') or v.get('absenceStrs')): skip('maigret no strings'); continue
    r = dict(n=name, u=v['url'].replace('{username}', '{u}'), p=v['url'].replace('{username}', '{u}'),
             c=(tags[0] if tags else ''), s='m', t='msg' if ct == 'message' else 'url')
    if ct == 'message':
        if v.get('presenseStrs'): r['es'] = v['presenseStrs']
        if v.get('absenceStrs'): r['ms'] = v['absenceStrs']
    else:
        r['eu'] = ''  # not enough info in maigret for redirect target: treat as status-like
        r['t'] = 'status'
    if v.get('regexCheck'): r['re'] = v['regexCheck']
    seen.add(host(v['url'])); cands.append((rank, r))
    if v.get('usernameClaimed'): known['m|'+name] = v['usernameClaimed']
cands.sort(key=lambda x: x[0])
for _, r in cands:
    if r['s'] + '|' + r['n'] in bad: skip('failed live calibration (false found or missed known account)'); continue
    rules.append(r)
n_m = len(rules) - n_w - n_s

json.dump({'generated_from': {'WhatsMyName': 'CC BY-SA 4.0, Micah Hoffman', 'Sherlock': 'MIT, Sherlock Project',
           'Maigret': 'MIT, Soxoj'}, 'counts': {'wmn': n_w, 'sherlock': n_s, 'maigret': n_m},
           'sites': rules}, open(a.out, 'w'), separators=(',', ':'), ensure_ascii=False)
if a.known_out: json.dump(known, open(a.known_out,'w'), indent=0)
print('rules', len(rules), 'wmn', n_w, 'sherlock', n_s, 'maigret', n_m)
for k, v in sorted(skipped.items()): print(' skipped', k, v)
