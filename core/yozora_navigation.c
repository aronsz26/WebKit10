#include "yozora_navigation.h"

#include <stdlib.h>
#include <string.h>

struct yozora_navigation {
    uint64_t token;
    yozora_navigation_phase phase;
    yozora_status failure;
    uint32_t redirects;
    uint32_t count;
    uint32_t current;
    uint32_t target;
    int replace;
    char pending_url[YOZORA_URL_CAP];
    yozora_record *entries[YOZORA_NAVIGATION_ENTRIES];
    unsigned char leads_on[YOZORA_NAVIGATION_ENTRIES];
};

yozora_status yozora_navigation_create(yozora_navigation **out) {
    if (!out) return YOZORA_INVALID;
    *out = calloc(1, sizeof **out);
    return *out ? YOZORA_OK : YOZORA_NOMEM;
}

void yozora_navigation_destroy(yozora_navigation *navigation) {
    uint32_t i;
    if (!navigation) return;
    for (i = 0; i < navigation->count; ++i) free(navigation->entries[i]);
    free(navigation);
}

static yozora_status begin(yozora_navigation *navigation, const char *url,
                          int replace, uint32_t target, uint64_t *token) {
    yozora_status status;
    if (token) *token = 0;
    if (!navigation || !token) return YOZORA_INVALID;
    status = yozora_url_text_check(url);
    if (status != YOZORA_OK) return status;
    if (navigation->token == UINT64_MAX) return YOZORA_LIMIT;
    ++navigation->token;
    navigation->phase = YOZORA_NAV_PROVISIONAL;
    navigation->failure = YOZORA_OK;
    navigation->redirects = 0;
    navigation->replace = replace;
    navigation->target = target;
    memmove(navigation->pending_url, url, strlen(url) + 1);
    *token = navigation->token;
    return YOZORA_OK;
}

yozora_status yozora_navigation_begin(yozora_navigation *navigation, const char *url, uint64_t *token) {
    return begin(navigation, url, 0, 0, token);
}

yozora_status yozora_navigation_traverse(yozora_navigation *navigation, int direction, uint64_t *token) {
    uint32_t target;
    if (token) *token = 0;
    if (!navigation || !token || (direction != -1 && direction != 1)) return YOZORA_INVALID;
    if (!navigation->count || (direction == -1 && !navigation->current) ||
        (direction == 1 && navigation->current + 1 >= navigation->count)) return YOZORA_NOT_FOUND;
    target = direction == -1 ? navigation->current - 1 : navigation->current + 1;
    return begin(navigation, navigation->entries[target]->url, 1, target, token);
}

yozora_status yozora_navigation_reload(yozora_navigation *navigation, uint64_t *token) {
    if (token) *token = 0;
    if (!navigation || !token) return YOZORA_INVALID;
    if (!navigation->count) return YOZORA_NOT_FOUND;
    return begin(navigation, navigation->entries[navigation->current]->url, 1, navigation->current, token);
}

yozora_status yozora_navigation_go(yozora_navigation *navigation, int offset, uint64_t *token) {
    int64_t target;
    if (token) *token = 0;
    if (!navigation || !token) return YOZORA_INVALID;
    target = (int64_t)navigation->current + offset;
    if (!navigation->count || target < 0 || target >= navigation->count) return YOZORA_NOT_FOUND;
    return begin(navigation, navigation->entries[target]->url, 1, (uint32_t)target, token);
}

yozora_status yozora_navigation_seed(yozora_navigation *navigation, const char *const *urls, uint32_t count, uint32_t current) {
    uint32_t i;
    if (!navigation || !urls || !count || current >= count) return YOZORA_INVALID;
    if (navigation->count) return YOZORA_STATE;
    /* a list that is too long keeps the part around the current entry */
    if (count > YOZORA_NAVIGATION_ENTRIES) {
        uint32_t skip = current >= YOZORA_NAVIGATION_ENTRIES ? current - YOZORA_NAVIGATION_ENTRIES + 1 : 0;
        urls += skip;
        current -= skip;
        count = YOZORA_NAVIGATION_ENTRIES;
    }
    for (i = 0; i < count; ++i)
        if (yozora_url_text_check(urls[i]) != YOZORA_OK) return YOZORA_INVALID;
    for (i = 0; i < count; ++i) {
        yozora_record *entry = calloc(1, sizeof *entry);
        if (!entry) {
            while (i) free(navigation->entries[--i]);
            return YOZORA_NOMEM;
        }
        memcpy(entry->url, urls[i], strlen(urls[i]) + 1);
        entry->visits = 1;
        navigation->entries[i] = entry;
    }
    navigation->count = count;
    navigation->current = current;
    return YOZORA_OK;
}

uint32_t yozora_navigation_current(const yozora_navigation *navigation) {
    return navigation ? navigation->current : 0;
}

const char *yozora_navigation_entry(const yozora_navigation *navigation, uint32_t index) {
    return navigation && index < navigation->count ? navigation->entries[index]->url : NULL;
}

static yozora_status check_token(const yozora_navigation *navigation, uint64_t token) {
    if (!navigation || !token) return YOZORA_INVALID;
    if (token != navigation->token) return YOZORA_STALE;
    return YOZORA_OK;
}

yozora_status yozora_navigation_redirect(yozora_navigation *navigation, uint64_t token, const char *url) {
    yozora_status status = check_token(navigation, token);
    if (status != YOZORA_OK) return status;
    if (navigation->phase != YOZORA_NAV_PROVISIONAL) return YOZORA_STATE;
    status = yozora_url_text_check(url);
    if (status != YOZORA_OK) return status;
    if (navigation->redirects == YOZORA_NAVIGATION_REDIRECTS) return YOZORA_LIMIT;
    ++navigation->redirects;
    memmove(navigation->pending_url, url, strlen(url) + 1);
    return YOZORA_OK;
}

static void append(yozora_navigation *navigation, yozora_record *entry) {
    uint32_t i;
    if (navigation->count) {
        for (i = navigation->current + 1; i < navigation->count; ++i)
            free(navigation->entries[i]);
        navigation->count = navigation->current + 1;
    }
    if (navigation->count == YOZORA_NAVIGATION_ENTRIES) {
        free(navigation->entries[0]);
        memmove(navigation->entries, navigation->entries + 1,
                (YOZORA_NAVIGATION_ENTRIES - 1) * sizeof navigation->entries[0]);
        memmove(navigation->leads_on, navigation->leads_on + 1, YOZORA_NAVIGATION_ENTRIES - 1);
        --navigation->count;
    }
    navigation->current = navigation->count;
    navigation->leads_on[navigation->count] = 0;
    navigation->entries[navigation->count++] = entry;
}

yozora_status yozora_navigation_push(yozora_navigation *navigation, const char *url, int64_t time_ms) {
    yozora_record *entry;
    yozora_status status;
    if (!navigation || time_ms < 0) return YOZORA_INVALID;
    if (!navigation->count) return YOZORA_STATE;
    status = yozora_url_text_check(url);
    if (status != YOZORA_OK) return status;
    entry = calloc(1, sizeof *entry);
    if (!entry) return YOZORA_NOMEM;
    memcpy(entry->url, url, strlen(url) + 1);
    entry->time_ms = time_ms;
    entry->visits = 1;
    append(navigation, entry);
    /* a load under way to an entry by its place would find another one there, it becomes a new entry */
    navigation->replace = 0;
    return YOZORA_OK;
}

yozora_status yozora_navigation_step(yozora_navigation *navigation, int offset) {
    int64_t target;
    if (!navigation) return YOZORA_INVALID;
    target = (int64_t)navigation->current + offset;
    if (!navigation->count || target < 0 || target >= navigation->count) return YOZORA_NOT_FOUND;
    navigation->current = (uint32_t)target;
    return YOZORA_OK;
}

void yozora_navigation_led_on(yozora_navigation *navigation) {
    if (navigation && navigation->count && navigation->current && !navigation->replace)
        navigation->leads_on[navigation->current - 1] = 1;
}

int yozora_navigation_back_over(const yozora_navigation *navigation, int offset) {
    int64_t target;
    if (!navigation || offset >= 0) return offset;
    target = (int64_t)navigation->current + offset;
    while (target > 0 && target < navigation->count && navigation->leads_on[target]) --target;
    /* nothing else before it, better there than nowhere */
    if (target < 0 || target >= navigation->count || navigation->leads_on[target]) return offset;
    return (int)(target - navigation->current);
}

yozora_status yozora_navigation_rename(yozora_navigation *navigation, const char *url) {
    yozora_status status;
    if (!navigation) return YOZORA_INVALID;
    if (!navigation->count) return YOZORA_STATE;
    status = yozora_url_text_check(url);
    if (status != YOZORA_OK) return status;
    memmove(navigation->entries[navigation->current]->url, url, strlen(url) + 1);
    return YOZORA_OK;
}

yozora_status yozora_navigation_commit(yozora_navigation *navigation, uint64_t token,
                                     const char *url, const char *title, int64_t time_ms) {
    yozora_record *entry;
    yozora_status status = check_token(navigation, token);
    if (status != YOZORA_OK) return status;
    if (navigation->phase != YOZORA_NAV_PROVISIONAL) return YOZORA_STATE;
    if (time_ms < 0) return YOZORA_INVALID;
    status = yozora_url_text_check(url);
    if (status != YOZORA_OK) return status;
    status = yozora_text_check(title, YOZORA_TITLE_CAP, 1);
    if (status != YOZORA_OK) return status;
    entry = calloc(1, sizeof *entry);
    if (!entry) return YOZORA_NOMEM;
    memcpy(entry->url, url, strlen(url) + 1);
    memcpy(entry->title, title, strlen(title) + 1);
    entry->time_ms = time_ms;
    entry->visits = 1;
    if (navigation->replace) {
        free(navigation->entries[navigation->target]);
        navigation->entries[navigation->target] = entry;
        navigation->leads_on[navigation->target] = 0;
        navigation->current = navigation->target;
    } else {
        append(navigation, entry);
    }
    navigation->phase = YOZORA_NAV_COMMITTED;
    navigation->pending_url[0] = '\0';
    return YOZORA_OK;
}

yozora_status yozora_navigation_finish(yozora_navigation *navigation, uint64_t token) {
    yozora_status status = check_token(navigation, token);
    if (status != YOZORA_OK) return status;
    if (navigation->phase != YOZORA_NAV_COMMITTED) return YOZORA_STATE;
    navigation->phase = YOZORA_NAV_FINISHED;
    return YOZORA_OK;
}

static yozora_status terminate(yozora_navigation *navigation, uint64_t token,
                              yozora_navigation_phase phase, yozora_status reason) {
    yozora_status status = check_token(navigation, token);
    if (status != YOZORA_OK) return status;
    if (navigation->phase != YOZORA_NAV_PROVISIONAL && navigation->phase != YOZORA_NAV_COMMITTED)
        return YOZORA_STATE;
    navigation->phase = phase;
    navigation->failure = reason;
    navigation->pending_url[0] = '\0';
    return YOZORA_OK;
}

yozora_status yozora_navigation_fail(yozora_navigation *navigation, uint64_t token, yozora_status reason) {
    if (reason <= YOZORA_OK || reason > YOZORA_SCHEMA) return YOZORA_INVALID;
    return terminate(navigation, token, YOZORA_NAV_FAILED, reason);
}

yozora_status yozora_navigation_cancel(yozora_navigation *navigation, uint64_t token) {
    return terminate(navigation, token, YOZORA_NAV_CANCELLED, YOZORA_OK);
}

yozora_status yozora_navigation_read(const yozora_navigation *navigation, yozora_navigation_snapshot *out) {
    if (!out) return YOZORA_INVALID;
    memset(out, 0, sizeof *out);
    if (!navigation) return YOZORA_INVALID;
    out->token = navigation->token;
    out->phase = navigation->phase;
    out->failure = navigation->failure;
    out->redirects = navigation->redirects;
    out->entry_count = navigation->count;
    out->current_index = navigation->current;
    out->can_go_back = navigation->count && navigation->current > 0;
    out->can_go_forward = navigation->count && navigation->current + 1 < navigation->count;
    memcpy(out->pending_url, navigation->pending_url, sizeof out->pending_url);
    if (navigation->count) out->document = *navigation->entries[navigation->current];
    return YOZORA_OK;
}
