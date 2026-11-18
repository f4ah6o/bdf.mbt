# Controlled background/effect removal isolates fill behavior from existing slide effects.
import pathlib, zipfile, xml.etree.ElementTree as E, json
r = pathlib.Path('_scratch/pptx-pattern-variants')
A = '{http://schemas.openxmlformats.org/drawingml/2006/main}'
P = '{http://schemas.openxmlformats.org/presentationml/2006/main}'
extra = []
for name, src in [('alpha-white', 'alpha-colors'), ('alpha-white-no-shadow', 'alpha-colors'), ('offset-no-shadow', 'offset'), ('rot-false', None), ('rot-zero', None)]:
    z = zipfile.ZipFile(r / (src + '.pptx') if src else 'site/samples/features.pptx')
    files = {n: z.read(n) for n in z.namelist()}
    t = E.fromstring(files['ppt/slides/slide5.xml'])
    if name.startswith('alpha-white'):
        cs = t.find(P + 'cSld')
        bg = cs.find(P + 'bg')
        if bg is not None:
            cs.remove(bg)
        bg = E.Element(P + 'bg')
        pr = E.SubElement(bg, P + 'bgPr')
        sf = E.SubElement(pr, A + 'solidFill')
        E.SubElement(sf, A + 'srgbClr', {'val': 'FFFFFF'})
        cs.insert(0, bg)
    if name in ['offset-no-shadow', 'alpha-white-no-shadow']:
        files['ppt/slides/slide5.xml'] = E.tostring(t, encoding='utf-8')
        for f in list(files):
            if not f.endswith('.xml'):
                continue
            try:
                q = E.fromstring(files[f])
            except E.ParseError:
                continue
            for parent in q.iter():
                for c in list(parent):
                    if c.tag in [A + 'effectLst', A + 'effectDag', A + 'effectRef']:
                        parent.remove(c)
            files[f] = E.tostring(q, encoding='utf-8')
        t = E.fromstring(files['ppt/slides/slide5.xml'])
    if name.startswith('rot-'):
        t.find('.//' + A + 'blipFill').set('rotWithShape', 'false' if name == 'rot-false' else '0')
    files['ppt/slides/slide5.xml'] = E.tostring(t, encoding='utf-8')
    path = r / (name + '.pptx')
    with zipfile.ZipFile(path, 'w', zipfile.ZIP_DEFLATED) as out:
        for f, b in files.items():
            out.writestr(zipfile.ZipInfo(f, (2026, 1, 1, 0, 0, 0)), b)
    extra.append([name, str(path)])
inputs = [['features', 'site/samples/features.pptx']] + json.loads((r / 'inputs.json').read_text()) + extra
(r / 'final-inputs.json').write_text(json.dumps(inputs))
