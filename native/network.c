// Narrow libcurl multi/WebSocket and zlib bindings. A single Blood owner
// advances each transfer. No callback enters Blood or retains a Blood slice.
#include <curl/curl.h>
#include <limits.h>
#include <stdbool.h>
#include <pthread.h>
#include <stdlib.h>
#include <string.h>
#include <zlib.h>

static pthread_once_t once = PTHREAD_ONCE_INIT;
static CURLcode init_status;
static void initialize(void) { init_status = curl_global_init(CURL_GLOBAL_DEFAULT); }

typedef struct {
    CURLM *multi;
    CURL *easy;
    struct curl_slist *headers;
    unsigned char body[65536];
    size_t used;
    z_stream inflater;
} Transfer;

void bd_drop(Transfer *t) {
    if (!t) return;
    if (t->multi && t->easy) curl_multi_remove_handle(t->multi, t->easy);
    if (t->easy) curl_easy_cleanup(t->easy);
    if (t->multi) curl_multi_cleanup(t->multi);
    if (t->headers) {
        explicit_bzero(t->headers->data, strlen(t->headers->data));
        curl_slist_free_all(t->headers);
    }
    if (t->inflater.state) inflateEnd(&t->inflater);
    explicit_bzero(t, sizeof(*t));
    free(t);
}

static size_t collect(char *data, size_t size, size_t count, void *ctx) {
    Transfer *t = ctx;
    if (size != 1 || count > sizeof(t->body) - t->used) return 0;
    memcpy(t->body + t->used, data, count);
    t->used += count;
    return count;
}

#define SET(k,v) do { if (curl_easy_setopt(t->easy, CURLOPT_##k, v)) goto fail; } while (0)
Transfer *bd_start(const char *url, size_t len, const char *header, size_t hlen,
                   const char *agent, size_t alen, bool ws) {
    char name[1024], line[1024], user_agent[512];
    if (!alen || alen >= sizeof(user_agent) || memchr(agent, 0, alen) ||
        memchr(agent, '\r', alen) || memchr(agent, '\n', alen)) return NULL;
    memcpy(user_agent, agent, alen);
    user_agent[alen] = 0;
    if (len >= sizeof(name) || hlen >= sizeof(line) || len < 8 ||
        memchr(url, 0, len) || memcmp(url, ws ? "wss://" : "https://", ws ? 6 : 8)) return NULL;
    memcpy(name, url, len);
    name[len] = 0;
    if (pthread_once(&once, initialize) || init_status) return NULL;
    const curl_version_info_data *info = curl_version_info(CURLVERSION_NOW);
    if (!info->ssl_version || strncmp(info->ssl_version, "OpenSSL/3.", 10) ||
        !(info->features & CURL_VERSION_ASYNCHDNS)) return NULL;
    Transfer *t = calloc(1, sizeof(*t));
    if (!t) return NULL;
    t->easy = curl_easy_init();
    t->multi = curl_multi_init();
    if (!t->easy || !t->multi) goto fail;
    SET(URL, name);
    SET(PROTOCOLS_STR, ws ? "wss" : "https");
    SET(HTTP_VERSION, CURL_HTTP_VERSION_1_1);
    SET(SSL_VERIFYPEER, 1L);
    SET(SSL_VERIFYHOST, 2L);
    SET(SSLVERSION, CURL_SSLVERSION_TLSv1_2);
    const char *bundle = getenv("SSL_CERT_FILE");
    if (bundle && *bundle) SET(CAINFO, bundle);
    SET(FOLLOWLOCATION, 0L);
    SET(PROXY, "");
    SET(NOSIGNAL, 1L);
    SET(TIMEOUT_MS, 12000L);
    SET(USERAGENT, user_agent);
    SET(WRITEFUNCTION, collect);
    SET(WRITEDATA, t);
    if (ws) SET(CONNECT_ONLY, 2L);
    if (hlen) {
        if (ws || memchr(header, 0, hlen) || memchr(header, '\r', hlen) || memchr(header, '\n', hlen)) goto fail;
        memcpy(line, header, hlen);
        line[hlen] = 0;
        t->headers = curl_slist_append(NULL, line);
        explicit_bzero(line, sizeof(line));
        if (!t->headers) goto fail;
        SET(HTTPHEADER, t->headers);
    }
    if (curl_multi_add_handle(t->multi, t->easy)) goto fail;
    return t;
fail:
    bd_drop(t);
    return NULL;
}

// Zero while pending, HTTP status on completion, fixed errors otherwise.
int bd_progress(Transfer *t, unsigned char *dst, size_t cap, unsigned *length) {
    int running, pending;
    if (curl_multi_perform(t->multi, &running)) return -1;
    if (running) return 0;
    CURLMsg *msg = curl_multi_info_read(t->multi, &pending);
    if (!msg || msg->msg != CURLMSG_DONE) return -1;
    if (msg->data.result == CURLE_PEER_FAILED_VERIFICATION) return -2;
    if (msg->data.result != CURLE_OK || cap < t->used) return -1;
    long status = 0;
    if (curl_easy_getinfo(t->easy, CURLINFO_RESPONSE_CODE, &status)) return -1;
    if (t->used) memcpy(dst, t->body, t->used);
    *length = t->used;
    return status ? (int)status : -1;
}

int bd_read(Transfer *t, unsigned char *dst, size_t cap, unsigned *flags) {
    const struct curl_ws_frame *frame;
    size_t n = 0;
    CURLcode rc = curl_ws_recv(t->easy, dst, cap, &n, &frame);
    if (rc == CURLE_AGAIN) return 0;
    if (rc != CURLE_OK || !frame || n > INT_MAX) return -1;
    *flags = frame->flags | (frame->bytesleft ? CURLWS_CONT : 0);
    return (int)n + 1; // Empty close frames must be observable.
}

// A partial control message poisons the stream. The caller must close it.
bool bd_write(Transfer *t, const unsigned char *data, size_t n, bool binary) {
    size_t sent = 0;
    return curl_ws_send(t->easy, data, n, &sent, 0, binary ? CURLWS_BINARY : CURLWS_TEXT) == CURLE_OK && sent == n;
}

int bd_inflate(Transfer *t, const unsigned char *src, size_t n, unsigned char *dst, size_t cap) {
    z_stream *z = &t->inflater;
    if (!n || n > UINT_MAX || cap > INT_MAX || (!z->state && inflateInit(z) != Z_OK)) return -1;
    z->next_in = (Bytef *)src;
    z->avail_in = n;
    z->next_out = dst;
    z->avail_out = cap;
    int ok = inflate(z, Z_SYNC_FLUSH);
    z->next_in = z->next_out = NULL;
    if (ok != Z_OK || z->avail_in || !z->avail_out) return -1;
    return (int)(cap - z->avail_out);
}
