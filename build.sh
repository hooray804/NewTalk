#!/bin/zsh
# Copyright (c) 2027 hooray804
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
# You can obtain one at https://mozilla.org/MPL/2.0/.
# This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

# Builds NewTalk.dylib (arm64, iOS 18 or later). Needs Xcode.
set -e; cd "${0:A:h}"
frameworks=(UIKit Foundation CoreGraphics CoreData Security WebKit Photos ImageIO AVFoundation CoreMedia UserNotifications DeviceCheck LocalAuthentication PhotosUI QuartzCore CFNetwork Network UniformTypeIdentifiers)
xcrun -sdk iphoneos clang -arch arm64 -miphoneos-version-min=18.0 -fobjc-arc -O2 -Wall -dynamiclib -install_name @rpath/NewTalk.dylib \
  ${=frameworks/#/-framework } src/*.m -lsqlite3 -o NewTalk.dylib
codesign -f -s - --timestamp=none NewTalk.dylib 2>/dev/null   # a signature of nobody; the IPA is signed again anyway
echo "built NewTalk.dylib"
