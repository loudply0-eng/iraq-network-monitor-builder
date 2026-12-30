"""Disabled offline preflight; no download, signing, deployment or credential access."""
import base64, json, re, subprocess, tempfile
from pathlib import Path
OWNER=277810005
REPO_ID=1466204752
REPO='loudply0-eng/iraq-network-monitor-builder'
PUB='9QgpQzA+3JRVfiOH10GGvJI3/U2Zs+DYjn1vhqc9SxI='
PREFIX='https://mahmoudaljuorany.store/updates/iraq-network-monitor/'
PACKAGE='com.example.abrj_iraq'
def require(q,m):
    if not q: raise ValueError(m)
def version(t):
    m=re.fullmatch(r'(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\+(0|[1-9][0-9]*)',t)
    require(m is not None,'invalid version')
    v=tuple(map(int,m.groups()))
    require(0<v[3]<=2100000000,'invalid versionCode')
    return v
def context(p):
    require(all(type(p.get(k)) is int for k in ('repo_id','owner','actor','trigger_actor','attempt','env_owner')),'noninteger context identity/attempt')
    require(p['repo']==REPO and p['repo_id']==REPO_ID,'repo mismatch')
    require(p['owner']==OWNER and p['actor']==OWNER and p['trigger_actor']==OWNER,'wrong owner')
    require(p['branch']=='refs/heads/main' and p['protected'] is True and p['attempt']==1,'unprotected/retry')
    require(p['env_owner']==OWNER and p['env_main_only'] is True and p['env_admin_bypass'] is False,'insecure environment')
    require(re.fullmatch('[a-f0-9]{40}',p['source_sha']) and p['sha']==p['source_sha'] and p['qa_sha']==p['sha'] and p['qa_result']=='success','QA/source mismatch')
def json_unique(data):
    def pairs(xs):
        d={}
        for k,v in xs:
            require(k not in d,'duplicate JSON key')
            d[k]=v
        return d
    require(0<len(data)<=65536,'manifest size')
    return json.loads(data,object_pairs_hook=pairs)
def verify_manifest(raw,sig,legacy):
    s=base64.b64decode(sig.strip(),validate=True)
    require(len(s)==64,'invalid signature size')
    k=bytes.fromhex('302a300506032b6570032100')+base64.b64decode(PUB,validate=True)
    with tempfile.TemporaryDirectory() as d:
        d=Path(d)
        for n,b in [('key.der',k),('manifest',raw),('sig',s)]: (d/n).write_bytes(b)
        r=subprocess.run(['openssl','pkeyutl','-verify','-pubin','-keyform','DER','-inkey',str(d/'key.der'),'-rawin','-sigfile',str(d/'sig'),'-in',str(d/'manifest')],capture_output=True)
        require(r.returncode==0,'original OTA signature mismatch')
    m=json_unique(raw); l=json_unique(legacy)
    require(m['application_id']==PACKAGE and m['platform']=='android','wrong manifest identity')
    version(m['latest_version'])
    name='iraq-network-monitor-'+m['latest_version'].replace('+','-')+'.apk'
    require(m['download_url']==PREFIX+name and l['download_url']=='https://mahmoudaljuorany.store/'+name,'wrong OTA path')
    require(re.fullmatch('[a-f0-9]{64}',m['sha256']) and l['sha256']==m['sha256'] and l['latest_version']==m['latest_version'],'legacy head mismatch')
    return m
def qualify(intent,p,manifest):
    require(intent.get('enabled') is True,'intent disabled')
    context(p)
    require(intent['source_sha']==p['sha'],'intent mismatch')
    require(intent['expected_live_version']==manifest['latest_version'] and intent['expected_live_sha256']==manifest['sha256'],'stale predecessor')
    a,b=version(intent['candidate']),version(manifest['latest_version'])
    require(a[:3]>=b[:3] and a[3]>b[3],'regression or non-increasing Android code')
    return True
