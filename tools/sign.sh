#!/bin/zsh
# Copyright (c) 2027 hooray804
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
# You can obtain one at https://mozilla.org/MPL/2.0/.
# This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

# Signs an IPA made by make_ipa.py with your own certificate. macOS only.
#   tools/sign.sh <app.ipa> <profile.mobileprovision> [output.ipa]
# The team, the permissions and the certificate all come from the profile; nothing about you is kept in this folder.
set -e
[ $# -ge 2 ] || { sed -n '7,9s/^# *//p' "$0"; exit 2; }
IPA="${1:A}"; PROFILE="${2:A}"; OUT="${${3:-${1:r}-signed.ipa}:A}"
[ -e "$OUT" ] && { echo "STOP: $OUT is already there"; exit 1; }
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
ditto -xk "$IPA" "$W/x"; apps=("$W"/x/Payload/*.app(N)); [ $#apps = 1 ] || { echo "STOP: no app in this file"; exit 1; }; APP="$apps[1]"
security cms -D -i "$PROFILE" -o "$W/profile.plist"
# entitle <Info.plist> <output>: writes the permissions for one app or extension and prints the certificate to use
entitle() { python3 -I - "$W/profile.plist" "$1" "$2" <<'P'
import hashlib, plistlib, subprocess, sys
profile, info = (plistlib.load(open(p, 'rb')) for p in sys.argv[1:3])
ent, bundle = profile['Entitlements'], info['CFBundleIdentifier']
prefix, _, pattern = ent['application-identifier'].partition('.')
if not (pattern == bundle or pattern.endswith('*') and bundle.startswith(pattern[:-1])):
    sys.exit(f'STOP: this profile is for {pattern}, not {bundle}. Use make_ipa.py --bundle-id' + (' or --remove-extensions.' if 'NSExtension' in info or 'EXAppExtensionAttributes' in info else '.'))
full = f'{prefix}.{bundle}'
ent = {k: v for k, v in ent.items() if v not in ('*', ['*'])}        # a wildcard is a permit to choose, not a value
ent['application-identifier'] = full
ent['keychain-access-groups'] = [full]
plistlib.dump(ent, open(sys.argv[3], 'wb'))
mine = subprocess.run(['security', 'find-identity', '-v', '-p', 'codesigning'], capture_output=True, text=True).stdout
for c in profile['DeveloperCertificates']:
    h = hashlib.sha1(c).hexdigest().upper()
    if h in mine:
        print(h); break
else:
    sys.exit('STOP: the certificate of this profile is not in your keychain')
P
}
# sign <file> [codesign options]: silent, unless it fails
sign() { local f="$1"; shift; codesign -f -s "$ID" --timestamp=none --generate-entitlement-der "$@" "$f" 2>"$W/err" || { cat "$W/err" >&2; echo "STOP: could not sign ${f:t}" >&2; exit 1; }; }
libraries() { local f; for f in "$1"/Frameworks/*.(framework|dylib)(N); do sign "$f"; done; }
[ -d "$APP/Watch" ] && { echo "STOP: this profile cannot sign the watch app. Use make_ipa.py --remove-extensions."; exit 1; }
# From the inside out: what is inside a bundle is part of its signature.
for ext in "$APP"/(PlugIns|Extensions)/*.appex(N); do
  ID=$(entitle "$ext/Info.plist" "$W/ext.plist")
  cp "$PROFILE" "$ext/embedded.mobileprovision"
  libraries "$ext"; sign "$ext" --entitlements "$W/ext.plist"
done
ID=$(entitle "$APP/Info.plist" "$W/ent.plist")
cp "$PROFILE" "$APP/embedded.mobileprovision"
libraries "$APP"; sign "$APP" --entitlements "$W/ent.plist"
codesign --verify --deep --strict "$APP"
(cd "$W/x" && zip -qry -1 "$OUT" Payload); echo "signed $OUT"
