"""Prepare the private, offline art library used by the macOS build."""
import concurrent.futures
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import time
from urllib.request import urlopen

ROOT = Path(__file__).resolve().parents[2]
ART = ROOT / 'tools/artstudio'
WORK = ROOT / 'local/atelier'
BUILD = ROOT / 'build/retina'
MODELS = 'https://raw.githubusercontent.com/Pokemon-3D-api/assets/429de1288cea0d43f5b4f56305d2276e94239d65/'

def fetch(item):
    path, url, expected = item
    if path.is_file() and hashlib.sha256(path.read_bytes()).hexdigest() == expected:
        return
    path.parent.mkdir(parents=True, exist_ok=True)
    for attempt in range(3):
        try:
            with urlopen(url, timeout=45) as stream, tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as part:
                temp = Path(part.name)
                try:
                    shutil.copyfileobj(stream, part)
                    part.flush()
                    if part.tell() < 32:
                        raise ValueError('Empty asset ' + url)
                    if hashlib.sha256(temp.read_bytes()).hexdigest() != expected:
                        raise ValueError('Downloaded artwork differs from the recorded source: ' + url)
                    os.replace(temp, path)
                finally:
                    temp.unlink(missing_ok=True)
            return
        except (ValueError, OSError):
            if attempt == 2:
                raise
            time.sleep(1 + attempt)

def load(name):
    return json.loads((ART / (name + '.json')).read_text())

def version():
    digest = hashlib.sha256((ROOT / 'expedition/motion_frames.json').read_bytes())
    for folder in (ART, ROOT / 'expedition/illustrations'):
        for src in sorted(folder.rglob('*')):
            if src.is_file() and src.suffix in {'.js','.cjs','.py','.swift','.rb','.json','.png'}:
                digest.update(str(src.relative_to(ROOT)).encode())
                digest.update(src.read_bytes())
    return digest.hexdigest()

def ensure():
    marker = WORK / 'library/version'
    current = version()
    if (WORK / 'library/index.json').is_file() and marker.is_file() and marker.read_text() == current:
        return
    build()
    marker.write_text(current)

def build():
    jobs = {}
    for species in load('species').values():
        n = str(species['dex'])
        jobs[WORK / 'meshes' / (n + '.glb')] = MODELS + species['model']
    hashes = load('checksums')
    with concurrent.futures.ThreadPoolExecutor(max_workers=8) as pool:
        list(pool.map(fetch, ((path, url, hashes[path.relative_to(WORK).as_posix()]) for path, url in jobs.items())))
    npm = BUILD / 'npm'
    npm.mkdir(parents=True, exist_ok=True)
    if not (npm / 'node_modules/sharp').exists() or not (npm / 'node_modules/three').exists() or not (npm / 'node_modules/playwright-core').exists():
        subprocess.run(['npm','install','--no-audit','--no-fund','three@0.170.0','playwright-core@1.52.0','sharp@0.34.3'], cwd=npm, check=True)
    flow = BUILD / 'flow'
    if not flow.exists() or flow.stat().st_mtime < (ART / 'flow.swift').stat().st_mtime:
        subprocess.run(['xcrun','swiftc','-O',ART/'flow.swift','-o',flow],check=True)
    subprocess.run(['node',ART/'photograph.cjs'], cwd=ROOT, check=True)
    subprocess.run(['node',ART/'pack.cjs'], cwd=ROOT, check=True)
    for renderer in ['incident.cjs','shadows.cjs','pages.cjs']:
        subprocess.run(['node',ART/renderer], cwd=ROOT, check=True)
    subprocess.run(['/usr/bin/ruby','-EUTF-8',ART/'verify.rb',WORK/'library'], cwd=ROOT, check=True)
if __name__ == '__main__':
    ensure()
