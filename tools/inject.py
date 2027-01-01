# Copyright (c) 2027 hooray804
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of the MPL was not distributed with this file,
# You can obtain one at https://mozilla.org/MPL/2.0/.
# This Source Code Form is "Incompatible With Secondary Licenses", as defined by the Mozilla Public License, v. 2.0.

"""inject.py <thin arm64 Mach-O> <dylib install path>: append LC_LOAD_DYLIB, refusing if header padding is short."""
import struct,sys
p,name=sys.argv[1],sys.argv[2].encode()
with open(p,'r+b') as f:
    h=bytearray(f.read(1<<16)); magic,=struct.unpack_from('<I',h,0); assert magic==0xfeedfacf,'not thin arm64'
    n,sz=struct.unpack_from('<II',h,16); pos=32; first=1<<62
    for _ in range(n):
        c,s=struct.unpack_from('<II',h,pos)
        if c==0x19:
            ns,=struct.unpack_from('<I',h,pos+64)
            for i in range(ns):
                off,=struct.unpack_from('<I',h,pos+72+80*i+48)
                if off: first=min(first,off)
        if c in(0xc,0x80000018):
            o,=struct.unpack_from('<I',h,pos+8)
            if h[pos+o:pos+s].rstrip(b'\0')==name: sys.exit('already injected')
        pos+=s
    assert pos==32+sz
    L=(24+len(name)+1+7)&~7; cmd=struct.pack('<IIIIII',0xc,L,24,2,0x10000,0x10000)+name; cmd=cmd.ljust(L,b'\0')
    assert pos+L<=min(first,len(h)),f'no room: {first-pos} bytes'
    assert not any(h[pos:pos+L]),'padding not empty'
    f.seek(pos); f.write(cmd); f.seek(16); f.write(struct.pack('<II',n+1,sz+L))
    print(f'injected, padding left {first-pos-L}')
