"""Measure actual simulator PNG backgrounds against independently measured photos."""
import json, sys
from pathlib import Path
import cv2
import numpy as np
root = Path(sys.argv[1]); reference = json.loads(Path('Reference/measurements.json').read_text())
attachments = [a for test in json.loads((root/'manifest.json').read_text()) for a in test['attachments']]
report = {'method': reference['method'], 'tolerance_width_fraction': reference['tolerance_width_fraction'], 'pages': {}, 'limits':reference['limits']}
for page, expected in reference['pages'].items():
    matches = [a for a in attachments if a['suggestedHumanReadableName'].startswith('reference-'+page+'_')]
    assert len(matches) == 1, f'{page}: expected exactly one production canvas screenshot'
    image = cv2.imread(str(root/matches[0]['exportedFileName']))
    assert image is not None
    height, width = image.shape[:2]
    mask = np.zeros((height,width), dtype=np.uint8)
    for rgb in [(59,64,74),(71,74,92)]:
        bgr = np.array(rgb[::-1]); mask |= cv2.inRange(image, bgr-2, bgr+2)
    contours,_ = cv2.findContours(mask,cv2.RETR_EXTERNAL,cv2.CHAIN_APPROX_SIMPLE)
    boxes = [cv2.boundingRect(c) for c in contours]
    boxes = [(x/width,y/width,w/width,h/width) for x,y,w,h in boxes if w>width*.04 and h>width*.04]
    assert len(boxes) == expected['background_count'], (page,'background count',len(boxes),expected['background_count'])
    panel = []
    if page=='numeric':
        panel = [b for b in boxes if b[0]<.1 and b[3]>.3]; boxes = [b for b in boxes if b not in panel]
        assert len(panel)==1
    rows=[]
    for box in sorted(boxes,key=lambda b:b[1]+b[3]/2):
        center=box[1]+box[3]/2
        if not rows or abs(center-np.median([b[1]+b[3]/2 for b in rows[-1]]))>.025: rows.append([])
        rows[-1].append(box)
    assert [len(r) for r in rows] == expected['row_counts'], (page,'rows',[len(r) for r in rows])
    centers=[float(np.median([b[1]+b[3]/2 for b in row])) for row in rows]
    heights=[float(np.median([b[3] for b in row])) for row in rows]
    metrics={'row_centers_y':centers,'row_key_heights':heights}
    ordinary=[b[2] for row in rows[:3] for b in row if .06<b[2]<(.25 if page=='numeric' else .11)]
    metrics['ordinary_key_width']=float(np.median(ordinary))
    if page=='numeric': metrics['operator_panel_height']=panel[0][3]
    else: metrics['spacebar_width']=max(b[2] for b in rows[-1])
    def glyph_height(box):
        x,y,w,h=box
        roi=image[round(y*width):round((y+h)*width),round(x*width):round((x+w)*width)]
        ink=np.all(np.abs(roi.astype(float)-np.array([250,235,224]))<=8,axis=2)
        ys=np.nonzero(ink)[0]
        assert len(ys)>0, (page,'missing glyph')
        return float((ys.max()-ys.min()+1)/width)
    metrics['digit_1_ink_height']=glyph_height(sorted(rows[0],key=lambda b:b[0])[0])
    if page=='alphabet': metrics['letter_e_ink_height']=glyph_height(sorted(rows[1],key=lambda b:b[0])[2])
    # Stable names let users inspect actual production captures before installing.
    import shutil
    shutil.copyfile(root/matches[0]['exportedFileName'],Path('build')/('reference-'+page+'.png'))
    errors={k:float(np.max(np.abs(np.array(v)-np.array(expected[k])))) for k,v in metrics.items()}
    assert all(v <= (.006 if 'ink_height' in k else reference['tolerance_width_fraction']) for k,v in errors.items()), (page,errors)
    report['pages'][page]={'screenshot':matches[0]['exportedFileName'],'dimensions_px':[width,height],'measurements':metrics,'maximum_error_width_fraction':max(errors.values()),'passed':True}
# Glass does not use flat-colour key backgrounds. Its UI tests compare every
# accessibility touch frame before/after switching, then exercise actual typing.
report['glass_captures'] = {}
means = {}
for appearance in ['light','dark']:
    for page in ['alphabet','symbols','numeric']:
        name = 'glass-'+appearance+'-'+page
        matches = [a for a in attachments if a['suggestedHumanReadableName'].startswith(name+'_')]
        assert len(matches)==1, name
        source=root/matches[0]['exportedFileName']; capture=cv2.imread(str(source))
        assert capture is not None
        h,w=capture.shape[:2]
        assert abs(h/w-300/428)<.01, (name,'unexpected surface size',w,h)
        assert np.std(capture)>15, (name,'empty capture')
        if page=='alphabet': means[appearance]=float(np.mean(capture))
        shutil.copyfile(source,Path('build')/(name+'.png'))
        report['glass_captures'][name]={'dimensions_px':[w,h],'passed':True}
assert means['light'] > means['dark']+25, ('Light/dark appearance did not change',means)
report['glass_appearance_mean_pixels']=means
Path('build/layout-verification.json').write_text(json.dumps(report,indent=2))
print(json.dumps(report,indent=2))
