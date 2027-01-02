/* aa_tbt_follow.c - live Android Auto Gen3 HUD/cluster TBT follower.
 *
 * Reads S/T/D messages from /tmp/aa_tbt.sock (sent by tbt_aa.so injected in
 * AppProjection) and drives the validated micom-manager wire frames on
 * /dev/ttyS1.  No libhudshim, no micommanager restart.
 *
 * TBT list codes / LHT roundabout (Zielinformationen) reusable from
 * addioCable hud.rs (LocalPaperAI).  Basic PDK 1.5 T/D/S path; rich GAL 1.6
 * (dest/ETA/lanes) to follow.
 *
 * Build: gcc -O2 -static -o aa-tbt-follow aa_tbt_follow.c
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <fcntl.h>
#include <signal.h>
#include <time.h>
#include <errno.h>
#include <poll.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <sys/stat.h>

#define TBT_SOCK "/tmp/aa_tbt.sock"
#define TBT_LOG  "/tmp/aa_tbt_follow.log"

static int tty = -1;
static volatile sig_atomic_t stop;

/* ---------- wire helpers (same as hud_demo.c) ---------- */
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
    unsigned char b[16]; size_t n = 0;
    b[n++] = 0xAA; b[n++] = 0x04; b[n++] = 0x00; b[n++] = 0x0B;
    b[n++] = (unsigned char)(id >> 8); b[n++] = (unsigned char)id;
    b[n++] = 0x08; memcpy(b + n, d, 8); n += 8;
    b[n] = xr(b, n); n++;
    if (tty >= 0) { ssize_t r = write(tty, b, n); (void)r; }
    sleep_ms(3);
}
static void wtp(unsigned id, const unsigned char *m, size_t len)
{
    unsigned char b[300]; size_t n = 0;
    if (len > 81) len = 81;
    b[n++] = 0xAA; b[n++] = 0x04; b[n++] = 0x03;
    b[n++] = (unsigned char)(2 + 1 + len + 1);
    b[n++] = (unsigned char)(id >> 8); b[n++] = (unsigned char)id;
    b[n++] = (unsigned char)len;
    memcpy(b + n, m, len); n += len;
    b[n++] = 0; b[n] = xr(b, n); n++;
    if (tty >= 0) { ssize_t r = write(tty, b, n); (void)r; }
}

static void log_line(const char *s)
{
    FILE *f = fopen(TBT_LOG, "a");
    if (!f) return;
    time_t t = time(NULL); struct tm tm;
    localtime_r(&t, &tm);
    fprintf(f, "%04d-%02d-%02d %02d:%02d:%02d %s\n", tm.tm_year + 1900,
            tm.tm_mon + 1, tm.tm_mday, tm.tm_hour, tm.tm_min, tm.tm_sec, s);
    fclose(f);
}

/* ---------- text encoders ---------- */
static size_t utf16_le(unsigned char *out, size_t cap, const char *s, size_t maxbytes)
{
    size_t n = 0;
    if (maxbytes > cap) maxbytes = cap;
    for (const unsigned char *p = (const unsigned char *)s; *p && n + 2 <= maxbytes; p++) {
        out[n++] = *p; out[n++] = 0;
    }
    return n;
}
static size_t build_dest(unsigned char *out, const char *s)
{
    size_t n = 0; out[n++] = 0xF4; out[n++] = 0x00;
    n += utf16_le(out + n, 80 - n, s, 60);
    return n;
}
static size_t build_street(unsigned char *out, const char *s)
{
    size_t n = 0; out[n++] = 0xF0;
    n += utf16_le(out + n, 80 - n, s, 72);
    out[n++] = 0; out[n++] = 0;
    return n;
}
static size_t build_list(unsigned char *out, unsigned char c0, unsigned char c1,
                         unsigned char c2, unsigned char count, const char *s)
{
    size_t n = 0;
    out[n++] = 0xF2; out[n++] = count;
    out[n++] = c0; out[n++] = c1; out[n++] = c2;
    n += utf16_le(out + n, 80 - n, s, 60);
    out[n++] = 0; out[n++] = 0; out[n++] = 0;
    return n;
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
    unsigned char b_lanes[81]; memset(b_lanes, 0, sizeof b_lanes); b_lanes[0] = 0xF1;
    if (tty < 0) return;
    wcan(0x4CC, c4cc_end); wcan(0x4E8, c4e8); wcan(0x640, c640); wcan(0x63E, c63e);
    wcan(0x4CC, c4cc_idle);
    wtp(0x6E7, b_street, sizeof b_street); sleep_ms(310);
    wtp(0x6E7, b_list, sizeof b_list);     sleep_ms(310);
    wtp(0x680, b_lanes, sizeof b_lanes);   sleep_ms(10);
    wtp(0x681, b_lanes, sizeof b_lanes);
}

/* ---------- AA -> Gen3 mapping ---------- */
typedef struct { unsigned char code, arrow, mode; } Look;
static Look L(unsigned char c, unsigned char a) { Look l = { c, a, 0x0D }; return l; }
static Look arrive_l(void) { Look l = { 0x71, 0x00, 0x71 }; return l; }

static void roundabout_octant(int angle, unsigned char *k, unsigned char *arrow)
{
    int a = ((angle % 360) + 360) % 360;
    if (a > 180) a -= 360;
    if (a >= -22 && a <= 22) { *k = 0; *arrow = 0x00; }
    else if (a >= 23 && a <= 67) { *k = 1; *arrow = 0x06; }
    else if (a >= 68 && a <= 112) { *k = 3; *arrow = 0x0C; }
    else if (a >= 113 && a <= 157) { *k = 4; *arrow = 0x12; }
    else if (a >= -67 && a <= -23) { *k = 11; *arrow = 0x2A; }
    else if (a >= -112 && a <= -68) { *k = 9; *arrow = 0x24; }
    else if (a >= -157 && a <= -113) { *k = 8; *arrow = 0x1E; }
    else { *k = 6; *arrow = 0x18; }
}
static Look look_roundabout(int exit_angle, int left_hand)
{
    unsigned char k, arrow; roundabout_octant(exit_angle, &k, &arrow);
    Look l; l.code = (unsigned char)((left_hand ? 0xC0 : 0x60) + k);
    l.arrow = arrow; l.mode = (unsigned char)(left_hand ? 0x21 : 0x20);
    return l;
}

static Look map_look(int mtype, int has_lht, int lht, int has_exit, int exit_angle)
{
    int left_hand = has_lht ? lht : 0;
    Look uturn = left_hand ? (Look){0x49,0x0C,0x1F} : (Look){0x48,0x24,0x1F};
    Look off_r = L(0x42,0x06), off_l = L(0x47,0x2A);
    Look hw_r = L(0x42,0x03), hw_l = L(0x47,0x2D);
    Look rmp_r = L(0x42,0x06), rmp_l = L(0x47,0x2A);
    if (mtype == 1 || mtype == 20) return L(0x46,0x24);
    if (mtype == 2 || mtype == 21) return L(0x43,0x0C);
    if (mtype == 4 || mtype == 18 || mtype == 26) return uturn;
    if ((mtype >= 6 && mtype <= 7) || (mtype >= 28 && mtype <= 46))
        return look_roundabout(exit_angle, left_hand);
    if (mtype == 19) return look_roundabout(180, left_hand);
    if (mtype == 8) {
        if (has_exit && exit_angle <= -5) return off_l;
        if (has_exit && exit_angle >= 5) return off_r;
        return left_hand ? off_l : off_r;
    }
    if (mtype == 23) return off_r;
    if (mtype == 22) return off_l;
    if (mtype == 10 || mtype == 12 || mtype == 24 || mtype == 25 || mtype == 27)
        return arrive_l();
    if (mtype == 13 || mtype == 52) return hw_l;
    if (mtype == 14 || mtype == 53) return hw_r;
    if (mtype == 47) return L(0x45,0x1E);
    if (mtype == 48) return L(0x44,0x12);
    if (mtype == 49) return L(0x47,0x2A);
    if (mtype == 50) return L(0x42,0x06);
    if (mtype == 51) {
        if (has_exit && exit_angle >= 5) return rmp_r;
        if (has_exit && exit_angle <= -5) return rmp_l;
        if (!has_exit) return left_hand ? hw_l : hw_r;
        return L(0x41,0x00);
    }
    if (mtype == 9) {
        if (has_exit && exit_angle >= 10) return rmp_r;
        if (has_exit && exit_angle <= -10) return rmp_l;
        if (!has_exit) return left_hand ? rmp_l : rmp_r;
        return L(0x41,0x00);
    }
    return L(0x41,0x00);
}

/* ---------- state ---------- */
static int active, status_code, near_mode;
static int have_turn, have_dist, text_dirty;
static int turn_side, event_code, turn_angle = -1, turn_number = -1;
static int dist_m, time_s, disp_e3, unit_code;
static int has_lht, lht, has_exit, exit_angle;
static int mtype = 0;
static char road[160];
static Look look = {0x41,0x00,0x0D};
static int imperial;
static time_t last_rx;

/* enc/sub/quantize from hud.rs */
enum { SUB_M=0, SUB_KM=1, SUB_MI=2, SUB_YD=4 };
static unsigned int quantize_small(unsigned int v)
{
    if (v <= 2) return 0;
    if (v <= 7) return 5;
    return ((v + 5) / 10) * 10;
}
static int sub_for(unsigned int d, int imp)
{
    if (!imp) return d < 1000 ? SUB_M : SUB_KM;
    return d < 161 ? SUB_YD : SUB_MI;
}
static void enc(unsigned int d, int sub, unsigned char *nb, unsigned short *val, unsigned char *tenths)
{
    if (sub == SUB_M) { *nb = 0; *val = (unsigned short)(quantize_small(d) > 990 ? 990 : quantize_small(d)); *tenths = 0; }
    else if (sub == SUB_KM) { *nb = 1; *val = (unsigned short)((d / 1000) > 0xFFFE ? 0xFFFE : d / 1000); *tenths = (unsigned char)((d % 1000) / 100); }
    else if (sub == SUB_YD) { unsigned int y = (unsigned int)((double)d / 0.9144 + 0.5); *nb = 4; *val = (unsigned short)(quantize_small(y) > 990 ? 990 : quantize_small(y)); *tenths = 0; }
    else { unsigned int t = (unsigned int)((double)d / 160.9344 + 0.5); *nb = 2; *val = (unsigned short)(t / 10); *tenths = (unsigned char)(t % 10); }
}
static unsigned char bar_level(unsigned int d, int near)
{
    if (!near) return 0;
    unsigned int b = ((d + 39) / 40) * 10;
    if (b < 10) b = 10; if (b > 90) b = 90;
    return (unsigned char)b;
}

static void map_turn(void)
{
    /* NavigationNextTurnEvent::NextTurnEnum from addioCable hud.rs on_aa_turn */
    int mt = 0; has_lht = 0; lht = 0; has_exit = 0; exit_angle = 0;
    switch (event_code) {
    case 3: mt = turn_side == 1 ? 49 : (turn_side == 2 ? 50 : 0); break;
    case 4: mt = turn_side == 1 ? 1 : (turn_side == 2 ? 2 : 0); break;
    case 5: mt = turn_side == 1 ? 47 : (turn_side == 2 ? 48 : 0); break;
    case 6: mt = 4; has_lht = 1; lht = (turn_side == 2); break;
    case 7: case 10: mt = turn_side == 1 ? 49 : (turn_side == 2 ? 50 : 0); break;
    case 8: mt = turn_side == 1 ? 22 : (turn_side == 2 ? 23 : 8); break;
    case 9: mt = turn_side == 1 ? 13 : (turn_side == 2 ? 14 : 0); break;
    case 11: mt = 6; has_lht = 1; lht = (turn_side == 1); has_exit = 1; exit_angle = 0; break;
    case 12: case 13: {
        int lh = (turn_side == 1); int mt2 = (turn_number >= 1 && turn_number <= 19) ? 27 + turn_number : 6;
        int ang = 0;
        if (turn_angle >= 0 && turn_angle <= 360) {
            int rel = lh ? (turn_angle - 180) : (180 - turn_angle);
            if (rel < -180) rel = -180; if (rel > 180) rel = 180; ang = rel;
        }
        mt = mt2; has_lht = 1; lht = lh; has_exit = 1; exit_angle = ang;
        break;
    }
    case 19: mt = 12; break;
    default: mt = 0; break;
    }
    mtype = mt;
    look = map_look(mtype, has_lht, lht, has_exit, exit_angle);
}

static void send_can(int include_slow)
{
    if (!active || !have_turn || !have_dist) return;
    unsigned int d = dist_m >= 0 ? (unsigned int)dist_m : 0;
    int sub = sub_for(d, imperial);
    unsigned char nb, t; unsigned short val;
    enc(d, sub, &nb, &val, &t);
    unsigned char v0 = (unsigned char)(val & 0xFF), v1 = (unsigned char)(val >> 8);
    unsigned char c4cc[8];
    if (near_mode) {
        c4cc[0] = look.mode; c4cc[1] = 0; c4cc[2] = 0; c4cc[3] = look.arrow;
        c4cc[4] = v0; c4cc[5] = v1; c4cc[6] = nb; c4cc[7] = (unsigned char)(t << 4);
    } else {
        c4cc[0] = look.code; c4cc[1] = 0; c4cc[2] = 0; c4cc[3] = 0xFF;
        c4cc[4] = v0; c4cc[5] = v1; c4cc[6] = (unsigned char)(0xF0 | nb); c4cc[7] = (unsigned char)(t << 4);
    }
    unsigned char c63e[8] = { (unsigned char)((t << 4) | nb), 0xFF, v0, v1, 0xFF, 0xFF, 0xFF, 0xFF };
    unsigned char c640[8] = { 0xFF, 0xFF, 0xFF, 0x00, 0xFF, 0xFF, 0xFF, bar_level(d, near_mode) };
    unsigned char arrow = near_mode ? look.arrow : 0xFF;
    unsigned char c4e8[8] = { 0xFF, 0xFF, 0xFF, arrow, 0xFF, 0xFF, 0xFF, 0x00 };
    wcan(0x4CC, c4cc);
    if (include_slow) { wcan(0x63E, c63e); wcan(0x640, c640); }
    wcan(0x4E8, c4e8);
}

static void send_text(void)
{
    if (!active || !have_turn) return;
    unsigned char street[80], list[80];
    size_t sn = 0, ln = 0;
    if (road[0]) sn = build_street(street, road);
    ln = build_list(list, look.code, 0, 0, 1, road);
    if (sn) { wtp(0x6E7, street, sn); sleep_ms(310); }
    wtp(0x6E7, list, ln);
    text_dirty = 0;
}

static void render(int slow, int text)
{
    if (!active || !have_turn || !have_dist) return;
    send_can(slow);
    if (text) send_text();
}

static void on_line(char *line)
{
    if (!line[0]) return;
    if (line[0] == 'S' && line[1] == '\t') {
        int st = atoi(line + 2);
        last_rx = time(NULL);
        if (st == 1 || st == 3) {
            if (!active) { active = 1; have_turn = 0; have_dist = 0; text_dirty = 0; near_mode = 0; }
            status_code = st;
            if (st == 3) render(1, 0);
        } else {
            if (active) { clear_hud(); log_line("status end -> clear"); }
            active = 0; have_turn = 0; have_dist = 0; status_code = 0;
        }
        return;
    }
    if (line[0] == 'T' && line[1] == '\t') {
        char *save = NULL;
        strtok_r(line, "\t", &save);              /* T */
        char *a = strtok_r(NULL, "\t", &save);    /* side */
        char *b = strtok_r(NULL, "\t", &save);    /* event */
        char *c = strtok_r(NULL, "\t", &save);    /* angle */
        char *d = strtok_r(NULL, "\t", &save);    /* number */
        char *e = strtok_r(NULL, "\t", &save);    /* road (rest is road) */
        if (!a || !b || !c || !d) return;
        turn_side = atoi(a); event_code = atoi(b); turn_angle = atoi(c); turn_number = atoi(d);
        road[0] = 0;
        if (e) { snprintf(road, sizeof(road), "%s", e); char *nl = strchr(road, '\n'); if (nl) *nl = 0; }
        if (!active) { active = 1; }
        have_turn = 1; map_turn(); text_dirty = 1; last_rx = time(NULL);
        if (have_dist) { render(1, 1); }
        return;
    }
    if (line[0] == 'D' && line[1] == '\t') {
        int dm = -1, ts = 0, e3 = 0, u = 1;
        if (sscanf(line, "D\t%d\t%d\t%d\t%d", &dm, &ts, &e3, &u) != 4) return;
        dist_m = dm; time_s = ts; disp_e3 = e3; unit_code = u; imperial = (u >= 4);
        if (!active) { active = 1; }
        int was_near = near_mode;
        if (near_mode) near_mode = (dm <= 450);
        else near_mode = (dm <= 400);
        have_dist = 1; last_rx = time(NULL);
        if (have_turn) {
            int tchange = (near_mode != was_near) || text_dirty;
            render(1, tchange);
        }
        return;
    }
}

static void on_sig(int s) { (void)s; stop = 1; }

int main(int argc, char **argv)
{
    const char *tty_path = argc > 1 ? argv[1] : "/dev/ttyS1";
    tty = open(tty_path, O_WRONLY | O_NOCTTY);
    if (tty < 0) { perror(tty_path); return 1; }
    signal(SIGINT, on_sig); signal(SIGTERM, on_sig);

    int fd = socket(AF_UNIX, SOCK_DGRAM | SOCK_NONBLOCK | SOCK_CLOEXEC, 0);
    if (fd < 0) { perror("socket"); return 1; }
    unlink(TBT_SOCK);
    struct sockaddr_un sa; memset(&sa, 0, sizeof(sa)); sa.sun_family = AF_UNIX;
    snprintf(sa.sun_path, sizeof(sa.sun_path), "%s", TBT_SOCK);
    if (bind(fd, (struct sockaddr *)&sa, sizeof(sa)) != 0) { perror("bind"); return 1; }
    chmod(TBT_SOCK, 0777);
    log_line("follower start");

    int tick = 0;
    while (!stop) {
        struct pollfd p = { .fd = fd, .events = POLLIN };
        int pr = poll(&p, 1, 200);
        if (pr > 0) {
            char buf[512];
            for (;;) {
                ssize_t r = recv(fd, buf, sizeof(buf) - 1, MSG_DONTWAIT);
                if (r <= 0) break;
                buf[r] = 0;
                char *save = NULL;
                for (char *ln = strtok_r(buf, "\n", &save); ln; ln = strtok_r(NULL, "\n", &save))
                    on_line(ln);
            }
        }
        tick++;
        if (active && have_turn && have_dist) {
            send_can((tick % 5) == 0);
            /* re-send F2 list/street periodically so native-nav idle frames do not win */
            if ((tick % 10) == 0 || text_dirty) send_text();
        }
    }
    if (active) clear_hud();
    close(fd); unlink(TBT_SOCK); close(tty);
    log_line("follower stop");
    return 0;
}
