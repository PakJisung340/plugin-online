/* Satu-satunya batas ke SDK PS4. Implementasi: platform_orbis.c (PS4) atau stub host. */
#ifndef SHV_PLATFORM_H
#define SHV_PLATFORM_H

#include <stddef.h>
#include <stdint.h>

#define SHV_DIR "/data/GoldHEN/scripthook"

/* Alamat load dan ukuran segmen kode (R-X) modul utama game. Ukuran dipakai untuk memindai. */
void plat_main_module(uintptr_t *base_out, size_t *text_size_out);
/* Mulai thread latar. Return 0 sukses. */
int  plat_start_thread(void *(*fn)(void *), void *arg);
void plat_sleep_ms(unsigned ms);
/* Ditiadakan: tidak menulis apa pun. */
void plat_log(const char *msg);
/* Log roleplay dipisah: ROLEPLAY_LOG_DIR/roleplay.log */
#define ROLEPLAY_LOG_DIR "/data/GoldHEN/Roleplay"
void plat_roleplaylog(const char *msg);
void plat_meminfo(long long *flex, long long *direct);  /* byte bebas; -1 = gagal dibaca */
void plat_crashlog(const char *msg);   /* ditiadakan */
/* 0 kalau penulisan log pernah gagal (folder tidak ada / tidak boleh ditulis). */
int  plat_log_ok(void);
/* Tampilkan notifikasi di layar PS4 (boleh berisi \n). */
void plat_notify(const char *msg);
/* Baca seluruh file; buffer dari malloc, NUL-terminated. Return 0 sukses. */
int  plat_read_file(const char *path, char **buf, size_t *len);
/* Tulis (timpa) file; buat folder SHV_DIR/cinema kalau belum ada. Return 0 sukses. */
int  plat_write_file(const char *path, const char *data, size_t len);
/* Paket DLC hasil unduhan: ROLEPLAY_LOG_DIR/dlc/<nama>/dlc.rpf (folder dibuat bertingkat). 0 = sukses. nama sudah divalidasi pemanggil. */
int  plat_simpan_dlc(const char *nama, const char *data, size_t len);
int  plat_ada_dlc(const char *nama);      /* 1 kalau dlc.rpf ada */

/* Nama semua modul (PRX/SPRX/eboot) yang sedang dimuat, satu per baris. Return jumlah modul, -1 gagal. */
int  plat_module_names(char *out, size_t n);

/* Diagnosis saat layout tidak ditemukan (log + dump opsional). */
void plat_diag(uintptr_t base, size_t size);

#endif
