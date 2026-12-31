#!/usr/bin/env python3
"""Build the portable local-plugin release kit from an explicit file allowlist."""
import argparse
import hashlib
import json
import os
import re
import tempfile
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

PLUGIN_FILES = (
    '.codex-plugin/plugin.json', '.mcp.json',
    'scripts/classflow-mcp', 'skills/classflow/SKILL.md',
)


def _atomic_write_bytes(target: Path, data: bytes) -> None:
    if target.is_symlink():
        raise ValueError(f'Refusing to overwrite symlink output: {target}')
    fd, tmp_name = tempfile.mkstemp(dir=target.parent, prefix=target.name + '.', suffix='.tmp')
    try:
        with os.fdopen(fd, 'wb') as handle:
            handle.write(data)
        os.chmod(tmp_name, 0o644)
        os.replace(tmp_name, target)
    except Exception:
        try:
            os.unlink(tmp_name)
        except OSError:
            pass
        raise


def package(root: Path, output: Path) -> list[Path]:
    plugin = root / 'plugins/classflow'
    manifest = json.loads((plugin / '.codex-plugin/plugin.json').read_text())
    version = manifest['version']
    if not re.fullmatch(r'\d+\.\d+\.\d+', version):
        raise ValueError('Invalid plugin version')
    sources = {f'plugins/classflow/{name}': plugin / name for name in PLUGIN_FILES}
    sources.update({
        'scripts/install_mcp.sh': root / 'scripts/install_mcp.sh',
        'README.md': root / 'docs/CHATGPT_RELEASE_SETUP.md',
        'docs/CHATGPT_INTEGRATION.md': root / 'docs/CHATGPT_INTEGRATION.md',
        'docs/ANTIGRAVITY_INTEGRATION.md': root / 'docs/ANTIGRAVITY_INTEGRATION.md',
        'examples/antigravity/mcp_config.json': root / 'examples/antigravity/mcp_config.json',
        'LICENSE': root / 'LICENSE',
    })
    # Read and validate everything before writing any artifact. Never traverse user configuration.
    payload = {}
    for name, source in sources.items():
        if source.is_symlink() or not source.is_file():
            raise ValueError(f'Missing or symlinked release source: {name}')
        payload[name] = source.read_bytes()
    output.mkdir(parents=True, exist_ok=True)
    archive = output / f'ClassFlow-Local-Plugin-{version}.zip'
    guide = output / 'ClassFlow-ChatGPT-Setup.md'
    for target in (archive, guide, archive.with_name(archive.name + '.sha256'), guide.with_name(guide.name + '.sha256')):
        if target.is_symlink():
            raise ValueError(f'Refusing to overwrite symlink output: {target}')
    fd, tmp_zip = tempfile.mkstemp(dir=output, prefix=archive.name + '.', suffix='.tmp')
    os.close(fd)
    try:
        with ZipFile(tmp_zip, 'w', compression=ZIP_DEFLATED) as bundle:
            for name, data in sorted(payload.items()):
                info = ZipInfo(f'ClassFlow-Local-Plugin/{name}', date_time=(2020, 1, 1, 0, 0, 0))
                info.create_system = 3
                executable = name in ('scripts/install_mcp.sh', 'plugins/classflow/scripts/classflow-mcp')
                info.external_attr = (0o100755 if executable else 0o100644) << 16
                info.compress_type = ZIP_DEFLATED
                bundle.writestr(info, data)
        os.chmod(tmp_zip, 0o644)
        os.replace(tmp_zip, archive)
    except Exception:
        try:
            os.unlink(tmp_zip)
        except OSError:
            pass
        raise
    _atomic_write_bytes(guide, payload['README.md'])
    artifacts = [archive, guide]
    checksums = []
    for artifact in artifacts:
        line = f'{hashlib.sha256(artifact.read_bytes()).hexdigest()}  {artifact.name}\n'
        checksum = artifact.with_name(artifact.name + '.sha256')
        _atomic_write_bytes(checksum, line.encode('utf-8'))
        checksums.append(checksum)
    return artifacts + checksums


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output', type=Path, default=Path(__file__).resolve().parent.parent / 'dist')
    args = parser.parse_args()
    for artifact in package(Path(__file__).resolve().parent.parent, args.output):
        print(artifact)
