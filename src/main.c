/* Plugin tes koneksi mabar. Belum menyinkronkan apa pun di dalam game. */
#include <orbis/libkernel.h>
#include <arpa/inet.h>
#include <netinet/in.h>
#include <pthread.h>
#include <stdio.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <unistd.h>

/* LAN: "255.255.255.255". Internet: isi IP publik VPS. */
#define SERVER_IP "192.168.1.8"
#define PORT 47777
#define HELLO "MABAR1"
#define EXPORT __attribute__((visibility("default")))

EXPORT const char *g_pluginName = "mabar";
EXPORT const char *g_pluginDesc = "Tes koneksi mabar";
EXPORT const char *g_pluginAuth = "saya";
EXPORT unsigned int g_pluginVersion = 0x00000100;

static void klog(const char *m) { sceKernelDebugOutText(0, m); }

static volatile int running;
static pthread_t worker;

static void *net_thread(void *arg) {
    klog("[mabar] thread jalan, membuat socket\n");
    int s = socket(AF_INET, SOCK_DGRAM, 0);
    if (s < 0) { klog("[mabar] GAGAL socket()\n"); return NULL; }

    int on = 1;
    setsockopt(s, SOL_SOCKET, SO_BROADCAST, &on, sizeof(on));
    struct timeval timeout = {1, 0};
    setsockopt(s, SOL_SOCKET, SO_RCVTIMEO, &timeout, sizeof(timeout));

    struct sockaddr_in local = {0}, dest = {0}, peer;
    local.sin_family = dest.sin_family = AF_INET;
    local.sin_port = dest.sin_port = htons(PORT);
    local.sin_addr.s_addr = htonl(INADDR_ANY);
    dest.sin_addr.s_addr = inet_addr(SERVER_IP);

    if (bind(s, (struct sockaddr *)&local, sizeof(local)) < 0) {
        klog("[mabar] GAGAL bind() port 47777\n");
        close(s);
        return NULL;
    }
    klog("[mabar] socket OK, mulai kirim ke " SERVER_IP "\n");
    int sent = 0;

    while (running) {
        ssize_t r = sendto(s, HELLO, sizeof(HELLO), 0, (struct sockaddr *)&dest, sizeof(dest));
        if (r < 0) {
            if (sent == 0) klog("[mabar] sendto() GAGAL\n");
        } else if (++sent % 5 == 1) {
            char m[64];
            snprintf(m, sizeof(m), "[mabar] terkirim ke server: %d paket\n", sent);
            klog(m);
        }

        char buf[64];
        socklen_t len = sizeof(peer);
        ssize_t n = recvfrom(s, buf, sizeof(buf), 0, (struct sockaddr *)&peer, &len);
        if (n == sizeof(HELLO) && memcmp(buf, HELLO, n) == 0) {
            char msg[96];
            snprintf(msg, sizeof(msg), "[mabar] paket dari %s\n", inet_ntoa(peer.sin_addr));
            sceKernelDebugOutText(0, msg);
        }
        sleep(1);
    }
    close(s);
    return NULL;
}

EXPORT int plugin_load(int argc, const char *argv[]) {
    klog("[mabar] plugin_load dipanggil\n");
    running = 1;
    if (pthread_create(&worker, NULL, net_thread, NULL) != 0) running = 0;
    return 0;
}

EXPORT int plugin_unload(int argc, const char *argv[]) {
    if (running) {
        running = 0;
        pthread_join(worker, NULL);
    }
    return 0;
}
