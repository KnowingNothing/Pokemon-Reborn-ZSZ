"""Fetch the private field models by the same pinned upstream revision as the art studio."""
import hashlib
import json
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from tempfile import NamedTemporaryFile
from urllib.request import urlopen
from time import sleep

ROOT = Path(__file__).resolve().parents[2]
REVISION = '429de1288cea0d43f5b4f56305d2276e94239d65'
DEST = ROOT / 'local/atelier/forms'


def oid(data):
    return hashlib.sha1(b'blob %d\0' % len(data) + data).hexdigest()


def fetch(entry):
    name, form = entry
    dest = DEST / (name + '.glb')
    if dest.exists() and oid(dest.read_bytes()) == form['blob']:
        return
    url = 'https://raw.githubusercontent.com/Pokemon-3D-api/assets/' + REVISION + '/' + form['model']
    for attempt in range(4):
        try:
            with urlopen(url, timeout=40) as response:
                data = response.read()
            if oid(data) != form['blob']:
                raise ValueError('模型校验失败 ' + name)
            with NamedTemporaryFile(dir=DEST, delete=False) as temp:
                temp.write(data)
            Path(temp.name).replace(dest)
            return
        except OSError:
            if attempt == 3:
                raise
            sleep(1 + attempt)


if __name__ == '__main__':
    DEST.mkdir(parents=True, exist_ok=True)
    forms = json.loads(Path(__file__).with_name('forms.json').read_text())
    with ThreadPoolExecutor(max_workers=8) as workers:
        list(workers.map(fetch, forms.items()))
