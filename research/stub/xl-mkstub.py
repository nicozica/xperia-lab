#!/usr/bin/env python3
"""Build or verify an Android boot image (header v0) whose arm64 kernel entry is
replaced by a small payload, keeping everything else from a reference image.

The reference kernel is Image.gz with appended DTBs. Only code0 (offset 0) is
patched to `b 0x40` and the payload is placed at 0x40 (must be a zero area).
Ramdisk, second stage, header fields, cmdline and the appended DTB blob are kept
byte-identical; kernel_size and the AOSP SHA1 id are recomputed.

Usage:
  xl-mkstub.py build  --base REF.img --payload P.bin --out OUT.img
  xl-mkstub.py verify --base REF.img --payload P.bin --img OUT.img
"""
import argparse
import gzip
import hashlib
import struct
import sys
import zlib

PAYLOAD_OFF = 0x40
FREE_END = 0x800          # first non-zero byte after the header in the TWRP 4.9 Image
BRANCH_TO_PAYLOAD = 0x14000000 | (PAYLOAD_OFF // 4)   # b #0x40


def parse(path):
    b = open(path, 'rb').read()
    if b[:8] != b'ANDROID!':
        sys.exit(f'{path}: not an Android boot image')
    f = dict(zip(('ks', 'ka', 'rs', 'ra', 'ss', 'sa', 'ta', 'ps', 'hv', 'osv'),
                 struct.unpack_from('<10I', b, 8)))
    if f['hv'] != 0:
        sys.exit(f'{path}: header version {f["hv"]} unsupported')
    ps = f['ps']
    pg = lambda n: (n + ps - 1) // ps * ps
    ko = ps
    ro = ko + pg(f['ks'])
    so = ro + pg(f['rs'])
    f.update(raw=b, hdr=b[:ps], kern=b[ko:ko + f['ks']], rd=b[ro:ro + f['rs']],
             second=b[so:so + f['ss']], end=so + pg(f['ss']))
    return f


def split_kernel(k):
    d = zlib.decompressobj(16 + zlib.MAX_WBITS)
    image = d.decompress(k)
    if not d.eof:
        sys.exit('kernel gzip stream truncated')
    return image, d.unused_data


def aosp_id(kern, rd, second):
    h = hashlib.sha1()
    for blob in (kern, rd, second):
        h.update(blob)
        h.update(struct.pack('<I', len(blob)))
    return h.digest()


def patch_image(image, payload):
    if PAYLOAD_OFF + len(payload) > FREE_END:
        sys.exit(f'payload too large ({len(payload)} B)')
    if any(image[PAYLOAD_OFF:PAYLOAD_OFF + len(payload)]):
        sys.exit('payload area in reference Image is not zero')
    if image[56:60] != b'ARM\x64':
        sys.exit('reference Image has no ARM64 magic')
    out = bytearray(image)
    out[0:4] = struct.pack('<I', BRANCH_TO_PAYLOAD)
    out[PAYLOAD_OFF:PAYLOAD_OFF + len(payload)] = payload
    return bytes(out)


def build(a):
    ref = parse(a.base)
    payload = open(a.payload, 'rb').read()
    image, dtbs = split_kernel(ref['kern'])
    new_image = patch_image(image, payload)
    gz = gzip.compress(new_image, compresslevel=9, mtime=0)
    kern = gz + dtbs
    ps = ref['ps']
    pad = lambda blob: blob + b'\0' * ((-len(blob)) % ps)
    hdr = bytearray(ref['hdr'])
    struct.pack_into('<I', hdr, 8, len(kern))
    hdr[576:608] = aosp_id(kern, ref['rd'], ref['second']).ljust(32, b'\0')
    out = bytes(hdr) + pad(kern) + pad(ref['rd']) + pad(ref['second'])
    open(a.out, 'wb').write(out)
    print(f'wrote {a.out} ({len(out)} B), kernel {len(kern)} B, payload {len(payload)} B')


def verify(a):
    ref, img = parse(a.base), parse(a.img)
    payload = open(a.payload, 'rb').read()
    ok = True

    def check(name, cond):
        nonlocal ok
        ok &= bool(cond)
        print(f'{"OK  " if cond else "FAIL"} {name}')

    for k in ('ka', 'rs', 'ra', 'ss', 'sa', 'ta', 'ps', 'hv', 'osv'):
        check(f'header {k} == ref', ref[k] == img[k])
    check('name+cmdline (48..576) == ref', ref['hdr'][48:576] == img['hdr'][48:576])
    check('extra cmdline (608..1632) == ref', ref['hdr'][608:1632] == img['hdr'][608:1632])
    check('ramdisk == ref', ref['rd'] == img['rd'])
    check('second == ref', ref['second'] == img['second'])
    check('no trailing data', img['end'] == len(img['raw']))
    check('id == AOSP SHA1', img['hdr'][576:596] == aosp_id(img['kern'], img['rd'], img['second']))
    ri, rd = split_kernel(ref['kern'])
    ii, idt = split_kernel(img['kern'])
    check('appended DTB blob == ref', rd == idt)
    check('Image length == ref', len(ri) == len(ii))
    diff = [i for i in range(min(len(ri), len(ii))) if ri[i] != ii[i]]
    lim = PAYLOAD_OFF + len(payload)
    check(f'all Image diffs within 0x0..{lim:#x} ({len(diff)} bytes)', all(i < lim for i in diff))
    check('code0 == b 0x40', struct.unpack_from('<I', ii, 0)[0] == BRANCH_TO_PAYLOAD)
    check('payload at 0x40', ii[PAYLOAD_OFF:lim] == payload)
    check('Image header 8..64 == ref', ri[8:64] == ii[8:64])
    sys.exit(0 if ok else 1)


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest='cmd', required=True)
    b = sub.add_parser('build')
    b.add_argument('--base', required=True)
    b.add_argument('--payload', required=True)
    b.add_argument('--out', required=True)
    v = sub.add_parser('verify')
    v.add_argument('--base', required=True)
    v.add_argument('--payload', required=True)
    v.add_argument('--img', required=True)
    a = p.parse_args()
    build(a) if a.cmd == 'build' else verify(a)


if __name__ == '__main__':
    main()
