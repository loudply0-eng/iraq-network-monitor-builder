#!/usr/bin/env python3
"""Read-only QA49 publication gate. No sign, download, secret access, deploy or file mutation."""
import argparse,base64,hashlib,json,re,struct,subprocess,tempfile,zipfile
from pathlib import Path,PurePosixPath
APK_SHA='f6525110b59974a56cf7ac9d93c480778472e58f64a0fe42dd90b4f39d0bd0d6'
APK_BYTES=51815005
PACKAGE='com.example.abrj_iraq'
CERT='f29ff0e87eabbe89ce0664727652e870eddca3acbfbfe9fab18505e0340b62b8'
PUBKEY='9QgpQzA+3JRVfiOH10GGvJI3/U2Zs+DYjn1vhqc9SxI='
LIVE='1.0.40+43'
NEW='1.0.46+49'
LIVE_SHA='b12f87b61ee2ad03695a88472c2a04105f07fa6c731c0b2beb26d536a8b17ff6'
PREFIX='https://mahmoudaljuorany.store/updates/iraq-network-monitor/'
OTA_URL=PREFIX+'version.json'
EXPECTED_PERMISSIONS=["uses-permission: name='android.permission.ACCESS_COARSE_LOCATION'", "uses-permission: name='android.permission.ACCESS_FINE_LOCATION'", "uses-permission: name='android.permission.ACCESS_NETWORK_STATE'", "uses-permission: name='android.permission.ACCESS_WIFI_STATE'", "uses-permission: name='android.permission.CHANGE_WIFI_STATE'", "uses-permission: name='android.permission.FOREGROUND_SERVICE'", "uses-permission: name='android.permission.INSTALL_PACKAGES'", "uses-permission: name='android.permission.INTERNET'", "uses-permission: name='android.permission.POST_NOTIFICATIONS'", "uses-permission: name='android.permission.READ_EXTERNAL_STORAGE'", "uses-permission: name='android.permission.READ_PHONE_STATE'", "uses-permission: name='android.permission.RECEIVE_BOOT_COMPLETED'", "uses-permission: name='android.permission.REQUEST_INSTALL_PACKAGES'", "uses-permission: name='android.permission.WAKE_LOCK'", "uses-permission: name='android.permission.WRITE_EXTERNAL_STORAGE'", "uses-permission: name='com.example.abrj_iraq.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION'"]
ABIS={'arm64-v8a':(2,183),'armeabi-v7a':(1,40),'x86_64':(2,62)}
EXPECTED_AOT={'arm64-v8a': 'f62c8b7853439962bf7f1b7fc213a9e614db4c492afacfbc14504342e1a67464', 'armeabi-v7a': 'c2cb2c412721cc12e80ddba99a87954d82a78bb7e00a5d2b4603d86d0b8a5b7e', 'x86_64': 'dbd65051f3feda364228d426d9d80abe84f19c9e1afb9f828b8aa20b7f2c0a56'}
def require(c,m):
 if not c:raise ValueError(m)
def sha(b):return hashlib.sha256(b).hexdigest()
def run(*cmd):
 p=subprocess.run(cmd,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True,check=False)
 return p.returncode,p.stdout
def verified_manifest(manifest,sig,version,digest):
 m=Path(manifest).read_bytes();s=base64.b64decode(Path(sig).read_bytes().strip(),validate=True)
 require(0<len(m)<=65536 and len(s)==64,'bad manifest/signature sizes')
 key=bytes.fromhex('302a300506032b6570032100')+base64.b64decode(PUBKEY,validate=True)
 with tempfile.TemporaryDirectory() as t:
  t=Path(t);(t/'key.der').write_bytes(key);(t/'sig').write_bytes(s)
  rc,_=run('openssl','pkeyutl','-verify','-pubin','-keyform','DER','-inkey',str(t/'key.der'),'-rawin','-sigfile',str(t/'sig'),'-in',str(manifest))
 require(rc==0,'manifest is not authenticated by original OTA key')
 def unique(pairs):
  d={}
  for k,v in pairs:require(k not in d,'duplicate manifest key');d[k]=v
  return d
 v=json.loads(m,object_pairs_hook=unique)
 filename='iraq-network-monitor-'+version.replace('+','-')+'.apk'
 require(v.get('latest_version')==version and v.get('sha256')==digest and v.get('application_id')==PACKAGE and v.get('platform')=='android' and v.get('download_url')==PREFIX+filename,'manifest identity/version/hash/url mismatch')
 return sha(m)
def payload(path):
 with zipfile.ZipFile(path) as z:
  require(z.testzip() is None,'bad APK CRC')
  ns=z.namelist();require(len(ns)==len(set(ns)),'duplicate APK entry')
  require(all(n==str(PurePosixPath(n)) or (n.endswith('/') and n[:-1]==str(PurePosixPath(n))) for n in ns),'noncanonical ZIP paths')
  require(all(not n.startswith('/') and '\\' not in n and '..' not in PurePosixPath(n).parts for n in ns),'unsafe ZIP paths')
  return {n:sha(z.read(n)) for n in ns}
def check_identity(path,aapt2,zipalign):
 rc,t=run(aapt2,'dump','badging',str(path));require(rc==0,'aapt2 failed')
 m=re.search(r"^package: name='([^']+)' versionCode='([^']+)' versionName='([^']+)'",t,re.M);require(m is not None and m.groups()==(PACKAGE,'49','1.0.46'),'unexpected package/version')
 require(re.search(r"^minSdkVersion:'24'$",t,re.M) and re.search(r"^targetSdkVersion:'36'$",t,re.M),'min/target SDK changed')
 require(sorted(x for x in t.splitlines() if x.startswith('uses-permission'))==EXPECTED_PERMISSIONS,'permissions changed from signed43')
 rc,_=run(zipalign,'-c','-P','16','4',str(path));require(rc==0,'APK not aligned to 16 KiB')
 return t
def verify_unsigned(path,aapt2,zipalign,java,apksigner):
 p=Path(path);require(p.stat().st_size==APK_BYTES and sha(p.read_bytes())==APK_SHA,'candidate APK digest/size mismatch')
 files=payload(p);check_identity(p,aapt2,zipalign)
 rc,out=run(java,'-jar',apksigner,'verify','--verbose','--print-certs',str(p))
 require(rc!=0 and 'DOES NOT VERIFY' in out and not re.search(r'^Signer #[0-9]+|^Number of signers: [1-9]',out,re.M),'candidate not clean unsigned')
 with zipfile.ZipFile(p) as z,p.open('rb') as stream:
  stream.seek(z.start_dir-16);require(stream.read(16)!=b'APK Sig Block 42','candidate signing block present')
  ns=z.namelist();require(not any(re.match(r'(?i)^META-INF/[^/]+\.(RSA|DSA|EC|SF)$',n) for n in ns),'candidate contains v1 signature')
  require({n.split('/')[1] for n in ns if re.fullmatch(r'lib/[^/]+/[^/]+\.so',n)}==set(ABIS),'unexpected ABIs')
  for abi,ident in ABIS.items():
   a=z.read(f'lib/{abi}/libapp.so');f=z.read(f'lib/{abi}/libflutter.so')
   require(sha(a)==EXPECTED_AOT[abi] and PUBKEY.encode() in a and OTA_URL.encode() in a,'AOT hash or original key mismatch')
   for v in (a,f):require(v[:4]==b'\x7fELF' and v[5]==1 and (v[4],struct.unpack_from('<H',v,18)[0])==ident,'wrong ELF architecture')
  dex=[n for n in ns if re.fullmatch(r'classes(?:[0-9]+)?\.dex',n)]
  require(dex and all(z.read(n).startswith(b'dex\n') for n in dex) and any(PUBKEY.encode() in z.read(n) and OTA_URL.encode() in z.read(n) for n in dex),'missing DEX/key')
 return files
def verify_signed(path,expected,aapt2,zipalign,java,apksigner):
 check_identity(path,aapt2,zipalign)
 rc,out=run(java,'-jar',apksigner,'verify','--verbose','--print-certs',str(path))
 require(rc==0 and 'Number of signers: 1' in out and re.search(r'^Verified using v(?:2|3|3\.1) scheme .*: true$',out,re.M) and re.search(r'^Signer #1 certificate SHA-256 digest: '+CERT+r'$',out,re.M|re.I),'APK signer is not the original production certificate')
 actual=payload(path)
 require(all(actual.get(n)==h for n,h in expected.items()),'signed APK changed/removed original payload entry')
 added=set(actual)-set(expected)
 # APK signing v2/v3 can add only the signing block (no ZIP members). If v1
 # is present, permit only standard signer metadata, never another asset.
 require(all(n=='META-INF/MANIFEST.MF' or re.fullmatch(r'META-INF/[A-Za-z0-9_-]+\.(?:SF|RSA|DSA|EC)',n,re.I) for n in added),'signed APK adds unexpected payload')
 require(not any(n.startswith('META-INF/') and n.upper().endswith(('.RSA','.DSA','.EC')) for n in expected),'unexpected unsigned signature entries')
 return {'signed_sha256':sha(Path(path).read_bytes()),'signed_bytes':Path(path).stat().st_size,'same_original_payload_entries':len(expected),'added_signing_entries':sorted(added),'signer_cert_sha256':CERT}
def main():
 ap=argparse.ArgumentParser();ap.add_argument('--unsigned',required=True);ap.add_argument('--live-manifest',required=True);ap.add_argument('--live-signature',required=True);ap.add_argument('--legacy-manifest',required=True);ap.add_argument('--aapt2',required=True);ap.add_argument('--zipalign',required=True);ap.add_argument('--java',required=True);ap.add_argument('--apksigner-jar',required=True);ap.add_argument('--signed');ap.add_argument('--new-manifest');ap.add_argument('--new-signature');a=ap.parse_args()
 live=verified_manifest(a.live_manifest,a.live_signature,LIVE,LIVE_SHA)
 legacy=json.loads(Path(a.legacy_manifest).read_bytes());require(legacy.get('latest_version')==LIVE and legacy.get('sha256')==LIVE_SHA and legacy.get('download_url')=='https://mahmoudaljuorany.store/iraq-network-monitor-1.0.40-43.apk','legacy live manifest mismatch')
 expected=verify_unsigned(a.unsigned,a.aapt2,a.zipalign,a.java,a.apksigner_jar)
 result={'scope':'READ_ONLY_GATE; no signing or publication','base_live_manifest_sha256':live,'base_live_version':LIVE,'candidate_version':NEW,'candidate_sha256':APK_SHA,'candidate_payload_entries':len(expected),'original_ota_public_key':PUBKEY}
 require(bool(a.new_manifest)==bool(a.new_signature),'new manifest and signature must be provided together')
 if a.signed:
  result.update(verify_signed(a.signed,expected,a.aapt2,a.zipalign,a.java,a.apksigner_jar))
  require(a.new_manifest and a.new_signature,'signed candidate requires exact new signed OTA manifest for publish gate')
  result['new_manifest_sha256']=verified_manifest(a.new_manifest,a.new_signature,NEW,result['signed_sha256'])
  result['state']='SIGNED_CANDIDATE_AND_MANIFEST_MATCH; repeat live gate immediately before any deploy'
 else:
  require(not a.new_manifest,'new manifest without signed candidate')
  result['state']='UNSIGNED_CANDIDATE_VALID; no signing or publication permitted by this gate alone'
 print(json.dumps(result,indent=2))
if __name__=='__main__':
 main()
