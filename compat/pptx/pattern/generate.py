# Synthetic XML modifications of the existing public sample; no new source deck is committed.
import zipfile, xml.etree.ElementTree as E, pathlib, json
r = pathlib.Path('_scratch/pptx-pattern-variants')
r.mkdir(parents=True, exist_ok=True)
z = zipfile.ZipFile('site/samples/features.pptx')
A = '{http://schemas.openxmlformats.org/drawingml/2006/main}'
P = '{http://schemas.openxmlformats.org/presentationml/2006/main}'
R = '{http://schemas.openxmlformats.org/officeDocument/2006/relationships}'
out = []
for case in ['explicit-pct5', 'swapped-colors', 'alpha-colors', 'theme-colors', 'unsupported-pct50', 'missing-image', 'tile-image', 'offset', 'no-fill']:
    t = E.fromstring(z.read('ppt/slides/slide5.xml'))
    shapes = t.findall('.//' + P + 'sp')
    patt = t.find('.//' + A + 'pattFill')
    blip = t.find('.//' + A + 'blipFill')
    if case == 'explicit-pct5':
        patt.set('prst', 'pct5')
    if case == 'swapped-colors':
        patt.find('.//' + A + 'fgClr/' + A + 'srgbClr').set('val', 'FFFFFF')
        patt.find('.//' + A + 'bgClr/' + A + 'srgbClr').set('val', '4472C4')
    if case == 'alpha-colors':
        for c in patt.findall('.//' + A + 'srgbClr'):
            E.SubElement(c, A + 'alpha', {'val': '50000'})
    if case == 'theme-colors':
        for label, val in [('fgClr', 'accent1'), ('bgClr', 'lt1')]:
            el = patt.find(A + label)
            el.clear()
            E.SubElement(el, A + 'schemeClr', {'val': val})
    if case == 'unsupported-pct50':
        patt.set('prst', 'pct50')
    if case == 'missing-image':
        blip.find(A + 'blip').set(R + 'embed', 'missing')
    if case == 'tile-image':
        blip.remove(blip.find(A + 'stretch'))
        E.SubElement(blip, A + 'tile')
    if case == 'offset':
        for sh in shapes:
            sp = sh.find(P + 'spPr')
            if sp is not None and (sp.find(A + 'pattFill') is not None or sp.find(A + 'blipFill') is not None):
                off = sp.find('.//' + A + 'off')
                off.set('x', str(int(off.get('x')) + 914400))
                off.set('y', str(int(off.get('y')) + 457200))
    if case == 'no-fill':
        for sh in shapes:
            sp = sh.find(P + 'spPr')
            if sp is not None:
                for kind in ['pattFill', 'blipFill']:
                    old = sp.find(A + kind)
                    if old is not None:
                        sp.remove(old)
                        E.SubElement(sp, A + 'noFill')
    p = r / (case + '.pptx')
    with zipfile.ZipFile(p, 'w', zipfile.ZIP_DEFLATED) as w:
        for f in z.namelist():
            w.writestr(zipfile.ZipInfo(f, (2026, 1, 1, 0, 0, 0)), E.tostring(t, encoding='utf-8') if f == 'ppt/slides/slide5.xml' else z.read(f))
    out.append([case, str(p)])
(r / 'inputs.json').write_text(json.dumps(out))
