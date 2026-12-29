// Test-only MLS service and listener. Never links the sender's binding.
#include "external_sender.h"
#include <dave/dave.h>
#include <sodium.h>
#include <array>
#include <cassert>
#include <cstring>

using Bytes = std::vector<uint8_t>;
using Service = discord::dave::test::ExternalSender;
static Service service(1, 90);
static DAVESessionHandle session;
static DAVEDecryptorHandle decoder;

static Bytes take(uint8_t *ptr, size_t n) {
    assert(ptr && n);
    Bytes value(ptr, ptr+n);
    daveFree(ptr);
    return value;
}

static Bytes propose(const Bytes& batch) {
    uint8_t *ptr = nullptr;
    size_t n = 0;
    daveSessionProcessProposals(session, batch.data(), batch.size(), &ptr, &n);
    return take(ptr, n);
}

static void commit(const Bytes& bytes) {
    auto result = daveSessionProcessCommit(session, bytes.data(), bytes.size());
    assert(result && !daveCommitResultIsFailed(result) && !daveCommitResultIsIgnored(result));
    daveCommitResultDestroy(result);
    // Replace the decoder to exclude any previous epoch.
    if (decoder) daveDecryptorDestroy(decoder);
    decoder = daveDecryptorCreate();
    auto ratchet = daveSessionGetKeyRatchet(session, "42");
    assert(ratchet);
    daveDecryptorTransitionToKeyRatchet(decoder, ratchet);
    daveKeyRatchetDestroy(ratchet);
}

static size_t output(uint8_t *out, const Bytes& value) {
    assert(!value.empty() && value.size() < 65536);
    memcpy(out, value.data(), value.size());
    return value.size();
}

extern "C" size_t setup(uint8_t *out) {
    assert(sodium_init() >= 0);
    daveSetLogSinkCallback([](DAVELoggingSeverity, const char*, int, const char*) {});
    session = daveSessionCreate(nullptr, nullptr, nullptr, nullptr);
    daveSessionInit(session, 1, 90, "43");
    daveSessionAddRecognizedUser(session, "42");
    auto external = service.GetMarshalledExternalSender();
    daveSessionSetExternalSender(session, external.data(), external.size());
    return output(out, external);
}

extern "C" size_t welcome(uint8_t *out, const uint8_t *package, size_t n) {
    auto parts = service.SplitCommitWelcome(propose(service.ProposeAdd(0, Bytes(package, package+n))));
    commit(parts.first);
    return output(out, parts.second);
}

extern "C" size_t invite(uint8_t *out) {
    auto guest = daveSessionCreate(nullptr, nullptr, nullptr, nullptr);
    daveSessionInit(guest, 1, 90, "44");
    uint8_t *ptr = nullptr;
    size_t n = 0;
    daveSessionGetMarshalledKeyPackage(guest, &ptr, &n);
    auto batch = service.ProposeAdd(1, take(ptr, n));
    daveSessionDestroy(guest);
    daveSessionAddRecognizedUser(session, "44");
    propose(batch);
    return output(out, batch);
}

static Bytes pending;
extern "C" void execute() { commit(pending); }

extern "C" size_t install(uint8_t *out, const uint8_t *data, size_t n) {
    auto parts = service.SplitCommitWelcome(Bytes(data, data+n));
    pending = parts.first;
    return output(out, parts.first);
}

extern "C" int verify(const uint8_t *packet, size_t n, const uint8_t *expected, size_t expectedSize) {
    if (!decoder || n < 33 || n > 1500) return 0;
    std::array<uint8_t, 24> iv{};
    std::array<uint8_t, 32> key{};
    key.fill(73);
    memcpy(iv.data(), packet+n-4, 4);
    Bytes inner(n), opus(n);
    unsigned long long length = 0;
    if (crypto_aead_xchacha20poly1305_ietf_decrypt(inner.data(), &length, nullptr,
        packet+12, n-16, packet, 12, iv.data(), key.data())) return 0;
    size_t written = 0;
    DAVEDecryptorStats before{}, after{};
    daveDecryptorGetStats(decoder, DAVE_MEDIA_TYPE_AUDIO, &before);
    auto status = daveDecryptorDecrypt(decoder, DAVE_MEDIA_TYPE_AUDIO, inner.data(), length,
                                      opus.data(), opus.size(), &written);
    daveDecryptorGetStats(decoder, DAVE_MEDIA_TYPE_AUDIO, &after);
    return status == DAVE_DECRYPTOR_RESULT_CODE_SUCCESS && after.decryptSuccessCount == before.decryptSuccessCount+1 &&
           written == expectedSize && !memcmp(opus.data(), expected, written);
}

extern "C" void finish() {
    daveDecryptorDestroy(decoder);
    daveSessionDestroy(session);
}
