#!/usr/bin/env python3
"""Ubah foto ikon item (assets/items/*.png) menjadi scripts/embed/ikon_item.lua.

GTA V tidak bisa menggambar PNG langsung dari file, jadi tiap foto diperkecil lalu dipecah menjadi
kotak-kotak berwarna (DRAW_RECT) yang digabung sebanyak mungkin. Dibuat dua ukuran per item:
  s = kecil, untuk kotak di grid inventory      b = besar, untuk panel rincian item
Cara pakai (dari folder repo):  python3 tools/embed_items.py
Butuh: pip install pillow
Tambah item baru: taruh PNG di assets/items/, tambahkan namanya di KODE di bawah, jalankan ulang.
"""
import os, sys
from PIL import Image

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
SRC = os.path.join(ROOT, "assets", "items")
OUT = os.path.join(ROOT, "scripts", "embed", "ikon_item.lua")

UKURAN = {"s": (36, 28), "b": (56, 40)}      # sisi terpanjang (petak), jumlah warna. Makin besar = makin jelas tapi makin berat
TERANG_MIN = 105                              # rata-rata kecerahan minimal ikon (0-255): foto senjata yang gelap diangkat supaya terlihat di latar gelap
ALPHA_GAMBAR = 80                             # piksel dengan alpha di bawah ini tidak digambar (sebelumnya 110: ujung tipis senjata ikut hilang)
LATAR = (24, 30, 37)                          # warna tepi foto dicampur ke latar kotak inventory
ALFABET = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz+/"

# kode item di inventory.lua -> nama file di assets/items (tanpa .png). Selain ini nama kode = nama file.
ALIAS = {"uang": "cash", "roti": "bread", "air": "water"}
KODE = ["uang", "roti", "burger", "air", "soda"]
KODE += [f[:-4] for f in sorted(os.listdir(SRC)) if f.startswith("WEAPON_") and f.endswith(".png")]

def angkat_terang(rgb, a):
    """Foto senjata hitam di latar gelap nyaris tak terlihat: kalau rata-rata kecerahan di bawah TERANG_MIN, angkat dengan gamma."""
    import math
    px, ap = rgb.load(), a.load()
    tot = n = 0
    for y in range(rgb.size[1]):
        for x in range(rgb.size[0]):
            if ap[x, y] > ALPHA_GAMBAR:
                r, g, b = px[x, y]
                tot += 0.299 * r + 0.587 * g + 0.114 * b
                n += 1
    if n == 0:
        return rgb
    rata = max(tot / n, 1.0)
    if rata >= TERANG_MIN:
        return rgb
    gam = max(0.35, math.log(TERANG_MIN / 255.0) / math.log(rata / 255.0))
    lut = [int(round(255 * (i / 255.0) ** gam)) for i in range(256)]
    out = rgb.point(lut * 3)
    out.paste(Image.new("RGB", rgb.size, LATAR), (0, 0), a.point(lambda v: 255 if v <= ALPHA_GAMBAR else 0))
    return out

def konversi(nama_file, sisi, ncol):
    im = Image.open(os.path.join(SRC, nama_file + ".png")).convert("RGBA")
    bb = im.getchannel("A").point(lambda a: 255 if a > 24 else 0).getbbox()
    im = im.crop(bb)
    w, h = im.size
    s = sisi / max(w, h)
    nw, nh = max(1, round(w * s)), max(1, round(h * s))
    im = im.resize((nw, nh), Image.LANCZOS)
    a = im.getchannel("A")
    rgb = Image.new("RGB", im.size, LATAR)
    rgb.paste(im, (0, 0), a)
    rgb = angkat_terang(rgb, a)
    q = rgb.quantize(ncol, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)
    pal = q.getpalette()[:ncol * 3]
    px, ap = q.load(), a.load()
    g = [[px[x, y] if ap[x, y] > ALPHA_GAMBAR else -1 for x in range(nw)] for y in range(nh)]
    pakai = [[False] * nw for _ in range(nh)]
    data = []
    for y in range(nh):
        for x in range(nw):
            if pakai[y][x] or g[y][x] < 0:
                continue
            c, w2 = g[y][x], 1
            while x + w2 < nw and not pakai[y][x + w2] and g[y][x + w2] == c:
                w2 += 1
            h2 = 1
            while y + h2 < nh and all(not pakai[y + h2][x + k] and g[y + h2][x + k] == c for k in range(w2)):
                h2 += 1
            for yy in range(y, y + h2):
                for xx in range(x, x + w2):
                    pakai[yy][xx] = True
            data.append(ALFABET[x] + ALFABET[y] + ALFABET[w2] + ALFABET[h2] + ALFABET[c])
    ph = "".join("%02x%02x%02x" % tuple(pal[i:i + 3]) for i in range(0, len(pal), 3))
    return nw, nh, ph, "".join(data), len(data)

def main():
    o = ["-- GENERATED oleh tools/embed_items.py dari assets/items/*.png - jangan diedit tangan.",
         "-- Tiap item: s = ikon kecil (grid), b = ikon besar (rincian). { lebar, tinggi, palet hex, data }.",
         "-- Data = 5 huruf per kotak: x, y, lebar, tinggi, nomor warna (alfabet base64 0-9A-Za-z+/).",
         "IKON_ITEM = IKON_ITEM or {}"]
    total = 0
    for kode in KODE:
        nf = ALIAS.get(kode, kode)
        if not os.path.exists(os.path.join(SRC, nf + ".png")):
            sys.exit("ERROR: assets/items/%s.png tidak ada" % nf)
        bag = []
        for k, (sisi, ncol) in UKURAN.items():
            nw, nh, ph, data, n = konversi(nf, sisi, ncol)
            bag.append('%s={%d,%d,"%s","%s"}' % (k, nw, nh, ph, data))
            total += n
        o.append('IKON_ITEM["%s"]={%s}' % (kode, ",".join(bag)))
    open(OUT, "w", encoding="utf-8").write("\n".join(o) + "\n")
    print("ditulis", OUT, "-", len(KODE), "item,", total, "kotak,", os.path.getsize(OUT), "byte")

main()
