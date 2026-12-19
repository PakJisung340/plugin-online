#!/usr/bin/env python3
"""Ubah ikon roda menu (assets/menu/*.png, dari lucky_menu) menjadi scripts/embed/ikon_menu.lua.

Sama seperti embed_items.py: GTA V tidak bisa menggambar PNG dari file, jadi tiap gambar diperkecil lalu
dipecah menjadi kotak-kotak warna (DRAW_RECT) yang digabung sebanyak mungkin.
Cara pakai (dari folder repo):  python3 tools/embed_menu.py        Butuh: pip install pillow
Ikon baru: taruh PNG di assets/menu/ lalu tambahkan namanya (tanpa .png) di IKON di bawah, jalankan ulang.
"""
import os, sys
from PIL import Image

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
SRC = os.path.join(ROOT, "assets", "menu")
OUT = os.path.join(ROOT, "scripts", "embed", "ikon_menu.lua")

SISI, NCOL = 26, 18          # sisi terpanjang (petak) dan jumlah warna per ikon
TERANG_MIN = 110             # ikon gelap (HP, helm, kunci, topeng) diangkat supaya terlihat di tile gelap
ALPHA_GAMBAR = 80
LATAR = (22, 28, 36)         # warna tile menu (tepi ikon dicampur ke sini)
ALFABET = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz+/"

IKON = ["hp", "inventory", "pakaian", "animation", "document", "billing", "idcard", "mobil",
        "home", "changeseat", "engine", "doors", "trunk", "hood",
        "kembali", "kanan-depan", "kanan-belakang", "kiri-belakang", "kiri-depan",
        "cktp", "ktp", "csim", "sim", "csenjata", "senjata", "key", "trunke",
        "earphone", "helm", "celana", "baju", "kacamata", "sandal", "topeng"]

def angkat_terang(rgb, a):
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

def konversi(nama):
    im = Image.open(os.path.join(SRC, nama + ".png")).convert("RGBA")
    bb = im.getchannel("A").point(lambda a: 255 if a > 24 else 0).getbbox()
    im = im.crop(bb)
    w, h = im.size
    s = SISI / max(w, h)
    nw, nh = max(1, round(w * s)), max(1, round(h * s))
    im = im.resize((nw, nh), Image.LANCZOS)
    a = im.getchannel("A")
    rgb = Image.new("RGB", im.size, LATAR)
    rgb.paste(im, (0, 0), a)
    rgb = angkat_terang(rgb, a)
    q = rgb.quantize(NCOL, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)
    pal = q.getpalette()[:NCOL * 3]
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
    o = ["-- GENERATED oleh tools/embed_menu.py dari assets/menu/*.png - jangan diedit tangan.",
         "-- Tiap ikon: { lebar, tinggi, palet hex, data }. Data = 5 huruf per kotak: x, y, lebar, tinggi, nomor warna.",
         "IKON_MENU = IKON_MENU or {}"]
    total = 0
    for nama in IKON:
        if not os.path.exists(os.path.join(SRC, nama + ".png")):
            sys.exit("ERROR: assets/menu/%s.png tidak ada" % nama)
        nw, nh, ph, data, n = konversi(nama)
        o.append('IKON_MENU["%s"]={%d,%d,"%s","%s"}' % (nama, nw, nh, ph, data))
        total += n
        print("%-16s %3d kotak" % (nama, n))
    open(OUT, "w", encoding="utf-8").write("\n".join(o) + "\n")
    print("ditulis", OUT, "-", len(IKON), "ikon,", total, "kotak,", os.path.getsize(OUT), "byte")

main()
