"""Compile -> parse round trip on made-up pictures. Needs only numpy, runs anywhere."""
import numpy as np
import derle
r = np.random.default_rng(1)
def kirp(a):   # what survives RGB565
    a = a.copy(); k = a.shape[2] - 1 if a.shape[2] == 4 else 3
    a[..., 0] &= 0xF8; a[..., 1] &= 0xFC; a[..., 2] &= 0xF8
    return a, k
duz = np.zeros((40, 300, 3), np.uint8); duz[10:20, 50:250] = (61, 123, 255)       # long runs
gurultu = r.integers(0, 256, (60, 200, 3), np.uint8)                              # no runs, > 127 literals
buyuk = r.integers(0, 256, (300, 300, 3), np.uint8)                               # > 64 KB, offset overflow
saydam = r.integers(0, 256, (33, 21, 4), np.uint8)                                # with alpha
for sikistir in (0, 1):
    for ad, a in dict(duz=duz, gurultu=gurultu, buyuk=buyuk, saydam=saydam).items():
        b = derle.build([('BG', [a], 5, 7, 9, sikistir, 0, 0)])
        e = derle.parse(b)[0]
        assert (e['x'], e['y'], e['w'], e['h']) == (5, 7, a.shape[1], a.shape[0]), ad
        bek, k = kirp(a); c = derle.rgba(e['fs'][0])
        assert (c[..., :3] == bek[..., :3]).all(), (ad, sikistir)
        if a.shape[2] == 4: assert (c[..., 3] == a[..., 3]).all(), ad
print("compiler round trip ok")
