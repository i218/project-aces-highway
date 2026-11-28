"""Write Highway's single cumulative Steam changelog for a staged version."""

import argparse
import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]


def version_key(version):
    parts = tuple(int(part) for part in version.split('.'))
    if len(parts) != 3 or any(part < 0 for part in parts):
        raise ValueError(f'Expected a three-part version, got {version!r}')
    return parts


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('version', help='Highway version being staged')
    parser.add_argument('target', type=Path, help='Destination latest.txt')
    args = parser.parse_args()
    try:
        version = version_key(args.version)
    except ValueError as error:
        parser.error(str(error))
    baseline = json.loads((ROOT / 'workshop/steam-baseline.json').read_text(encoding='utf-8'))
    published = version_key(baseline['lastPublishedVersion'])
    notes = b'' if version <= published else (ROOT / 'release-notes' / f'{args.version}.txt').read_bytes()
    args.target.parent.mkdir(parents=True, exist_ok=True)
    args.target.write_bytes(notes)


if __name__ == '__main__':
    main()
