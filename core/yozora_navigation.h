#ifndef YOZORA_NAVIGATION_H
#define YOZORA_NAVIGATION_H

#include "yozora_types.h"

#ifdef __cplusplus
extern "C" {
#endif

#define YOZORA_NAVIGATION_ENTRIES 32
#define YOZORA_NAVIGATION_REDIRECTS 20

typedef struct yozora_navigation yozora_navigation;

typedef enum {
    YOZORA_NAV_IDLE,
    YOZORA_NAV_PROVISIONAL,
    YOZORA_NAV_COMMITTED,
    YOZORA_NAV_FINISHED,
    YOZORA_NAV_FAILED,
    YOZORA_NAV_CANCELLED
} yozora_navigation_phase;

typedef struct {
    uint64_t token;
    yozora_navigation_phase phase;
    yozora_status failure;
    uint32_t redirects;
    uint32_t entry_count;
    uint32_t current_index;
    int can_go_back;
    int can_go_forward;
    char pending_url[YOZORA_URL_CAP];
    yozora_record document;
} yozora_navigation_snapshot;

/* one owner thread serializes all calls, including core callbacks */
yozora_status yozora_navigation_create(yozora_navigation **out);
void yozora_navigation_destroy(yozora_navigation *navigation);
/* a successful begin invalidates the previous token; the caller cancels its core load */
yozora_status yozora_navigation_begin(yozora_navigation *navigation, const char *url, uint64_t *token);
yozora_status yozora_navigation_traverse(yozora_navigation *navigation, int direction, uint64_t *token);
yozora_status yozora_navigation_reload(yozora_navigation *navigation, uint64_t *token);
yozora_status yozora_navigation_redirect(yozora_navigation *navigation, uint64_t token, const char *url);
/* only an core document commit changes the back/forward list */
yozora_status yozora_navigation_commit(yozora_navigation *navigation, uint64_t token,
                                     const char *url, const char *title, int64_t time_ms);
yozora_status yozora_navigation_finish(yozora_navigation *navigation, uint64_t token);
yozora_status yozora_navigation_fail(yozora_navigation *navigation, uint64_t token, yozora_status reason);
yozora_status yozora_navigation_cancel(yozora_navigation *navigation, uint64_t token);
/* fills the empty list of a new core with the addresses a tab was saved with, nothing is loaded */
yozora_status yozora_navigation_seed(yozora_navigation *navigation, const char *const *urls, uint32_t count, uint32_t current);
/* begins the load of the entry that many places away, 0 is the current one */
yozora_status yozora_navigation_go(yozora_navigation *navigation, int offset, uint64_t *token);
/* a page that adds an entry without a load (history.pushState, a link to a place on the page), the way forward ends */
yozora_status yozora_navigation_push(yozora_navigation *navigation, const char *url, int64_t time_ms);
/* the page went to another entry of its own without a load */
yozora_status yozora_navigation_step(yozora_navigation *navigation, int offset);
/* the document just committed was opened by the page before it, without a touch: that page only leads on */
void yozora_navigation_led_on(yozora_navigation *navigation);
/* a way back that ends on such a page goes on to the one before it, or the page would send the person forward again */
int yozora_navigation_back_over(const yozora_navigation *navigation, int offset);
/* the page changed the address of the entry it stands on */
yozora_status yozora_navigation_rename(yozora_navigation *navigation, const char *url);
/* the address of an entry, NULL outside the list */
uint32_t yozora_navigation_current(const yozora_navigation *navigation);
const char *yozora_navigation_entry(const yozora_navigation *navigation, uint32_t index);
yozora_status yozora_navigation_read(const yozora_navigation *navigation, yozora_navigation_snapshot *out);

#ifdef __cplusplus
}
#endif
#endif
