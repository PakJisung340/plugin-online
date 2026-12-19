#!/usr/bin/env python3
"""Siapkan gambar kartu HD (assets/kartu/*.png) menjadi file .dds untuk dimasukkan ke texture dictionary "kartu_id".

Langkah:
  1. python3 tools/buat_tekstur_kartu.py          -> out_kartu/idcard.dds, license.dds, firearm.dds (512x256, DXT5/ARGB)
  2. OpenIV: buat kartu_id.ytd (Import DDS, nama tekstur = idcard / license / firearm), lalu ubah ke format PS4
     dengan konverter ytd2otd milikmu, taruh di folder stream/ yang dimuat game.
  2b. Bungkus kartu_id.otd (dan setup2.xml) menjadi dlc.rpf PS4, taruh di server: <folder relay.py>/unduhan/kartu/dlc.rpf
      PS4 mengunduhnya otomatis saat masuk Roleplay (scripts/embed/unduh_dlc.lua), lalu memasangnya ke /data/GoldHEN/Roleplay/dlc/kartu/.
  3. Di game, lucky_menu.lua otomatis memakai DRAW_SPRITE bila dictionary "kartu_id" ada; kalau tidak ada, pakai kotak warna lama.
Butuh: pip install pillow
"""
import os
from PIL import Image

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
SRC = os.path.join(ROOT, "assets", "kartu")
OUT = os.path.join(ROOT, "out_kartu")
NAMA = ["idcard", "license", "firearm"]
W, H = 512, 256          # pangkat dua (wajib bagus untuk GTA); sprite digambar dengan rasio kartu asli 457:272


def tulis_dds_argb(im, path):
    """DDS tanpa kompresi A8R8G8B8 (paling aman dibaca OpenIV, hasil paling tajam)."""
    w, h = im.size
    px = im.convert("RGBA").tobytes("raw", "BGRA")
    hdr = bytearray(128)
    def u32(o, v): hdr[o:o + 4] = int(v).to_bytes(4, "little")
    hdr[0:4] = b"DDS "
    u32(4, 124); u32(8, 0x1 | 0x2 | 0x4 | 0x1000 | 0x8)    # CAPS|HEIGHT|WIDTH|PIXELFORMAT|PITCH
    u32(12, h); u32(16, w); u32(20, w * 4)
    u32(76, 32); u32(80, 0x1 | 0x40)                         # ALPHAPIXELS|RGB
    u32(88, 32); u32(92, 0x00FF0000); u32(96, 0x0000FF00); u32(100, 0x000000FF); u32(104, 0xFF000000)
    u32(108, 0x1000)
    open(path, "wb").write(bytes(hdr) + px)


def main():
    os.makedirs(OUT, exist_ok=True)
    for n in NAMA:
        im = Image.open(os.path.join(SRC, n + ".png")).convert("RGBA")
        im = im.resize((W, H), Image.LANCZOS)
        im.save(os.path.join(OUT, n + ".png"))
        tulis_dds_argb(im, os.path.join(OUT, n + ".dds"))
        print("ok", n, im.size)

main()
