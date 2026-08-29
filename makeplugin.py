#!/usr/bin/env python3
"""Build or install the Smart Collections Calibre metadata sync plugin."""

from __future__ import annotations

import argparse
import subprocess
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent
PLUGIN_DIR = ROOT / 'calibre-plugin'
OUTPUT = ROOT / 'SmartCollectionsSync.zip'
IMPORT_NAME_FILE = PLUGIN_DIR / 'plugin-import-name-smartcollections_sync.txt'


def build_zip(output: Path | None = None) -> Path:
    dest = output or OUTPUT
    if not IMPORT_NAME_FILE.is_file():
        raise SystemExit(f'Missing {IMPORT_NAME_FILE}')

    with zipfile.ZipFile(dest, 'w', zipfile.ZIP_DEFLATED) as zf:
        for path in sorted(PLUGIN_DIR.glob('*.py')):
            zf.write(path, path.name)
        zf.write(IMPORT_NAME_FILE, IMPORT_NAME_FILE.name)

    print(f'Wrote {dest} ({dest.stat().st_size} bytes)')
    return dest


def install_plugin() -> None:
    subprocess.check_call(
        ['calibre-customize', '-b', str(PLUGIN_DIR)],
        cwd=ROOT,
    )
    print('Installed plugin. Restart Calibre to load it.')


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        'command',
        nargs='?',
        choices=('zip', 'install'),
        default='zip',
    )
    parser.add_argument('-o', '--output', default='')
    args = parser.parse_args(argv)

    if args.command == 'install':
        install_plugin()
        return 0

    output = Path(args.output) if args.output else OUTPUT
    build_zip(output)
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
