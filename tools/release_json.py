"""Generate and validate WowUp / WowUpHub release.json for MansaberTools."""
import argparse
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import package  # noqa: E402


def read_toc_interfaces(toc_path: Path) -> list[int]:
    interfaces = []
    for raw in toc_path.read_text(encoding='utf-8').splitlines():
        if raw.startswith('## Interface:'):
            value = raw.split(':', 1)[1]
            for part in value.split(','):
                cleaned = part.strip()
                if cleaned.isdigit():
                    interfaces.append(int(cleaned))
    if not interfaces:
        raise SystemExit(f'No ## Interface: version found in {toc_path}')
    return interfaces


def build_manifest(version_tag: str, flavors: list[str], archive_path: Path, toc_path: Path) -> dict:
    if not archive_path.is_file():
        raise SystemExit(f'Missing release archive: {archive_path} (run `make package` first)')
    interfaces = read_toc_interfaces(toc_path)
    metadata = [
        {'flavor': flavor, 'interface': iface}
        for flavor in flavors
        for iface in interfaces
    ]
    return {
        'releases': [
            {
                'name': package.CORE,
                'version': version_tag,
                'filename': archive_path.name,
                'nolib': False,
                'metadata': metadata,
            }
        ]
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--version-tag', default=f'v{package.VERSION}',
                        help='Release tag string written into release.json (default: v<VERSION>)')
    parser.add_argument('--flavor', default='forever',
                        help='Comma-separated WowUp flavor(s) (default: forever)')
    parser.add_argument('--suffix', default=package.ARCHIVE_SUFFIX,
                        help=f'Release zip filename suffix before .zip (default: {package.ARCHIVE_SUFFIX})')
    parser.add_argument('--output', default='dist/release.json',
                        help='Output path for release.json (default: dist/release.json)')
    parser.add_argument('--check', action='store_true',
                        help='Validate the generated payload without modifying files unless --output is written')
    args = parser.parse_args()

    flavors = [f.strip() for f in args.flavor.split(',') if f.strip()]
    if not flavors:
        raise SystemExit('At least one --flavor is required')

    archive = package.archive_path(args.suffix)
    toc = Path(package.CORE) / f'{package.CORE}.toc'
    manifest = build_manifest(args.version_tag, flavors, archive, toc)

    if args.check:
        releases = manifest.get('releases')
        if not isinstance(releases, list) or len(releases) != 1:
            raise SystemExit('Invalid releases list')
        entry = releases[0]
        if entry['filename'] != archive.name or not entry['metadata']:
            raise SystemExit('Invalid release.json entry')
        print(f"release.json OK: {entry['filename']} ({entry['version']}, {entry['metadata']})")
        return

    out_path = Path(args.output)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(json.dumps(manifest, indent=2) + '\n', encoding='utf-8')
    print(out_path)


if __name__ == '__main__':
    main()
