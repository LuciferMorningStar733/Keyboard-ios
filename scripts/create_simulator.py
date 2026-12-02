"""Boot the newest installed iOS runtime compatible with iPhone 14 Plus.

Xcode preview images can contain a newer runtime that rejects older simulator
profiles. Keep the requested device profile and try compatible runtimes rather
than silently changing the phone used for layout verification.
"""
import json, os, subprocess
from pathlib import Path

def run(*args, **kwargs):
    return subprocess.run(args, text=True, capture_output=True, **kwargs)

runtimes = json.loads(subprocess.check_output(['xcrun', 'simctl', 'list', 'runtimes', '-j']))['runtimes']
runtimes = sorted((r for r in runtimes if r['isAvailable'] and r['identifier'].startswith('com.apple.CoreSimulator.SimRuntime.iOS')), key=lambda r: tuple(map(int,r['version'].split('.'))), reverse=True)
errors = []
for runtime in runtimes:
    print(f"Trying iPhone 14 Plus on {runtime['name']}", flush=True)
    created = run('xcrun', 'simctl', 'create', 'Keyboard iPhone 14 Plus', 'com.apple.CoreSimulator.SimDeviceType.iPhone-14-Plus', runtime['identifier'])
    if created.returncode:
        errors.append(f"{runtime['name']}: {created.stderr.strip()}"); continue
    device = created.stdout.strip()
    keep = False
    try:
        boot = run('xcrun', 'simctl', 'boot', device, timeout=60)
        if boot.returncode:
            errors.append(f"{runtime['name']}: {boot.stderr.strip()}"); continue
        ready = run('xcrun', 'simctl', 'bootstatus', device, '-b', timeout=300)
        if ready.returncode:
            errors.append(f"{runtime['name']}: {ready.stderr.strip()}"); continue
        with Path(os.environ['GITHUB_ENV']).open('a') as env:
            env.write(f"SIMULATOR_ID={device}\nSIMULATOR_RUNTIME={runtime['name']}\n")
        keep = True
        print(ready.stdout)
        print(f"Selected iPhone 14 Plus / {runtime['name']} / {device}", flush=True)
        break
    except subprocess.TimeoutExpired:
        errors.append(f"{runtime['name']}: simulator boot timed out")
    finally:
        if not keep:
            run('xcrun','simctl','shutdown',device,timeout=30)
            run('xcrun','simctl','delete',device,timeout=30)
else:
    raise SystemExit('No compatible iPhone 14 Plus runtime booted:\n' + '\n'.join(errors))
