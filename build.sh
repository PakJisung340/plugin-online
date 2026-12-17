#!/bin/sh
set -e
TC="$OO_PS4_TOOLCHAIN"
mkdir -p out
clang --target=x86_64-pc-freebsd12-elf -fPIC -funwind-tables -isysroot "$TC" -isystem "$TC/include" -c src/main.c -o out/main.o
ld.lld -m elf_x86_64 -pie --eh-frame-hdr --script "$TC/link.x" -L"$TC/lib" "$TC/lib/crtlib.o" out/main.o -lc -lkernel -o out/mabar.elf
"$TC/bin/linux/create-fself" -in=out/mabar.elf -out=out/mabar.oelf --lib=out/mabar.prx --paid 0x3800000000000011
