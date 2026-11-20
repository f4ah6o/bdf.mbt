"""Build a synthetic relationship control from the checked-in hyperlink fixture."""
import re
from pathlib import Path
from zipfile import ZipFile, ZipInfo, ZIP_DEFLATED
root = Path(__file__).resolve().parent
with ZipFile(root.parent/'link.xlsx') as archive:
    parts = {name: archive.read(name) for name in archive.namelist()}
office = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships'
main = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main'
opc = 'http://schemas.openxmlformats.org/package/2006/relationships'
package = 'xl/_rels/workbook.xml.rels'
parts[package] = parts[package].replace(b'Target="worksheets/', b'Target="/xl/worksheets/')
types = parts['[Content_Types].xml'].decode().replace('</Types>', '<Default Extension="vml" ContentType="application/vnd.openxmlformats-officedocument.vmlDrawing"/></Types>')
for n in (1,3):
    cell, col = ('A1', 0) if n == 1 else ('B1', 1)
    sheet = f'xl/worksheets/sheet{n}.xml'
    parts[sheet] = parts[sheet].decode().replace('</worksheet>',f'<legacyDrawing xmlns:r="{office}" r:id="vml"/></worksheet>').encode()
    rels = f'xl/worksheets/_rels/sheet{n}.xml.rels'
    xml = parts.get(rels, f'<Relationships xmlns="{opc}"></Relationships>'.encode()).decode()
    comment = f'/xl/comments/comment{n}.xml'
    vml = f'/xl/drawings/commentsDrawing{n}.vml'
    xml = xml.replace('</Relationships>',f'<Relationship Id="note" Type="{office}/comments" Target="{comment}"/><Relationship Id="vml" Type="{office}/vmlDrawing" Target="{vml}"/></Relationships>')
    types = types.replace('</Types>',f'<Override PartName="{comment}" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.comments+xml"/></Types>')
    parts[rels] = xml.encode()
    parts[comment[1:]]=f'<comments xmlns="{main}"><authors><author>Example</author></authors><commentList><comment ref="{cell}" authorId="0"><text><t>Note {n}</t></text></comment></commentList></comments>'.encode()
    parts[vml[1:]]=f'<xml xmlns:v="urn:schemas-microsoft-com:vml" xmlns:x="urn:schemas-microsoft-com:office:excel"><v:shape><x:ClientData ObjectType="Note"><x:Row>0</x:Row><x:Column>{col}</x:Column></x:ClientData></v:shape></xml>'.encode()
parts['[Content_Types].xml']=types.encode()
def save(name, entries):
    with ZipFile(root/name, 'w') as archive:
        for path, data in sorted(entries.items()):
            archive.writestr(ZipInfo(path), data, compress_type=ZIP_DEFLATED)

save('notes.xlsx', parts)
first, second = 'xl/comments/comment1.xml', 'xl/comments/comment3.xml'
save('notes-swapped.xlsx', {**parts, first: parts[second], second: parts[first]})
empty = f'<comments xmlns="{main}"><commentList/></comments>'.encode()
save('notes-empty.xlsx', {**parts, first: empty, second: empty})

def changed(name, source, old, new):
    assert old in parts[source]
    save(name+'.xlsx', {**parts, source: parts[source].replace(old, new)})

rel1 = 'xl/worksheets/_rels/sheet1.xml.rels'
changed('external', rel1, b'Target="/xl/comments/comment1.xml"', b'TargetMode="External" Target="https://example.com/note"')
changed('duplicate-id', rel1, b'Id="vml"', b'Id="note"')
changed('duplicate-kind', rel1, b'/vmlDrawing"', b'/comments"')
changed('alias-target', rel1, b'/xl/comments/comment1.xml', b'/xl/comments/./comment1.xml')
changed('unknown', rel1, b'/comments"', b'/threadedComment"')
changed('wrong-type', '[Content_Types].xml', b'.comments+xml', b'.worksheet+xml')
changed('missing-vml', rel1, b'commentsDrawing1.vml', b'commentsDrawing99.vml')
shared = parts[rel1].replace(b'/xl/comments/comment1.xml', b'/xl/comments/comment3.xml')
save('hidden-owner.xlsx', {**parts, 'xl/worksheets/_rels/sheet2.xml.rels':shared})
save('companion-rels.xlsx', {**parts, 'xl/comments/_rels/comment1.xml.rels':parts[rel1]})
relative = dict(parts)
for n in (1,3):
    path=f'xl/worksheets/_rels/sheet{n}.xml.rels'
    relative[path]=parts[path].replace(b'Target="/xl/', b'Target="../')
save('relative.xlsx',relative)

changed('missing-comments', rel1, b'comment1.xml', b'comment99.xml')
save('orphan-vml.xlsx', {**parts, rel1:re.sub(b'<Relationship Id="note"[^>]+/>', b'',parts[rel1])})
changed('blank-mode', rel1, b'Id="note"', b'Id="note" TargetMode=""')
changed('case-override', '[Content_Types].xml', b'</Types>', b'<Override PartName="/XL/drawings/commentsDrawing1.vml" ContentType="bad"/></Types>')

without_vml = dict(parts)
for n in (1,3):
    path = f'xl/worksheets/_rels/sheet{n}.xml.rels'
    without_vml[path] = re.sub(b'<Relationship Id="vml"[^>]+/>', b'', parts[path])
    sheet = f'xl/worksheets/sheet{n}.xml'
    without_vml[sheet] = re.sub(b'<legacyDrawing [^>]+/>', b'', parts[sheet])
    del without_vml[f'xl/drawings/commentsDrawing{n}.vml']
save('comments-only.xlsx', without_vml)

missing_owner = dict(parts)
del missing_owner[rel1]
save('missing-owner.xlsx', missing_owner)
