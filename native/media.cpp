// Convert libdave's C handles, callback errors and allocating outputs to
// synchronous, bounded slices. Protocol decisions belong to the Blood caller.
#include <dave/dave.h>
#include <sodium.h>
#include <opus/opus.h>
#include <cstring>
#include <memory>
#include <string>

struct Group {
    DAVESessionHandle session{};
    DAVEEncryptorHandle encoder{};
    std::string self;
    bool failed = false;
    ~Group() {
        if (encoder) daveEncryptorDestroy(encoder);
        if (session) daveSessionDestroy(session);
    }
};

extern "C" {
Group *bd_group(uint64_t channel, uint64_t user, uint32_t ssrc) noexcept try {
    static const bool initialized = [] {
        daveSetLogSinkCallback([](DAVELoggingSeverity, const char*, int, const char*) {});
        return sodium_init() >= 0 && daveMaxSupportedProtocolVersion() >= 1;
    }();
    if (!initialized) return nullptr;
    auto g = std::make_unique<Group>();
    g->self = std::to_string(user);
    g->session = daveSessionCreate(nullptr, nullptr, [](const char*, const char*, void *ptr) {
        static_cast<Group*>(ptr)->failed = true;
    }, g.get());
    g->encoder = daveEncryptorCreate();
    if (!g->session || !g->encoder) return nullptr;
    daveSessionInit(g->session, 1, channel, g->self.c_str());
    daveEncryptorAssignSsrcToCodec(g->encoder, ssrc, DAVE_CODEC_OPUS);
    daveEncryptorSetPassthroughMode(g->encoder, false);
    return g->failed ? nullptr : g.release();
} catch (...) { return nullptr; }

void bd_destroy(Group *g) { delete g; }

bool bd_member(Group *g, uint64_t user, bool add) noexcept try {
    auto id = std::to_string(user);
    if (add) daveSessionAddRecognizedUser(g->session, id.c_str());
    else daveSessionRemoveRecognizedUser(g->session, id.c_str());
    return !g->failed;
} catch (...) { return false; }

bool bd_external(Group *g, const uint8_t *src, size_t size) noexcept try {
    daveSessionSetExternalSender(g->session, src, size);
    return !g->failed;
} catch (...) { return false; }

int bd_package(Group *g, const uint8_t *proposals, size_t size, uint8_t *out, size_t capacity) noexcept try {
    uint8_t *data = nullptr;
    size_t n = 0;
    if (size) daveSessionProcessProposals(g->session, proposals, size, &data, &n);
    else daveSessionGetMarshalledKeyPackage(g->session, &data, &n);
    std::unique_ptr<uint8_t, decltype(&daveFree)> release(data, daveFree);
    if (size && !g->failed && !data && !n) return 0; // Empty proposal queue after revocation.
    if (g->failed || !data || !n || n > capacity || n > INT32_MAX) return -1;
    memcpy(out, data, n);
    return static_cast<int>(n);
} catch (...) { return -1; }

bool bd_apply(Group *g, const uint8_t *src, size_t size, bool welcome) noexcept try {
    if (welcome) {
        auto r = daveSessionProcessWelcome(g->session, src, size);
        if (!r) return false;
        daveWelcomeResultDestroy(r);
        return !g->failed;
    }
    auto r = daveSessionProcessCommit(g->session, src, size);
    if (!r) return false;
    bool ok = !daveCommitResultIsFailed(r) && !daveCommitResultIsIgnored(r);
    daveCommitResultDestroy(r);
    return ok && !g->failed;
} catch (...) { return false; }

bool bd_ready(Group *g) {
    return !g->failed && daveEncryptorHasKeyRatchet(g->encoder) && !daveEncryptorIsPassthroughMode(g->encoder);
}

bool bd_activate(Group *g) noexcept try {
    auto key = daveSessionGetKeyRatchet(g->session, g->self.c_str());
    if (!key) return false;
    std::unique_ptr<std::remove_pointer_t<DAVEKeyRatchetHandle>, decltype(&daveKeyRatchetDestroy)> release(key, daveKeyRatchetDestroy);
    daveEncryptorSetKeyRatchet(g->encoder, key);
    return bd_ready(g);
} catch (...) { return false; }

int bd_encrypt(Group *g, uint32_t ssrc, const uint8_t *src, size_t size, uint8_t *out, size_t cap) noexcept try {
    size_t n = 0;
    if (!bd_ready(g) || !size || daveEncryptorEncrypt(g->encoder, DAVE_MEDIA_TYPE_AUDIO, ssrc,
        src, size, out, cap, &n) != DAVE_ENCRYPTOR_RESULT_CODE_SUCCESS || n <= size || n > cap || n > INT32_MAX) return -1;
    return static_cast<int>(n);
} catch (...) { return -1; }

int bd_seal(const uint8_t *key, size_t k, const uint8_t *nonce, size_t nn,
            const uint8_t *aad, size_t a, const uint8_t *src, size_t size, uint8_t *out, size_t cap) {
    unsigned long long n = 0;
    if (k != crypto_aead_xchacha20poly1305_ietf_KEYBYTES || nn != crypto_aead_xchacha20poly1305_ietf_NPUBBYTES ||
        size > INT32_MAX - 16 || cap < size + 16 || sodium_init() < 0 ||
        crypto_aead_xchacha20poly1305_ietf_encrypt(out, &n, src, size, aad, a, nullptr, nonce, key)) return -1;
    return static_cast<int>(n);
}
}

extern "C" int bd_samples(const uint8_t *data, size_t n) {
    if (!n || n > 1275) return -1;
    // get_nb_samples alone reads only the duration/count fields.
    opus_int16 sizes[48];
    if (opus_packet_parse(data, static_cast<int>(n), nullptr, nullptr, sizes, nullptr) < 1) return -1;
    return opus_packet_get_nb_samples(data, static_cast<int>(n), 48000);
}
