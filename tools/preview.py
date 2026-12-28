"""Capture actual iOS simulator screens from a debug build, with local sample data."""
import json,sys,subprocess,time,re
from pathlib import Path

# 14 M3 screens from the stage 2 spec (10-14 allowed): onboarding, home, features,
# design light/dark + exact gray, mascots, accounts, downloads, stickers, about,
# quick sheet over the feed, mascots over the feed and the TikTok tab.
SHOTS='home onboarding features design_light design_dark gray tickers accounts downloads stickers about sheet ticker_on_feed tiktok'.split()

def sim(*args,timeout=60):
    return subprocess.check_output(['xcrun','simctl',*args],text=True,timeout=timeout)

def dump_diagnostics(udid,reason):
    print('--- diagnostics:',reason,flush=True)
    try:
        out=subprocess.run(['xcrun','simctl','spawn',udid,'log','show','--last','3m','--style','compact',
                            '--predicate','process == "Astolfotok"'],capture_output=True,text=True,timeout=90)
        print(((out.stdout or '')+(out.stderr or ''))[-6000:],flush=True)
    except Exception as exc:
        print('log show failed:',exc,flush=True)
    try:
        out=subprocess.run(['ps','-axo','pid,comm'],capture_output=True,text=True,timeout=30)
        rows=[l for l in (out.stdout or '').splitlines() if 'Astolfotok' in l or 'SpringBoard' in l]
        print('processes:\n'+'\n'.join(rows),flush=True)
    except Exception as exc:
        print('ps failed:',exc,flush=True)
    reports=sorted((Path.home()/'Library/Logs/DiagnosticReports').glob('Astolfotok*'),
                   key=lambda p:p.stat().st_mtime,reverse=True)[:2]
    for report in reports:
        print('crash report:',report,flush=True)
        try:
            print(report.read_text(errors='replace')[:6000],flush=True)
        except Exception as exc:
            print('crash read failed:',exc,flush=True)

def alive(pid):
    return subprocess.run(['ps','-p',str(pid),'-o','comm='],capture_output=True).returncode==0

def launch(udid,app,name):
    last=None
    for attempt in range(1,4):
        try:
            out=sim('launch','--terminate-running-process',udid,app,'-screen',name,'-verify-preview',timeout=100)
            match=re.search(r'(\d+)\s*$',out.strip())
            if not match: raise RuntimeError('unexpected launch output: '+out)
            return int(match.group(1))
        except Exception as exc:
            last=exc
            print('launch',name,'attempt',attempt,'failed:',exc,flush=True)
            time.sleep(3)
    raise RuntimeError('simctl launch failed for '+name+': '+str(last))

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
subprocess.run(['xcrun','simctl','bootstatus',udid,'-b'],timeout=480,check=True)
if sys.argv[1]=='boot-only': raise SystemExit(0)
sim('install',udid,sys.argv[1],timeout=150)
container=Path(sim('get_app_container',udid,app,'data').strip())
checks=0
sim('status_bar',udid,'override','--time','09:41','--batteryState','charged','--batteryLevel','100','--wifiBars','3')
time.sleep(2)
for i,name in enumerate(SHOTS):
    pid=None;state=None
    for attempt in range(2):
        pid=launch(udid,app,name)
        ready=container/'Documents'/('ready-'+str(pid)+'.json')
        was_alive=True
        for tick in range(120 if i==0 and attempt==0 else 60):
            time.sleep(0.5)
            if ready.is_file(): break
            if tick % 4 == 3 and not alive(pid):
                was_alive=False
                print('app',pid,'exited before readiness on',name,flush=True)
                break
        if ready.is_file():
            try:
                state=json.loads(ready.read_text())
            except Exception as exc:
                print('bad readiness file:',exc,flush=True)
        if state is not None: break
        dump_diagnostics(udid,f'{name} attempt {attempt+1} pid={pid} alive={was_alive}')
        time.sleep(2)
    if state is None: raise RuntimeError('No app readiness signal for '+name)
    print('Checks',name,state,flush=True)
    assert all(state.values()),state
    checks+=len(state)
    time.sleep(1.2)
    if not alive(pid):
        dump_diagnostics(udid,name+' exited before screenshot')
        raise RuntimeError('App exited before screenshot: '+name)
    file=folder/(name+'.png')
    sim('io',udid,'screenshot',str(file),timeout=120)
    print(name,file.stat().st_size,flush=True)
    if file.stat().st_size<29000: raise RuntimeError('Empty screen: '+name)
print('SIM CHECKS:',checks,'PASS:',checks,'FAIL: 0',flush=True)
sim('shutdown',udid,timeout=160)
