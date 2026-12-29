// Test process only. Preserve the real TLS hostname, HTTP Host and SNI.
#define _GNU_SOURCE
#include <dlfcn.h>
#include <netdb.h>
#include <netinet/in.h>
#include <string.h>

int getaddrinfo(const char *host, const char *service, const struct addrinfo *hints, struct addrinfo **result) {
    typeof(&getaddrinfo) real = dlsym(RTLD_NEXT, "getaddrinfo");
    if (host && (!strcmp(host,"discord.com") || !strcmp(host,"gateway.discord.gg") ||
                 !strcmp(host,"voice.discord.media"))) host = "127.0.0.1";
    return real(host, service, hints, result);
}

int connect(int fd, const struct sockaddr *address, socklen_t size) {
    typeof(&connect) real = dlsym(RTLD_NEXT, "connect");
    if (address && address->sa_family == AF_INET && size == sizeof(struct sockaddr_in)) {
        struct sockaddr_in local = *(const struct sockaddr_in *)address;
        if (local.sin_port == htons(443) && local.sin_addr.s_addr == htonl(INADDR_LOOPBACK)) {
            local.sin_port = htons(30443);
            return real(fd, (struct sockaddr *)&local, size);
        }
    }
    return real(fd, address, size);
}
