/* tbt_aa.c - in-process AA turn-by-turn capture for Gen5W_L AppProjection.
 *
 * Enables NavigationStatusService in the AA ServiceDiscoveryResponse (the
 * stock AppProjection leaves setInstanceINavigationStatusServiceCB uncalled),
 * hooks the NavigationStatusCallback vtable in liblinux-head-unit.so and
 * forwards status/turn/distance events to /tmp/aa_tbt.sock.
 *
 * Companion: aa_tbt_follow (writes the validated Gen3 HUD/cluster frames to
 * /dev/ttyS1).  No libhudshim, no micommanager restart.
 */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <errno.h>
#include <stdarg.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <sys/xattr.h>
#include <pthread.h>
#include <time.h>
#include <unistd.h>

#define TBT_SOCK "/tmp/aa_tbt.sock"
#define TBT_LOG  "/tmp/aa_tbt.log"

typedef struct {
    char *ptr;
    size_t len;
    union { char buf[16]; size_t cap; } u;
} CxxString;

typedef void (*NavStatusCbFn)(void *, int);
typedef void (*NavTurnCbFn)(void *, const CxxString *, int, int,
                            const CxxString *, int, int);
typedef void (*NavDistCbFn)(void *, int, int, int, int);

static NavStatusCbFn g_orig_status;
static NavTurnCbFn   g_orig_turn;
static NavDistCbFn   g_orig_dist;
static int g_dummy_ok;
static int g_vtable_done;
static pthread_mutex_t g_log_mu = PTHREAD_MUTEX_INITIALIZER;

static void tbt_log(const char *fmt, ...)
{
    char b[512];
    va_list ap;
    va_start(ap, fmt);
    vsnprintf(b, sizeof(b), fmt, ap);
    va_end(ap);
    pthread_mutex_lock(&g_log_mu);
    FILE *f = fopen(TBT_LOG, "a");
    if (f) {
        fprintf(f, "[tbt] %s\n", b);
        fclose(f);
    }
    pthread_mutex_unlock(&g_log_mu);
}

static void tbt_send(const char *msg, size_t len)
{
    struct sockaddr_un sa;
    memset(&sa, 0, sizeof(sa));
    sa.sun_family = AF_UNIX;
    snprintf(sa.sun_path, sizeof(sa.sun_path), "%s", TBT_SOCK);
    int fd = socket(AF_UNIX, SOCK_DGRAM | SOCK_NONBLOCK | SOCK_CLOEXEC, 0);
    if (fd < 0) return;
    (void)fsetxattr(fd, "security.SMACK64IPIN", "*", 1, 0);
    (void)fsetxattr(fd, "security.SMACK64IPOUT", "@", 1, 0);
    (void)sendto(fd, msg, len, MSG_DONTWAIT | MSG_NOSIGNAL,
                 (const struct sockaddr *)&sa, sizeof(sa));
    close(fd);
}

static void nav_status_cb(void *self, int status)
{
    char pkt[48];
    int n = snprintf(pkt, sizeof(pkt), "S\t%d\n", status);
    if (n > 0) tbt_send(pkt, (size_t)n);
    tbt_log("status=%d", status);
    if (!g_dummy_ok && g_orig_status) g_orig_status(self, status);
}

static void nav_turn_cb(void *self, const CxxString *road, int turn_side,
                        int event, const CxxString *image, int turn_angle,
                        int turn_number)
{
    (void)image;
    char clean[192];
    size_t rlen = (road && road->ptr && road->len > 0) ? road->len : 0;
    if (rlen >= sizeof(clean)) rlen = sizeof(clean) - 1;
    for (size_t i = 0; i < rlen; i++) {
        char c = road->ptr[i];
        clean[i] = (c == '\t' || c == '\r' || c == '\n' || c == '\0') ? ' ' : c;
    }
    clean[rlen] = 0;
    char pkt[320];
    int n = snprintf(pkt, sizeof(pkt), "T\t%d\t%d\t%d\t%d\t%s\n",
                     turn_side, event, turn_angle, turn_number, clean);
    if (n > 0) {
        size_t plen = (size_t)n < sizeof(pkt) ? (size_t)n : sizeof(pkt) - 1;
        tbt_send(pkt, plen);
    }
    tbt_log("turn side=%d event=%d angle=%d num=%d road='%s'",
            turn_side, event, turn_angle, turn_number, clean);
    if (!g_dummy_ok && g_orig_turn)
        g_orig_turn(self, road, turn_side, event, image, turn_angle, turn_number);
}

static void nav_dist_cb(void *self, int dist_m, int time_s, int disp_e3, int unit)
{
    char pkt[128];
    int n = snprintf(pkt, sizeof(pkt), "D\t%d\t%d\t%d\t%d\n",
                     dist_m, time_s, disp_e3, unit);
    if (n > 0) tbt_send(pkt, (size_t)n);
    tbt_log("dist=%d time=%d disp_e3=%d unit=%d", dist_m, time_s, disp_e3, unit);
    if (!g_dummy_ok && g_orig_dist) g_orig_dist(self, dist_m, time_s, disp_e3, unit);
}

static void install_vtable(void)
{
    if (g_vtable_done) return;
    void **vtv = (void **)dlsym(RTLD_DEFAULT, "_ZTV24NavigationStatusCallback");
    void *fn_st = dlsym(RTLD_DEFAULT,
        "_ZN24NavigationStatusCallback24navigationStatusCallbackEi");
    void *fn_tn = dlsym(RTLD_DEFAULT,
        "_ZN24NavigationStatusCallback26navigationNextTurnCallbackERKNSt7__cxx1112basic_stringIcSt11char_traitsIcESaIcEEEiiS7_ii");
    void *fn_ds = dlsym(RTLD_DEFAULT,
        "_ZN24NavigationStatusCallback34navigationNextTurnDistanceCallbackEiii45NavigationNextTurnDistanceEvent_DistanceUnits");
    if (!vtv || !fn_st || !fn_tn || !fn_ds) {
        static int warned;
        if (!warned) {
            warned = 1;
            tbt_log("symbols unavailable vtv=%p st=%p tn=%p ds=%p",
                    (void *)vtv, fn_st, fn_tn, fn_ds);
        }
        return;
    }
    if (vtv[4] != fn_st || vtv[5] != fn_tn || vtv[6] != fn_ds) {
        tbt_log("vtable mismatch [4]=%p [5]=%p [6]=%p",
                vtv[4], vtv[5], vtv[6]);
        return;
    }
    long psize = sysconf(_SC_PAGESIZE);
    if (psize <= 0) psize = 4096;
    uintptr_t mask = ~(uintptr_t)(psize - 1);
    uintptr_t p0 = (uintptr_t)&vtv[4] & mask;
    uintptr_t p1 = ((uintptr_t)&vtv[7] + (uintptr_t)psize - 1) & mask;
    if (mprotect((void *)p0, (size_t)(p1 - p0), PROT_READ | PROT_WRITE) != 0) {
        tbt_log("mprotect failed errno=%d", errno);
        return;
    }
    g_orig_status = (NavStatusCbFn)fn_st;
    g_orig_turn   = (NavTurnCbFn)fn_tn;
    g_orig_dist   = (NavDistCbFn)fn_ds;
    vtv[4] = (void *)nav_status_cb;
    vtv[5] = (void *)nav_turn_cb;
    vtv[6] = (void *)nav_dist_cb;
    (void)mprotect((void *)p0, (size_t)(p1 - p0), PROT_READ);
    g_vtable_done = 1;
    tbt_log("NavigationStatusCallback vtable hooked (vtv=%p)", (void *)vtv);
}

/* Crash-proof dummy INavigationStatusServiceCB: enables the optional service
 * in ServiceDiscoveryResponse so libreceiver starts dispatching nav events. */
static intptr_t dummy_noop(void) { return 0; }
static void *const g_dummy_vtable[32] = {
    (void *)dummy_noop, (void *)dummy_noop, (void *)dummy_noop, (void *)dummy_noop,
    (void *)dummy_noop, (void *)dummy_noop, (void *)dummy_noop, (void *)dummy_noop,
    (void *)dummy_noop, (void *)dummy_noop, (void *)dummy_noop, (void *)dummy_noop,
    (void *)dummy_noop, (void *)dummy_noop, (void *)dummy_noop, (void *)dummy_noop,
    (void *)dummy_noop, (void *)dummy_noop, (void *)dummy_noop, (void *)dummy_noop,
    (void *)dummy_noop, (void *)dummy_noop, (void *)dummy_noop, (void *)dummy_noop,
    (void *)dummy_noop, (void *)dummy_noop, (void *)dummy_noop, (void *)dummy_noop,
    (void *)dummy_noop, (void *)dummy_noop, (void *)dummy_noop, (void *)dummy_noop,
};
typedef struct { void *const *vptr; } DummyNavCb;
static const DummyNavCb g_dummy = { g_dummy_vtable };

static int enable_nav(void *aa_main)
{
    typedef void (*SetNavCbFn)(void *, void *);
    SetNavCbFn fn = (SetNavCbFn)dlsym(RTLD_DEFAULT,
        "_ZN16CAndroidAutoMain37setInstanceINavigationStatusServiceCBEP26INavigationStatusServiceCB");
    if (!fn) {
        static int warned;
        if (!warned) { warned = 1; tbt_log("setInstanceINavigationStatusServiceCB missing"); }
        return -1;
    }
    g_dummy_ok = 1;
    fn(aa_main, (void *)&g_dummy);
    tbt_log("NavigationStatusService enabled on CAndroidAutoMain=%p", aa_main);
    return 0;
}

static void *tbt_thread(void *arg)
{
    (void)arg;
    void **p_aa_main = NULL;
    void *last_aa = NULL;
    int warned = 0;
    for (;;) {
        if (!g_vtable_done) install_vtable();
        if (!p_aa_main) p_aa_main = (void **)dlsym(RTLD_DEFAULT, "_ZN5Timer7mAAMainE");
        if (!p_aa_main) {
            if (!warned) { warned = 1; tbt_log("Timer::mAAMain symbol missing"); }
        } else {
            void *aa = __atomic_load_n(p_aa_main, __ATOMIC_ACQUIRE);
            if (aa && aa != last_aa) {
                if (enable_nav(aa) == 0) last_aa = aa;
            }
        }
        usleep(200000);
    }
    return NULL;
}

__attribute__((constructor)) static void tbt_init(void)
{
    tbt_log("init pid=%d", (int)getpid());
    install_vtable();
    pthread_t th;
    if (pthread_create(&th, NULL, tbt_thread, NULL) == 0) pthread_detach(th);
    else tbt_log("pthread_create failed");
}
