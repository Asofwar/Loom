#include <CoreFoundation/CoreFoundation.h>
#include <Block.h>
#include <dispatch/dispatch.h>
#include <execinfo.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdlib.h>
#include <string.h>

#define DEPTH 24
#define INTERPOSE(new, old) __attribute__((used, section("__DATA,__interpose"))) static struct { const void *a, *b; } pair_##old = { (const void *)new, (const void *)old };

typedef void (*reporter)(const char *kind, void *const *frames, int count, void *entry);
static _Atomic(reporter) report;
static atomic_int seen;
__attribute__((visibility("default"))) void queue_probe_report(reporter r) { atomic_store(&report, r); }
__attribute__((visibility("default"))) int queue_probe_seen(void) { return atomic_load(&seen); }

struct note { void *frames[DEPTH]; int count; void *entry; const char *kind; };
struct layout { void *isa; int flags, reserved; void *invoke; };

static struct note *note(const char *kind, void *entry) {
    struct note *n = calloc(1, sizeof *n);
    n->count = backtrace(n->frames, DEPTH);
    n->kind = kind;
    n->entry = entry;
    atomic_fetch_add(&seen, 1);
    return n;
}
static void done(struct note *n) {
    reporter r = atomic_load(&report);
    if (r && pthread_main_np()) r(n->kind, n->frames, n->count, n->entry);
    free(n);
}
static dispatch_block_t wrap(const char *kind, dispatch_block_t body) {
    struct note *n = note(kind, ((struct layout *)body)->invoke);
    dispatch_block_t copy = Block_copy(body);
    return Block_copy(^{ copy(); Block_release(copy); done(n); });
}
struct call { dispatch_function_t work; void *context; struct note *n; };
static void run(void *p) {
    struct call c = *(struct call *)p;
    free(p);
    c.work(c.context);
    done(c.n);
}
static void *pack(const char *kind, void *context, dispatch_function_t work) {
    struct call *c = malloc(sizeof *c);
    c->work = work; c->context = context; c->n = note(kind, (void *)work);
    return c;
}
#define MAINQ(q) ((void *)(q) == (void *)dispatch_get_main_queue())

static void my_async(dispatch_queue_t q, dispatch_block_t b) {
    if (!MAINQ(q)) return dispatch_async(q, b);
    dispatch_block_t w = wrap("dispatch_async", b);
    dispatch_async(q, w);
    Block_release(w);
}
static void my_async_f(dispatch_queue_t q, void *c, dispatch_function_t f) {
    if (!MAINQ(q)) return dispatch_async_f(q, c, f);
    dispatch_async_f(q, pack("dispatch_async_f", c, f), run);
}
static void my_after(dispatch_time_t t, dispatch_queue_t q, dispatch_block_t b) {
    if (!MAINQ(q)) return dispatch_after(t, q, b);
    dispatch_block_t w = wrap("dispatch_after", b);
    dispatch_after(t, q, w);
    Block_release(w);
}
static void my_after_f(dispatch_time_t t, dispatch_queue_t q, void *c, dispatch_function_t f) {
    if (!MAINQ(q)) return dispatch_after_f(t, q, c, f);
    dispatch_after_f(t, q, pack("dispatch_after_f", c, f), run);
}
static void my_notify(dispatch_group_t g, dispatch_queue_t q, dispatch_block_t b) {
    if (!MAINQ(q)) return dispatch_group_notify(g, q, b);
    dispatch_block_t w = wrap("dispatch_group_notify", b);
    dispatch_group_notify(g, q, w);
    Block_release(w);
}
static void my_perform(CFRunLoopRef l, CFTypeRef m, dispatch_block_t b) {
    if (l != CFRunLoopGetMain()) return CFRunLoopPerformBlock(l, m, b);
    dispatch_block_t w = wrap("CFRunLoopPerformBlock", b);
    CFRunLoopPerformBlock(l, m, w);
    Block_release(w);
}
INTERPOSE(my_async, dispatch_async)
INTERPOSE(my_async_f, dispatch_async_f)
INTERPOSE(my_after, dispatch_after)
INTERPOSE(my_after_f, dispatch_after_f)
INTERPOSE(my_notify, dispatch_group_notify)
INTERPOSE(my_perform, CFRunLoopPerformBlock)
