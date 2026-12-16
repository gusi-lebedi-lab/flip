"""Build both offline distributions with the Python standard library."""
from pathlib import Path
import plistlib, zipfile

root = Path(__file__).resolve().parent
src = (root / 'Flip.js').read_text(encoding='utf-8')
templates = root / 'templates'
service = templates / 'service' / 'Contents'
out = root / 'dist'
out.mkdir(exist_ok=True)
for pc in (False, True):
    name = 'Flip-1.1' + ('-PC' if pc else '')
    mode = 'true' if pc else 'false'
    doc = plistlib.loads((service / 'document.wflow').read_bytes())
    params = doc['actions'][0]['action']['ActionParameters']
    assert params['source'] == '__FLIP__'
    params['source'] = src + """
function run(input, parameters) {
    return input.map(function(value) { return flip(String(value), %s); });
}
""" % mode
    html = (templates / 'page.html').read_text(encoding='utf-8')
    assert html.count('__FLIP__') == 1
    html = html.replace('__FLIP__', src).replace('__PC__', mode)
    files = {'Старт.html': html.encode(), 'Flip.js': src.encode()}
    base = 'Flip — исправить раскладку.workflow/Contents/'
    files[base + 'Info.plist'] = (service / 'Info.plist').read_bytes()
    files[base + 'document.wflow'] = plistlib.dumps(doc)
    with zipfile.ZipFile(out / (name + '.zip'), 'w') as archive:
        for path, data in files.items():
            entry = zipfile.ZipInfo(name + '/' + path)
            entry.external_attr = 0o100644 << 16
            archive.writestr(entry, data, compress_type=zipfile.ZIP_DEFLATED)
    if not pc:
        (out / 'Flip.html').write_bytes(html.encode())
