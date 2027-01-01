"""Check the release manifest for the Mansaber Tools suite and write a reproducible, runtime-only zip."""
import argparse
from pathlib import Path
from xml.etree import ElementTree
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

VERSION = '1.10.1'
CORE = 'MansaberTools'
ARCHIVE_SUFFIX = '-forever'
ADDONS = [
    (
        'MansaberTools',
        True,
        [
            'Core',
            'Shared/Manifest',
            'Shared/Identity',
            'Shared/Text',
            'Shared/Language',
            'Shared/Database',
            'Shared/Observations',
            'Shared/Hooks',
            'Shared/Commands',
            'UI/Widgets',
            'UI/Settings',
            'UI/MinimapButton',
            'UI/DruidManaBar',
            'UI/Controller',
        ],
    ),
    (
        'MansaberTools_Ignore',
        False,
        ['IgnoreDB', 'FilterEngine', 'RecruitScanner', 'ChatFilter', 'Safeguards', 'UI', 'Init'],
    ),
    (
        'MansaberTools_LFG',
        False,
        ['Zones', 'GroupFinder', 'WhoQueue', 'Roster', 'Contacts', 'Listings', 'WhisperTracker', 'UI', 'Init'],
    ),
    (
        'MansaberTools_Marks',
        False,
        ['Marks', 'Init'],
    ),
    (
        'MansaberTools_Bags',
        False,
        ['Scanner', 'Filters', 'ItemButton', 'Section', 'BagBar', 'ContextMenu', 'Container', 'Init'],
    ),
    (
        'MansaberTools_Fishing',
        False,
        ['Fishing', 'Init'],
    ),
    (
        'MansaberTools_CastBar',
        False,
        ['Latency', 'Crafting', 'CastBar', 'Init'],
    ),
    (
        'MansaberTools_SwingTimer',
        False,
        ['Tracker', 'SwingTimer', 'Init'],
    ),
    (
        'MansaberTools_VuhDeux',
        False,
        ['Spells', 'ClickCast', 'Auras', 'UnitFrame', 'Frames', 'SettingsUI', 'Init'],
    ),
]


def require(ok, message):
    if not ok:
        raise SystemExit(message)


def check_addon(name, is_core, modules):
    root = Path(name)
    toc = f'{name}.toc'
    require(root.is_dir(), f'Missing addon directory {name}')
    lines = (root / toc).read_text().splitlines()
    callbacks = {
        'AddonCompartmentFunc': 'MansaberTools_OnAddonCompartmentClick',
        'AddonCompartmentFuncOnEnter': 'MansaberTools_OnAddonCompartmentEnter',
        'AddonCompartmentFuncOnLeave': 'MansaberTools_OnAddonCompartmentLeave',
    }
    expected_meta = [('Interface', '16001'), ('Version', VERSION)]
    if is_core:
        expected_meta.extend([
            ('SavedVariables', 'MansaberToolsDB'),
            ('LoadSavedVariablesFirst', 'true'),
            *callbacks.items(),
        ])
    else:
        expected_meta.append(('Dependencies', CORE))
        require(not any(s.lower().startswith('## savedvariables:') for s in lines),
                f'Unexpected SavedVariables in component addon {name}')

    for key, value in expected_meta:
        require([s for s in lines if s.startswith(f'## {key}:')] == [f'## {key}: {value}'],
                f'{name}: unexpected {key}')
    require(not any(s.lower().startswith('## savedvariablespercharacter:') for s in lines),
            f'{name}: unexpected per-character database')

    files = [s for s in lines if s and not s.startswith('#')]
    require(files == [f'{m}.lua' for m in modules], f'{name}: unexpected TOC order or filename')

    extra = [
        'Bindings.xml',
        'Media/AllianceCorner.tga',
        'Media/AllianceCrest.tga',
        'Media/AllianceTopTrim.tga',
    ] if is_core else []
    paths = [root / f for f in [toc, *extra, *files]]
    require(set(paths) == {p for p in root.rglob('*') if p.is_file()},
            f'{name}: unexpected or missing runtime files')
    require(not any(p.is_symlink() for p in root.rglob('*')),
            f'{name}: symlink in runtime directory')

    if is_core:
        bindings = ElementTree.parse(root / 'Bindings.xml').getroot()
        actions = ('STAR CIRCLE DIAMOND TRIANGLE MOON SQUARE CROSS SKULL CLEAR NEXT RESET '
                   'PREVIOUS_ROW NEXT_ROW DETAILS ROLE BACK INVITE_SELECTED FISHING').split()
        require(bindings.tag == 'Bindings' and [(b.tag, b.get('name'), (b.text or '').strip()) for b in bindings] == [
            ('Binding', 'MANSABERTOOLS_MANAGEMENT', 'MansaberTools_Management()'),
            ('Binding', 'CLICK MansaberToolsWhoNextButton:LeftButton', ''),
            ('Binding', 'MANSABERTOOLS_LFG', 'MansaberTools_LFG()'),
            ('Binding', 'CLICK MansaberToolsWhoSelectedButton:LeftButton', ''),
            *(('Binding', f'MANSABERTOOLS_{a}', f'MansaberTools_Press("{a}", keystate)') for a in actions),
        ], 'Unexpected bindings')
        require(all(b.get('runOnUp') == 'true' for b in bindings[4:]), 'Missing binding release')
        require([b.get('header') for b in bindings] == ['MANSABERTOOLS'] + [None] * (len(bindings) - 1)
                and all(b.get('category') == 'ADDONS' for b in bindings), 'Unexpected keybinding group')
        commands = (root / 'Shared/Commands.lua').read_text()
        for func in [*callbacks.values(), 'MansaberTools_Management', 'MansaberTools_LFG']:
            require(commands.count(f'function {func}(') == 1, f'Missing or duplicate callback {func}')

    return paths


def archive_path(suffix=ARCHIVE_SUFFIX):
    return Path('dist') / f'{CORE}-{VERSION}{suffix}.zip'


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--check', action='store_true')
    parser.add_argument('--suffix', default=ARCHIVE_SUFFIX,
                        help=f'Filename suffix before .zip (default: {ARCHIVE_SUFFIX})')
    args = parser.parse_args()

    all_paths = []
    for name, is_core, modules in ADDONS:
        all_paths.extend(check_addon(name, is_core, modules))

    if args.check:
        return
    archive = archive_path(args.suffix)
    archive.parent.mkdir(exist_ok=True)
    with ZipFile(archive, 'w') as out:
        for path in all_paths:
            info = ZipInfo(path.as_posix())
            info.create_system = 3
            info.external_attr = 0o100644 << 16
            out.writestr(info, path.read_bytes(), ZIP_DEFLATED, compresslevel=9)
    with ZipFile(archive) as result:
        require(result.namelist() == [p.as_posix() for p in all_paths], 'Unexpected archive manifest')
        for path in all_paths:
            require(result.read(path.as_posix()) == path.read_bytes(), 'Archive verification failed')
    print(archive)


if __name__ == '__main__':
    main()
