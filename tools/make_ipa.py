#!/usr/bin/env python3
# Copyright (c) 2026 hooray804
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
# You can obtain one at https://mozilla.org/MPL/2.0/.
# This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

"""Puts NewTalk into your own copy of KakaoTalk. Works on macOS, Windows and Linux; needs only Python 3.9 or later.

    python3 tools/make_ipa.py KakaoTalk.ipa
    python3 tools/make_ipa.py KakaoTalk.ipa --bundle-id com.example.talk --name "Talk 2"
    python3 tools/make_ipa.py KakaoTalk.ipa --remove-extensions

The result is not signed: install it with a tool that signs, or use tools/sign.sh. The original file is never changed."""
import argparse, pathlib, plistlib, re, struct, subprocess, sys, tempfile, zipfile

HERE = pathlib.Path(__file__).resolve().parent
VERSION = ('26.11.2', '2026.12.22.1')      # the only one patch.py knows
DYLIB = 'NewTalk.dylib'
EXTENSIONS = ('PlugIns/', 'Extensions/', 'Watch/')      # apps and extensions inside the app


def stop(why):
    sys.exit(f'STOP: {why}')


def encrypted(head):
    """Is the app still encrypted by the App Store? Nothing can be added to such a file."""
    if struct.unpack_from('<I', head)[0] != 0xfeedfacf:
        stop('the app is not a plain arm64 file')
    pos = 32
    for _ in range(struct.unpack_from('<I', head, 16)[0]):
        kind, size = struct.unpack_from('<II', head, pos)
        if kind == 0x2c:                    # LC_ENCRYPTION_INFO_64
            return struct.unpack_from('<I', head, pos + 16)[0] != 0
        pos += size
    return False


def run(script, *args):
    done = subprocess.run([sys.executable, '-I', str(HERE / script), *map(str, args)], capture_output=True, text=True)
    if done.returncode:
        stop(f'{script}: {(done.stderr or done.stdout).strip()}')


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('ipa', type=pathlib.Path, help=f'decrypted KakaoTalk {VERSION[0]}')
    p.add_argument('-o', '--output', type=pathlib.Path, help='default: NewTalk.ipa beside the original')
    p.add_argument('--dylib', type=pathlib.Path, help=f'default: {DYLIB} in this folder or the one above')
    p.add_argument('--bundle-id', help='install as a separate app; also removes the addresses (kakaotalk:// ...) it would share with the original')
    p.add_argument('--name', help='name below the icon')
    p.add_argument('--remove-extensions', action='store_true', help='leave out the widgets, the share sheet and the watch app, for a certificate that covers one app only')
    a = p.parse_args()

    if a.bundle_id and not re.fullmatch(r'[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+', a.bundle_id):
        stop(f'{a.bundle_id} is not a bundle identifier')
    out = a.output or a.ipa.with_name('NewTalk.ipa')
    dylib = a.dylib or next((d for d in (HERE.parent / DYLIB, HERE / DYLIB) if d.is_file()), None)
    if not dylib or not dylib.is_file():
        stop(f'{DYLIB} not found. Run build.sh first.')
    if not a.ipa.is_file():
        stop(f'{a.ipa} not found')
    if out.exists():
        stop(f'{out} is already there')

    with zipfile.ZipFile(a.ipa) as src, tempfile.TemporaryDirectory() as tmp:
        plists = [n for n in src.namelist() if n.startswith('Payload/') and n.endswith('.app/Info.plist') and n.count('/') == 2]
        if len(plists) != 1:
            stop('no app, or more than one, in this file')
        app = plists[0][:-len('Info.plist')]
        info = plistlib.loads(src.read(plists[0]))
        found = (info.get('CFBundleShortVersionString'), info.get('CFBundleVersion'))
        if info.get('CFBundleExecutable') != 'KakaoTalk' or found != VERSION:
            stop(f'this is {info.get("CFBundleExecutable")} {found[0]} ({found[1]}); only KakaoTalk {VERSION[0]} ({VERSION[1]}) works')
        if f'{app}Frameworks/{DYLIB}' in src.namelist():
            stop('the tweak is already in this file')

        binary = pathlib.Path(tmp) / 'KakaoTalk'
        binary.write_bytes(src.read(f'{app}KakaoTalk'))
        with binary.open('rb') as f:
            if encrypted(f.read(1 << 16)):
                stop('this app is still encrypted by the App Store')
        run('patch.py', binary)
        run('inject.py', binary, f'@rpath/{DYLIB}')

        old = info['CFBundleIdentifier']
        if a.bundle_id:
            info = moved(info, old, a.bundle_id)
            info.pop('CFBundleURLTypes', None)
        if a.name:
            info['CFBundleDisplayName'] = a.name

        part = out.with_name(out.name + '.part')
        try:
            with zipfile.ZipFile(part, 'w', zipfile.ZIP_DEFLATED, compresslevel=1) as dst:
                for item in src.infolist():
                    name = item.filename[len(app):] if item.filename.startswith(app) else None
                    if name is not None and (name.startswith('_CodeSignature/') or name == 'embedded.mobileprovision'):
                        continue            # of the old signature
                    if a.remove_extensions and name and name.startswith(EXTENSIONS):
                        continue
                    if name == 'KakaoTalk':
                        data = binary.read_bytes()
                    elif name == 'Info.plist':
                        data = plistlib.dumps(info, fmt=plistlib.FMT_BINARY)
                    else:
                        data = src.read(item)
                        if a.name and name and name.count('/') == 1 and name.endswith('.lproj/InfoPlist.strings'):
                            data = renamed(data, a.name)
                        if a.bundle_id and name and name.startswith(EXTENSIONS) and re.search(r'\.(appex|app)/Info\.plist$', name):
                            data = plistlib.dumps(moved(plistlib.loads(data), old, a.bundle_id), fmt=plistlib.FMT_BINARY)
                    dst.writestr(item, data, compresslevel=1)
                new = zipfile.ZipInfo(f'{app}Frameworks/{DYLIB}', (2026, 1, 1, 0, 0, 0))
                new.external_attr = 0o100755 << 16
                new.compress_type = zipfile.ZIP_DEFLATED
                dst.writestr(new, dylib.read_bytes())
            part.replace(out)
        finally:
            part.unlink(missing_ok=True)
    print(f'made {out} (not signed yet)')


def moved(d, old, new):
    """An Info.plist: its identifier, and those it points to, must begin with the one of the app. KakaoTalk also looks for the folder it shares with
    its extensions in two ways, by the identifier of the app and by APP_GROUPS_IDENTIFIER: unless both agree, the share sheet finds no login."""
    if isinstance(d, dict):
        if 'APP_GROUPS_IDENTIFIER' in d:
            d = {**d, 'APP_GROUPS_IDENTIFIER': f'group.{new}'}
        return {k: new + v[len(old):] if k in ('CFBundleIdentifier', 'WKCompanionAppBundleIdentifier', 'WKAppBundleIdentifier')
                and isinstance(v, str) and (v == old or v.startswith(old + '.')) else moved(v, old, new) for k, v in d.items()}
    return d


def renamed(data, name):
    try:
        d = plistlib.loads(data)
    except Exception:                       # the old text form: left as it is
        return data
    if 'CFBundleDisplayName' not in d:
        return data
    d['CFBundleDisplayName'] = name
    return plistlib.dumps(d, fmt=plistlib.FMT_BINARY)


if __name__ == '__main__':
    main()
