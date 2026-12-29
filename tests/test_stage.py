import subprocess
import sys
import tempfile
import runpy
from pathlib import Path


def run(*args, valid=True):
    result = subprocess.run([sys.executable, 'tools/stage.py', *args], capture_output=True)
    assert (result.returncode == 0) == valid, result.stderr
    return result.stdout


with tempfile.TemporaryDirectory() as d:
    source, output = Path(d)/'backup', Path(d)/'staged'
    source.write_text('IgnoreListPlusDB = { -- comment\n ["players"] = {["Ä"]={note="secret\\n\\034",},}, spamFilters={}, }')
    counts = run('--ignore', source, '--dry-run')
    assert b'players 1' in counts and b'secret' not in counts
    run('--ignore', source, '--output', output)
    before = output.read_bytes()
    assert before.startswith(b'MansaberToolsDB = ') and b'holdNative' in before
    run('--ignore', source, '--output', output, valid=False)
    assert output.read_bytes() == before
    reader = runpy.run_path('tools/stage.py')['Reader']
    staged = reader(output).read('MansaberToolsDB')
    assert staged['staged']['ignore']['players']['Ä'.encode().decode('latin1')]['note'] == 'secret\n"'
    suite, second = Path(d)/'suite', Path(d)/'second'
    suite.write_text('MansaberToolsDB = { dbVersion=1, playerNotes={one="local"} }')
    source.write_text('ScreenerDB = {dbVersion=2, sessionLog={"discard"}, mockProfiles={"discard"}, playerNotes={two="new"}}')
    run('--suite', suite, '--screener', source, '--output', second)
    staged = reader(second).read('MansaberToolsDB')
    assert staged['playerNotes']['one'] == "local" and staged['holdNative']
    assert b'discard' not in second.read_bytes()
    assert staged['staged']['screener']['playerNotes']['two'] == 'new'
    suite.write_text('MansaberToolsDB = {dbVersion=2, marks={sequence="58", mouseover=true}}')
    third = Path(d)/'third'
    run('--suite', suite, '--screener', source, '--output', third)
    assert reader(third).read('MansaberToolsDB')['marks']['sequence'] == "58"
    fourth = Path(d)/'fourth'
    suite.write_text('MansaberToolsDB = {dbVersion=5, contacts={["river moon"]={name="River Moon",'
                     'role="Healer", preference="Preferred", tags="BRD", pinned=true}}}')
    run('--suite', suite, '--screener', source, '--output', fourth)
    for version in (3, 4):
        suite.write_text('MansaberToolsDB = {dbVersion=%s, tank={scale=1.25}, playerNotes={one="keep"}}' % version)
        upgraded = Path(d)/f'm2-{version}'
        run('--suite', suite, '--screener', source, '--output', upgraded)
        prior = reader(upgraded).read('MansaberToolsDB')
        assert prior['dbVersion'] == version and prior['tank']['scale'] == 1.25
        assert prior['playerNotes']['one'] == "keep" and prior['staged']['screener']['playerNotes']['two'] == "new"
    for version in (0, 3.5, 6):
        suite.write_text('MansaberToolsDB = {dbVersion=%s}' % version)
        run('--suite', suite, '--screener', source, '--dry-run', valid=False)
    if len(sys.argv) > 1:
        # Only load our generated fixtures in the production TOC harness.
        subprocess.run([sys.argv[1], '-e', '''
            local H = dofile("tests/harness.lua")
            dofile(io.read())
            local n = H.load(MansaberToolsDB)
            assert(n.db.imports.ignore.complete and not n.ignore.settings.syncNativeIgnores)
            assert(n.IgnoreDB:GetPlayer("Ä").note == "secret\\n\\"")
            dofile(io.read())
            n = H.load(MansaberToolsDB)
            assert(n.db.imports.screener.complete and not n.db.staged)
            assert(n.db.playerNotes.one == "local" and n.db.playerNotes.two == "new")
            assert(not n.ignore.settings.syncNativeIgnores and #H.errors == 0)
            dofile(io.read())
            n = H.load(MansaberToolsDB)
            assert(n.db.dbVersion == 5 and n.db.marks.mouseover and n.db.marks.sequence == "58")
            assert(n.db.imports.screener.complete and n.db.playerNotes.two == "new")
            dofile(io.read())
            n = H.load(MansaberToolsDB)
            assert(n.Contacts:Get("River-Moon").pinned and n.db.playerNotes.two == "new")
        '''], input=f'{output}\n{second}\n{third}\n{fourth}\n', text=True, check=True)
    for bad in ['{}; os.exit()', '{a=function() end}', '{dbVersion=3}', '{a=1,a=2}', '{[1]=os.time()}',
                '{dbVersion=true}', '{cache=false}', '{playerNotes="invalid"}']:
        source.write_text('ScreenerDB = ' + bad)
        run('--screener', source, '--dry-run', valid=False)
print('Transfer helper passed')
