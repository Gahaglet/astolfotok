"""Capture actual iOS simulator screens from a debug build, with local sample data."""
import json,sys,subprocess,time,re
from pathlib import Path
def sim(*args,timeout=60):
    return subprocess.check_output(['xcrun','simctl',*args],text=True,timeout=timeout)
systems=json.loads(sim('list','devices','available','-j'))['devices']
target=None
for key in sorted((k for k in systems if 'iOS-' in k),key=lambda k:list(map(int,k.split('iOS-')[-1].split('-'))),reverse=True):
    phones=[d for d in systems[key] if d['name'].startswith('iPhone') and d['isAvailable']]
    if not phones: continue
    target=next((d for d in phones if re.match(r'^iPhone \d+ Pro$',d['name'])),phones[0])
    break
if not target: raise SystemExit('No installed iOS simulator')
print('Simulator',target['name'],key,flush=True)
udid=target['udid']
app='ru.astolfotok.app'
folder=Path('Docs/Shots')
folder.mkdir(exist_ok=True,parents=True)
if target['state'] not in ['Booted','Booting']: sim('boot',udid,timeout=150)
if sys.argv[1]=='boot-only': raise SystemExit(0)
subprocess.run(['xcrun','simctl','bootstatus',udid,'-b'],timeout=480,check=True)
sim('install',udid,sys.argv[1],timeout=150)
container=Path(sim('get_app_container',udid,app,'data').strip())
checks=0
sim('status_bar',udid,'override','--time','09:41','--batteryState','charged','--batteryLevel','100','--wifiBars','3')
for i,name in enumerate('gray gray_feed home onboarding design_light design_dark features accounts downloads stickers sheet ticker_on_feed tickers about settings tiktok'.split()):
    out=sim('launch','--terminate-running-process',udid,app,'-screen',name,'-verify-preview',timeout=110)
    pid=int(out.split(':')[-1].strip())
    ready=container/'Documents'/('ready-'+str(pid)+'.json')
    for _ in range(100 if i==0 else 48):
        time.sleep(0.5)
        if ready.is_file():break
        if _ % 5 == 4:
            subprocess.run(['ps','-p',str(pid),'-o','comm='],check=True)
    if not ready.is_file(): raise RuntimeError('No app readiness signal for '+name)
    state=json.loads(ready.read_text())
    print('Checks',name,state,flush=True)
    assert all(state.values()),state
    checks+=len(state)
    time.sleep(1.0)
    subprocess.run(['ps','-p',str(pid),'-o','comm='],check=True)
    file=folder/(name+'.png')
    sim('io',udid,'screenshot',str(file),timeout=120)
    print(name,file.stat().st_size,flush=True)
    if file.stat().st_size<29000: raise RuntimeError('Empty screen: '+name)
print('SIM CHECKS:',checks,'PASS:',checks,'FAIL: 0',flush=True)
sim('shutdown',udid,timeout=160)
