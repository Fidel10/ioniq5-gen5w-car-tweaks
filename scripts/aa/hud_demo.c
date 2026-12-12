/* hud_demo — parked HUD/cluster TBT smoke test for 3Gen (IONIQ 5/6, EV6).
 *
 * Writes the exact micom-manager wire frames from LocalPaperAI's hud.rs and
 * JacobPantuso/numen-docs (docs/cluster-and-hud.md) to /dev/ttyS1:
 *   - Periodic CAN (200 ms): 0x4CC (maneuver), 0x63E (HUD turn distance),
 *     0x640 (approach bar), 0x4E8 (destination/ETA)
 *   - ISO-TP on 0x6E7 (paced >= 300 ms apart so MICOM ISO-TP does not collide):
 *     * F4 00 <UTF-16LE destination>
 *     * F0    <UTF-16LE street> 00 00
 *     * F2 00 00 (blank list) followed 300 ms later by:
 *     * F2 <count> <code1> <code2> <code3> <UTF-16LE street> 00 00 00
 *       (CRITICAL: the windshield HUD ignores 0x4CC's cluster arrow and
 *       displays NOTHING unless it receives an F2 maneuver-list message
 *       plus 0x63E turn distance!)
 *   - ISO-TP on 0x680 + 0x681: F1 81-byte HUD lane graphic
 *
 * Does NOT require libhudshim.so or restarting micommanager_userspace.
 * Clears all cluster/HUD state on exit.
 *
 * Build: gcc -O2 -static -o hud_demo hud_demo.c
 * Run:   ./hud_demo [/dev/ttyS1] [seconds]
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <fcntl.h>
#include <signal.h>
#include <time.h>

static int tty = -1;
static volatile sig_atomic_t stop;

static unsigned char xr(const unsigned char *b, size_t n)
{
    unsigned char x = 0;
    for (size_t i = 0; i < n; i++) x ^= b[i];
    return x;
}

static void sleep_ms(long ms)
{
    struct timespec ts = { ms / 1000, (ms % 1000) * 1000000L };
    nanosleep(&ts, NULL);
}

static void wcan(unsigned id, const unsigned char d[8])
{
    unsigned char b[16];
    size_t n = 0;
    b[n++] = 0xAA; b[n++] = 0x04; b[n++] = 0x00; b[n++] = 0x0B;
    b[n++] = (unsigned char)(id >> 8); b[n++] = (unsigned char)id;
    b[n++] = 0x08;
    memcpy(b + n, d, 8); n += 8;
    b[n] = xr(b, n); n++;
    if (tty >= 0) { ssize_t r = write(tty, b, n); (void)r; }
    sleep_ms(3);
}

static void wtp(unsigned id, const unsigned char *m, size_t len)
{
    unsigned char b[300];
    size_t n = 0;
    if (len > 81) len = 81;
    b[n++] = 0xAA; b[n++] = 0x04; b[n++] = 0x03;
    b[n++] = (unsigned char)(2 + 1 + len + 1); /* id hi/lo + len + msg + 00 */
    b[n++] = (unsigned char)(id >> 8); b[n++] = (unsigned char)id;
    b[n++] = (unsigned char)len;
    memcpy(b + n, m, len); n += len;
    b[n++] = 0;
    b[n] = xr(b, n); n++;
    if (tty >= 0) { ssize_t r = write(tty, b, n); (void)r; }
}

/* F4 00 <UTF-16LE dest> (matches hud.rs text_destination) */
static size_t build_dest(unsigned char *out, const char *s)
{
    size_t n = 0;
    out[n++] = 0xF4; out[n++] = 0x00;
    for (const char *p = s; *p && n + 2 <= 80; p++) {
        out[n++] = (unsigned char)*p;
        out[n++] = 0x00;
    }
    return n;
}

/* F0 <UTF-16LE street> 00 00 (matches hud.rs text_street) */
static size_t build_street(unsigned char *out, const char *s)
{
    size_t n = 0;
    out[n++] = 0xF0;
    for (const char *p = s; *p && n + 4 <= 80; p++) {
        out[n++] = (unsigned char)*p;
        out[n++] = 0x00;
    }
    out[n++] = 0x00; out[n++] = 0x00;
    return n;
}

/* F2 <count> <c0> <c1> <c2> <UTF-16LE street> 00 00 00 (matches hud.rs text_list) */
static size_t build_list(unsigned char *out, unsigned char c0, unsigned char c1,
                         unsigned char c2, unsigned char count, const char *s)
{
    size_t n = 0;
    out[n++] = 0xF2;
    out[n++] = count;
    out[n++] = c0;
    out[n++] = c1;
    out[n++] = c2;
    for (const char *p = s; *p && n + 5 <= 80; p++) {
        out[n++] = (unsigned char)*p;
        out[n++] = 0x00;
    }
    out[n++] = 0x00; out[n++] = 0x00; out[n++] = 0x00;
    return n;
}

/* F1 81-byte lane guidance message (3 lanes: straight grey, right white, right white) */
static void build_lanes(unsigned char out[81])
{
    memset(out, 0, 81);
    out[0] = 0xF1;
    out[1] = 3; /* 3 lanes */
    out[3] = 0x03; /* lane 0: grey */
    out[4] = 0x01; /* lane 1: white (recommended) */
    out[5] = 0x01; /* lane 2: white (recommended) */
    out[19] = 0x01; /* lane 0: straight */
    out[22] = 0x03; /* lane 1: right */
    out[25] = 0x03; /* lane 2: right */
}

static void clear_hud(void)
{
    static const unsigned char c4cc_end[8]  = {0x03,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xF0};
    static const unsigned char c4cc_idle[8] = {0x08,0,0,0,0,0,0,0};
    static const unsigned char c4e8[8]      = {0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0x00};
    static const unsigned char c640[8]      = {0xFF,0xFF,0xFF,0x00,0xFF,0xFF,0xFF,0x00};
    static const unsigned char c63e[8]      = {0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0x00,0x00};
    static const unsigned char b_street[3]  = {0xF0,0x00,0x00};
    static const unsigned char b_list[3]    = {0xF2,0x00,0x00};
    static const unsigned char b_dest[3]    = {0xF4,0x00,0x00};
    unsigned char b_lanes[81];
    memset(b_lanes, 0, sizeof b_lanes);
    b_lanes[0] = 0xF1;

    if (tty >= 0) {
        wcan(0x4CC, c4cc_end);
        wcan(0x4E8, c4e8);
        wcan(0x640, c640);
        wcan(0x63E, c63e);
        wcan(0x4CC, c4cc_idle);
        wtp(0x6E7, b_street, sizeof b_street); sleep_ms(310);
        wtp(0x6E7, b_list, sizeof b_list);     sleep_ms(310);
        wtp(0x6E7, b_dest, sizeof b_dest);     sleep_ms(310);
        wtp(0x680, b_lanes, sizeof b_lanes);   sleep_ms(10);
        wtp(0x681, b_lanes, sizeof b_lanes);
    }
}

static void on_sig(int s) { (void)s; stop = 1; }

int main(int argc, char **argv)
{
    const char *path = argc > 1 ? argv[1] : "/dev/ttyS1";
    int secs = argc > 2 ? atoi(argv[2]) : 15;
    tty = open(path, O_WRONLY | O_NOCTTY);
    if (tty < 0) { perror(path); return 1; }

    signal(SIGINT, on_sig); signal(SIGTERM, on_sig);

    /* Far (600 m -> right turn 0x43, next turn 300 m) then Near (250 m -> right turn 0x0D/0x0C, bar 70) */
    static const unsigned char d4cc_far[8]  = {0x43,0,0,0xFF,0x58,0x02,0xF0,0};
    static const unsigned char d63e_far[8]  = {0,0,0x58,0x02,0x2C,0x01,0x78,0};
    static const unsigned char d640_far[8]  = {0x58,0x02,0,0,0xFF,0xFF,0xFF,0};
    static const unsigned char d4e8_far[8]  = {0x01,18,15,0xFF,0x01,0x00,0x60,0};

    static const unsigned char d4cc_near[8] = {0x0D,0,0,0x0C,0xFA,0,0,0};
    static const unsigned char d63e_near[8] = {0,0,0xFA,0,0x2C,0x01,0x78,0};
    static const unsigned char d640_near[8] = {0xFA,0,0,0,0xFF,0xFF,0xFF,70};
    static const unsigned char d4e8_near[8] = {0x00,18,15,0x0C,0x9E,0x02,0x60,0};

    static const unsigned char b_list[3] = {0xF2,0x00,0x00};
    unsigned char dest[80], street[80], list[80], lanes[81];
    size_t dn = build_dest(dest, "HUD DEMO");
    size_t sn = build_street(street, "Testvej");
    /* F2 maneuver list: right turn (0x43), left turn (0x46), destination (0x71) */
    size_t ln = build_list(list, 0x43, 0x46, 0x71, 3, "Testvej");
    build_lanes(lanes);

    /* 1. Send initial CAN frames + paced ISO-TP text/maneuver list (300 ms between 0x6E7 TP frames) */
    wcan(0x4CC, d4cc_far);
    wcan(0x63E, d63e_far);
    wcan(0x640, d640_far);
    wcan(0x4E8, d4e8_far);
    wtp(0x6E7, dest, dn);                 sleep_ms(310);
    wtp(0x6E7, street, sn);               sleep_ms(310);
    wtp(0x6E7, b_list, sizeof b_list);    sleep_ms(310);
    wtp(0x6E7, list, ln);                 sleep_ms(50);

    int lanes_sent = 0;
    int total_ticks = secs * 5;
    for (int i = 0; i < total_ticks && !stop; i++) {
        int near = (i >= 15); /* first 3 s far (600 m), then near (250 m + lanes) */
        if (!near) {
            wcan(0x4CC, d4cc_far);
            if ((i % 5) == 0) {
                wcan(0x63E, d63e_far);
                wcan(0x640, d640_far);
            }
            wcan(0x4E8, d4e8_far);
        } else {
            wcan(0x4CC, d4cc_near);
            if ((i % 5) == 0) {
                wcan(0x63E, d63e_near);
                wcan(0x640, d640_near);
            }
            wcan(0x4E8, d4e8_near);
            if (!lanes_sent) {
                wtp(0x680, lanes, sizeof lanes); sleep_ms(10);
                wtp(0x681, lanes, sizeof lanes);
                lanes_sent = 1;
            }
        }
        sleep_ms(190);
    }

    clear_hud();
    close(tty);
    return 0;
}
