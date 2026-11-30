"""Neon Alley Brawl checks: source contract, loader, engine import, combat/data
hooks and (with --full) a headless bot play-through plus a Web export."""
from pathlib import Path
import os, re, shutil, subprocess, sys, tempfile

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'artifacts/verification'
OUT.mkdir(parents=True, exist_ok=True)
(ROOT / 'artifacts/.gdignore').touch()
GODOT = os.environ.get('GODOT') or shutil.which('godot') or shutil.which('godot4')
if not GODOT and Path('/Applications/Godot.app/Contents/MacOS/Godot').exists():
    GODOT = '/Applications/Godot.app/Contents/MacOS/Godot'
if not GODOT:
    raise SystemExit('Godot is required')
if sys.argv[1:] not in ([], ['--full']):
    raise SystemExit('Usage: ./verify.sh [--full]')


def run(name, command, *, cwd=ROOT, timeout=600, engine=False):
    print('[NEON] ' + name, flush=True)
    result = subprocess.run(command, cwd=cwd, text=True, stdout=subprocess.PIPE,
                            stderr=subprocess.STDOUT, timeout=timeout,
                            env={**os.environ, 'PROTO_SCROLLER_LOCALE': 'en'})
    (OUT / (name + '.log')).write_text(result.stdout)
    if result.returncode:
        raise SystemExit(f'{name} failed ({result.returncode}); see {OUT / (name + ".log")}')
    if engine:
        # Godot 4.7.2's dummy renderer reports cached shader RIDs on shutdown.
        # Keep that diagnostic in the log; do not suppress actual script/resource errors.
        cleaned = re.sub(r"^ERROR: \d+ RID allocations of type 'N13RendererDummy15MaterialStorage11DummyShaderE' were leaked at exit\.$", '', result.stdout, flags=re.M)
        if re.search(r'^SCRIPT ERROR:|^ERROR:|Parse Error:|\[ACT1-FAIL\]', cleaned, re.M):
            raise SystemExit(f'{name} logged an error; see {OUT / (name + ".log")}')
    return result.stdout


run('source', ['node', 'tools/verify-source.mjs'])
run('loader', ['node', '--check', 'web/loader.js'])
run('shell', ['node', 'web/build-shell.mjs', '--check'])
run('loader-contracts', ['node', 'tools/test-loader.mjs'])
run('loader-startup', ['node', 'tools/test-loader-startup.mjs'])
run('loader-title', ['node', 'tools/test-loader-title.mjs'])
run('cjk-font', [sys.executable, 'tools/install_cjk_font.py', '--check'])
run('import', [GODOT, '--headless', '--editor', '--path', '.', '--import'], engine=True)
combat = run('combat', [GODOT, '--headless', '--path', '.', 'res://selftest/combat_check.tscn', '--quit-after', '1800'], engine=True)
if 'NEON_COMBAT_OK' not in combat:
    raise SystemExit('combat check did not pass')
data = run('data', [GODOT, '--headless', '--path', '.', 'res://selftest/data_check.tscn', '--quit-after', '600'], engine=True)
if 'NEON_DATA_OK' not in data:
    raise SystemExit('data check did not pass')
if '--full' in sys.argv:
    play = run('autoplay', [GODOT, '--headless', '--fixed-fps', '60', '--path', '.', '--', '--autoplay', '--god'], timeout=900, engine=True)
    if 'AUTOPLAY COMPLETE' not in play:
        raise SystemExit('bot play-through did not finish the game')
    web = OUT / 'web'
    if web.exists(): shutil.rmtree(web)
    web.mkdir()
    # Manual Godot exports use the same declared shell and restored WebP as Manus.
    shell = ROOT / 'web/shell.html'
    try:
        run('export-shell', ['node', 'web/build-shell.mjs', '--output', str(shell)])
        run('export', [GODOT, '--headless', '--path', '.', '--export-release', 'Web', str(web / 'index.html')], engine=True)
        shutil.copyfile(ROOT / 'assets/game/ui/loading-background.webp', web / 'loading-background.webp')
    finally:
        shell.unlink(missing_ok=True)
    for name in ['index.html', 'index.js', 'index.wasm', 'index.pck']:
        if not (web / name).is_file() or (web / name).stat().st_size == 0:
            raise SystemExit('Missing export: ' + name)
    if (web / 'index.pck').stat().st_size > 16 * 1024 * 1024:
        raise SystemExit('PCK exceeded the original 16 MiB budget')
    html = (web / 'index.html').read_text()
    if '$GODOT_' in html or '__TITLE_ASSETS__' in html or '/manus-storage/game_' in html:
        raise SystemExit('Unresolved or original-deployment URL in shell')
    with tempfile.TemporaryDirectory(prefix='scroller-pack-') as empty:
        run('pack-boot', [GODOT, '--headless', '--path', empty, '--main-pack', str(web / 'index.pck'), '--max-fps', '60', '--quit-after', '180'], cwd=empty, engine=True)
    print('PCK bytes:', (web / 'index.pck').stat().st_size)
print('[NEON-PASS] ' + ('full' if '--full' in sys.argv else 'standard'))
