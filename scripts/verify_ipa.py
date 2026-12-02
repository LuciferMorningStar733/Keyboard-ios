"""Reject missing extensions/resources, wrong architectures, or signed payloads."""
import hashlib, json, plistlib, subprocess, sys, tempfile, zipfile
from pathlib import Path
ipa = Path(sys.argv[1])
with tempfile.TemporaryDirectory() as temp:
    with zipfile.ZipFile(ipa) as z:
        assert all(not Path(n).is_absolute() and '..' not in Path(n).parts for n in z.namelist())
        z.extractall(temp)
    apps = list((Path(temp)/'Payload').glob('*.app'))
    assert len(apps) == 1, 'Expected one host application'
    app = apps[0]
    exts = list((app/'PlugIns').glob('*.appex'))
    assert len(exts) == 1, 'Keyboard extension missing or duplicated'
    report = {'ipa': ipa.name, 'sha256': hashlib.sha256(ipa.read_bytes()).hexdigest(), 'size_bytes': ipa.stat().st_size, 'bundles': []}
    for bundle in [app, exts[0]]:
        info = plistlib.loads((bundle/'Info.plist').read_bytes())
        executable = bundle/info['CFBundleExecutable']
        arches = subprocess.check_output(['lipo','-archs',str(executable)],text=True).strip()
        assert 'arm64' in arches, arches
        assert (bundle/'en.txt').is_file(), 'Offline lexicon missing'
        assert (bundle/'deletes.bin').stat().st_size > 1000000, 'Delete index missing'
        assert (bundle/'bigrams.txt').is_file(), 'Context model missing'
        assert (bundle/'LEXICON-NOTICE.txt').is_file(), 'Attribution missing'
        result = subprocess.run(['codesign','-dv',str(bundle)],capture_output=True,text=True)
        assert result.returncode != 0 and not (bundle/'_CodeSignature').exists(), 'Expected unsigned IPA'
        report['bundles'].append({'id':info['CFBundleIdentifier'],'architectures':arches,'unsigned':True,'lexicon_sha256':hashlib.sha256((bundle/'en.txt').read_bytes()).hexdigest()})
    extension = plistlib.loads((exts[0]/'Info.plist').read_bytes())['NSExtension']
    assert extension['NSExtensionPointIdentifier'] == 'com.apple.keyboard-service'
    assert extension['NSExtensionAttributes']['PrimaryLanguage'] == 'en-IN'
    assert report['bundles'][1]['id'].startswith(report['bundles'][0]['id']+'.')
    print(json.dumps(report,indent=2))
