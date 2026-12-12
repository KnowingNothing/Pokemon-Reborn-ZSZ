"""Import a trusted local release and apply public deltas to disposable copies."""
from pathlib import Path, PurePosixPath
import os
import hashlib
import plistlib
import re
import shutil
import struct
import subprocess
import tempfile
import wave

ROOT = Path(__file__).resolve().parents[1]
LOCAL = ROOT / "local"
RUBY = ["/usr/bin/ruby", "-EUTF-8", ROOT / "tools/project_data.rb"]
VERSION = "19.5.43"
ENGINE = "3d0f53b"
DEFAULT_APP = Path.home() / "Applications/宝可梦 重生.app"
GAME_FILES = ("Game.ini", "mkxp.json", "Readme.txt", "Modding.txt", "cacert.pem",
              "rebornmap.png", "Scripts", "Data", "Graphics", "Audio", "Fonts", "gems")
RUNTIME = ("Frameworks", "MacOS", "Resources", "Info.plist", "PkgInfo")

def clone(src, dst):
    if dst.exists() or dst.is_symlink():
        raise ValueError("目标已存在 " + str(dst))
    # cp -c uses independent copy-on-write files on the same APFS volume.
    # Fall back to a normal copy when the source is on a different device.
    same_volume = src.stat().st_dev == dst.parent.stat().st_dev
    subprocess.run(["/bin/cp", "-cRp" if same_volume else "-Rp", src, dst], check=True)

def setup(app, build_root):
    if LOCAL.exists() or LOCAL.is_symlink():
        raise ValueError("local 已存在。为保护本地文件，导入已取消。")
    contents = app.expanduser().resolve() / "Contents"
    source = contents / "Game"
    bootstrap = source / "Scripts/Reborn/Bootstrap.rb"
    if not bootstrap.is_file():
        raise ValueError("找不到游戏。请运行 ./dev setup --app '/路径/Reborn.app'")
    version = re.search(r"""^GAMEVERSION\s*=\s*["']([^"']+)["']""", bootstrap.read_text(), re.M)
    if not version or version.group(1) != VERSION:
        raise ValueError(f"需要 Mac 版 {VERSION} 的发行包。")
    info = plistlib.loads((contents / "Info.plist").read_bytes())
    if not str(info.get("GIT_COMMIT_HASH", "")).startswith(ENGINE):
        raise ValueError(f"需要使用 {ENGINE} 引擎的 Mac 发行包。")
    if (source / "dev_guard.rb").exists():
        raise ValueError("请导入发行包，不要用生成的开发版作为基础。")
    zh = source / "patch/Data/reborn_zh.dat"
    if zh.is_file() and not (source / "Fonts/RebornHan.ttf").is_file():
        raise ValueError("本地简中包缺少 Reborn Han 字体。")
    with tempfile.TemporaryDirectory(dir=build_root, prefix="import-") as temp:
        base = Path(temp) / "local"
        for sub in ("native","game/patch/Mods","game/patch/Data","world","zh/maps","tools"):
            (base / sub).mkdir(parents=True, exist_ok=True)
        for name in GAME_FILES:
            clone(source / name, base / "game" / name)
        for name in RUNTIME:
            clone(contents / name, base / "native" / name)
        if zh.is_file():
            clone(zh, base / "game/patch/Data/reborn_zh.dat")
        subprocess.run([*RUBY, "export"], check=True, cwd=base)
        base.rename(LOCAL)
    print("本地导入完成。语言为" + ("简体中文。" if zh.is_file() else "英文。"), flush=True)

def apply_patchfile(inputs, patch):
    # Don't let git apply find the outer repository or silently skip hunks.
    env = {k:v for k,v in os.environ.items() if not k.startswith('GIT_')}
    env['GIT_CEILING_DIRECTORIES'] = str(inputs.parent)
    cmd = ['/usr/bin/git', 'apply']
    opts = {'cwd':inputs, 'check':True, 'env':env}
    data = patch.read_bytes()
    if re.search(rb'^(?:rename |copy |(?:new|deleted) file mode 120000|old mode |new mode |GIT binary patch)', data, re.M):
        raise ValueError("补丁只能更改普通源码文件 " + patch.name)
    stats = subprocess.run([*cmd,'--numstat','-z','-'],input=data,stdout=subprocess.PIPE,**opts)
    paths = [rec.split(b'\t',2)[-1].decode() for rec in stats.stdout.split(b'\0') if rec]
    if not paths:
        raise ValueError("补丁为空 " + patch.name)
    for name in paths:
        p = PurePosixPath(name)
        valid = (name == 'game/boot.rb' or
                 (name.startswith('game/Scripts/') and p.suffix == '.rb') or
                 (name.startswith(('world/', 'zh/')) and p.suffix == '.json'))
        if not valid or p.is_absolute() or any(k.startswith('.') for k in p.parts):
            raise ValueError("补丁目标不受支持 " + name)
    subprocess.run([*cmd,'--check','-'],input=data,**opts)
    subprocess.run([*cmd,'-'],input=data,**opts)

def bake_island(name='island'):
    painter = ROOT / 'tools' / (name + '.cpp')
    sources = [painter, ROOT/'tools/paint.h']
    if name == 'city':
        sources = [ROOT/'expedition/city/topology.rb', ROOT/'expedition/city/routes.txt', ROOT/'expedition/city/surfaces.rb', ROOT/'expedition/city/properties.rb', ROOT/'expedition/city/addresses.txt', ROOT/'expedition/city/architecture.txt', ROOT/'expedition/city/scenery.rb', ROOT/'expedition/city/scenery.txt']
    root = ROOT / 'build'
    key = hashlib.sha256(b"".join(p.read_bytes() for p in sources)).hexdigest()[:16]
    cached = root / (name + '-' + key)
    if not cached.exists():
        print('正在生成重生市街区。' if name == 'city' else '正在生成蔚蓝岛地形。', flush=True)
        with tempfile.TemporaryDirectory(dir=root, prefix='paint-') as d:
            output = Path(d) / 'land'
            output.mkdir()
            if name == 'city':
                subprocess.run(['/usr/bin/ruby','-EUTF-8',sources[0]],cwd=output,check=True)
            else:
                exe = Path(d) / 'painter'
                sdk = Path(subprocess.check_output(['xcrun','--show-sdk-path'], text=True).strip())
                headers = sdk / 'usr/include/c++/v1'
                flags = ['-nostdinc++','-isystem',headers] if headers.is_dir() else []
                subprocess.run(['/usr/bin/clang++',*flags,'-std=c++17','-O3','-lz',painter,'-o',exe], check=True)
                subprocess.run([exe],cwd=output,check=True)
            output.rename(cached)
    return cached

def field_textures(gallery):
    writer = ROOT / 'tools/field_textures.cjs'
    key = hashlib.sha256((gallery / 'version').read_bytes() + writer.read_bytes()).hexdigest()
    cache = ROOT / 'build/retina' / ('field-textures-' + key)
    if not cache.is_dir():
        with tempfile.TemporaryDirectory(dir=cache.parent, prefix='texture-packs-') as temp:
            packed = Path(temp) / 'complete'
            packed.mkdir()
            subprocess.run(['node', writer, gallery, packed], check=True)
            packed.rename(cache)
    return cache

def standard_field_wave(path):
    # Core Audio emits WAVEFORMATEXTENSIBLE even for stereo PCM. SDL_sound
    # in the distributed engine reads the classic PCM header. Keep the same
    # samples, channels and clock, discarding the optional channel-layout tag.
    pcm_format = bytes.fromhex('0100000000001000800000aa00389b71')
    channels = rate = 0
    samples = None
    with path.open('rb') as stream:
        header = stream.read(12)
        if header[:4] != b'RIFF' or header[8:] != b'WAVE':
            raise ValueError('无效 WAV 文件 ' + str(path))
        while block := stream.read(8):
            key, length = struct.unpack('<4sI', block)
            data = stream.read(length)
            if len(data) != length:
                raise ValueError('不完整的 WAV 文件 ' + str(path))
            if length % 2:
                stream.read(1)
            if key == b'fmt ':
                tag, channels, rate, _, _, bits = struct.unpack_from('<HHIIHH', data)
                if bits != 16 or not (tag == 1 or (tag == 65534 and data[24:40] == pcm_format)):
                    raise ValueError('音效格式需要 16 位 PCM ' + str(path))
            elif key == b'data':
                samples = data
    if not channels or not rate or not samples or len(samples) % (2*channels):
        raise ValueError('无效 PCM 采样 ' + str(path))
    with wave.open(str(path), 'wb') as output:
        output.setparams((channels,2,rate,0,'NONE','not compressed'))
        output.writeframes(samples)

def bake_field_audio(game):
    # mkxp decodes a complete effect on its first play. Prepare the short
    # expedition cues before launch so the impact frame only uploads PCM.
    source = ROOT / 'expedition/catalog.rb'
    names = subprocess.check_output(['/usr/bin/ruby','-EUTF-8','-r',source,'-e','puts Azure::FIELD_CUES'], text=True)
    folder = game / 'Expedition/audio'
    folder.mkdir()
    for name in names.splitlines():
        leaf = 'Audio/SE/PRSFX- ' + name + '.ogg'
        audio = game / 'patch' / leaf
        if not audio.is_file():
            audio = game / leaf
        wav = folder / (name + '.wav')
        result = subprocess.run(['/usr/bin/afconvert','-f','WAVE','-d','LEI16',audio,wav], capture_output=True)
        if result.returncode:
            # Older system codecs may not read Vorbis. The original game
            # sound is still played by mkxp in that case.
            wav.unlink(missing_ok=True)
        else:
            standard_field_wave(wav)

def stage_island(game):
    from tools.knocks import write_knocks
    from tools.artstudio.build import ensure
    gallery = LOCAL / 'atelier' / 'library'
    ensure()
    target = game / 'Expedition'
    target.mkdir()
    for item in (ROOT / 'expedition').iterdir():
        if item.name != 'illustrations':
            clone(item, target / item.name)
    # mkxp ships its own MRI. Build against its public extension ABI for both
    # Mac architectures and sign the loadable code before signing the app.
    face = target / 'face_pose.bundle'
    subprocess.run(['/usr/bin/clang','-std=c11','-O3','-arch','arm64','-arch','x86_64','-mmacosx-version-min=10.13',
                    '-bundle','-undefined','dynamic_lookup',ROOT/'tools/face_pose.c','-o',face],check=True)
    subprocess.run(['/usr/bin/codesign','--force','--sign','-',face],check=True)
    # Source animation sheets are used for baking and verification. The
    # live renderer reads only the cropped colour and lighting pages.
    packed = target / 'gallery'
    (packed / 'people').mkdir(parents=True)
    for name in ('icons','plates','soles.json','index.json','version'):
        clone(gallery / name, packed / name)
    subprocess.run(['python3',ROOT/'tools/field_mesh/fetch_forms.py'], cwd=ROOT, check=True)
    subprocess.run(['node',ROOT/'tools/field_mesh/build.cjs'], cwd=ROOT, check=True)
    subprocess.run(['python3',ROOT/'tools/field_mesh/trainers.py'],cwd=ROOT,check=True)
    clone(LOCAL/'atelier/field-models', packed/'models')
    subprocess.run(['python3',ROOT/'tools/field_mesh/fit_partners.py',packed/'models',packed],check=True)
    renderer = target / 'field_mesh.bundle'
    subprocess.run(['/usr/bin/clang','-fobjc-arc','-O3','-arch','arm64','-arch','x86_64','-mmacosx-version-min=10.13',
                    '-bundle','-undefined','dynamic_lookup','-framework','Foundation','-framework','Metal',
                    '-framework','MetalKit','-lz',ROOT/'tools/field_mesh/renderer.m','-o',renderer],check=True)
    subprocess.run(['/usr/bin/codesign','--force','--sign','-',renderer],check=True)
    subprocess.run(['/usr/bin/ruby','-EUTF-8',ROOT/'tools/field_mesh/install_forms.rb',target],check=True)
    textures = field_textures(gallery)
    for name in ('textures.pack','textures.json'):
        clone(textures / name, packed / name)
    for face in (gallery / 'people').glob('*-face.png'):
        shutil.copy2(face, packed / 'people' / face.name)
    # Use the original transparent bust on each reference sheet for the
    # supporting cast. Their small field portraits stay in the dialogue UI.
    for actor in ('aster', 'eclipse', 'sirius', 'flo'):
        shutil.copyfile(ROOT / f'expedition/illustrations/cast/{actor}.png',
                        packed / 'people' / f'{actor}-stage.png')
    bake_field_audio(game)
    write_knocks(game / 'Expedition/city/art')
    subprocess.run(['python3',ROOT/'tools/night_score.py',target/'city/art/score'],check=True)
    clone(bake_island(), game / 'Expedition/land')
    clone(bake_island('city'), game / 'Expedition/streets')
    subprocess.run(['python3',ROOT/'tools/field_mesh/field_effects.py',target/'art/media'],check=True)
    subprocess.run(['python3',ROOT/'tools/hd_districts.py',target],check=True)
    subprocess.run(['python3',ROOT/'tools/field_mesh/facades.py',target],check=True)
    # Hinged doors sample the exact facade used in the street, including tiled streets.
    subprocess.run(['python3',ROOT/'tools/field_mesh/build_structures.py',target/'structures'],check=True)
    subprocess.run(['node',ROOT/'tools/artstudio/lightmaps.cjs',target],cwd=ROOT,check=True)
    art = game / 'Expedition/art'
    subprocess.run(['/usr/bin/sips','-s','format','png',art/'marks.svg','--out',art/'marks.png'],
                   stdout=subprocess.DEVNULL, check=True)
    if not (game / 'Fonts/RebornHan.ttf').is_file():
        # Private runtime font fallback for English-only Mac imports.
        font = Path('/System/Library/Fonts/Hiragino Sans GB.ttc')
        if not font.is_file():
            raise ValueError('简中探险模式需要 RebornHan.ttf 或系统字体 Hiragino Sans GB。')
        # mkxp-z scans only ttf/otf extensions. SDL_ttf reads face zero
        # from this unchanged, local TrueType collection by its file header.
        shutil.copyfile(font, game / 'Fonts/HiraginoSansGB.ttf')

def stage_inputs(stage, fixture=False):
    inputs = stage / 'inputs'
    inputs.mkdir()
    patches = sorted((ROOT / 'patches').glob('*.patch'))
    game = inputs / 'game'
    clone(LOCAL / 'game', game)
    if patches or fixture:
        for name in ('world','zh'):
            clone(LOCAL / name, inputs / name)
        for patch in patches:
            apply_patchfile(inputs,patch)
        data = inputs
    else:
        data = LOCAL
    has_chinese = (game / 'patch/Data/reborn_zh.dat').is_file()
    for mod in sorted((ROOT / 'mods').glob('*.rb')):
        if mod.name == 'local_zh.rb' and not has_chinese:
            continue
        shutil.copyfile(mod, game / 'patch/Mods' / mod.name)
    return game, data / 'world', data / 'zh', has_chinese
