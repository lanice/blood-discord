# Protocol and security notes

Checked against the upstream references on 2026-12-29. This is an offline-tested
bot sender for small, single-shard deployments. It has no receiving path. A
successful local write is the strongest delivery evidence available to the
sender.

## Trust boundary

Blood 0.0.28 warns that its native TLS and crypto are unaudited. The
[release README](https://github.com/anomalyco/blood/blob/v0.0.28/README.md)
and [optional AWS-LC package](https://github.com/anomalyco/blood/tree/v0.0.28/pkg/tls/awslc),
which replaced Blood's OpenSSL package, were reviewed. That shim supports peer
verification and `X509_VERIFY_PARAM_set1_host` with caller-supplied roots, but
only TLS 1.3. This client uses libcurl's multi and WebSocket APIs with
**OpenSSL 3** for both HTTPS and WSS.
No Discord connection uses Blood's TLS or cryptographic implementations.

* [network.c](../native/network.c) requires OpenSSL 3 and asynchronous DNS.
  The pinned curl 8.24.0 build enables WSS explicitly. Check the backend with
  `"$(nix build .#curl.bin --no-link --print-out-paths)"/bin/curl -V`.
  TLS 1.2 is the floor. [Peer verification](https://curl.se/libcurl/c/CURLOPT_SSL_VERIFYPEER.html)
  is 1 and [hostname verification](https://curl.se/libcurl/c/CURLOPT_SSL_VERIFYHOST.html)
  is 2. Each URL supplies the actual DNS name for SNI and verification.
  Proxies, redirects and plaintext schemes are disabled. A trusted process
  environment may set `SSL_CERT_FILE` to a PEM CA bundle. Otherwise curl uses
  its configured trust. Protect the environment, trust store and dynamic loader.
* The sandbox serves a trusted matching certificate, a trusted certificate
  for another name, and an untrusted matching certificate. The latter two
  must both produce verification failures for each of HTTPS and WSS.
  Temporary keys, roots and DNS redirection exist only in test derivations.
* REST authorization and Gateway Identify/Resume use the bare bot credential.
  Only the fixed API and validated Discord Gateway subdomains receive it.
  Voice Identify/Resume use the separate token from an authenticated
  [VOICE_SERVER_UPDATE](https://docs.discord.com/developers/topics/voice-connections#retrieving-voice-server-information).
  Only a hostname and optional decimal port (1–65535) are accepted. The
  client uses WSS on the advertised port, defaulting to 443 when omitted.
  Voice hosts and UDP addresses are supplied by Discord. The host check
  prevents URL syntax injection, it is not an independent IP allowlist.
* The library exposes fixed failures, drops curl error text and does not
  log messages, tokens or keys. It suppresses the process-wide libdave log
  sink on first use. It redacts the current bot and voice token if reflected
  in printable names. Treat all names as untrusted display text. Avoid
  logging raw inputs, crash dumps and native traces. Wiping owned token and
  key buffers cannot wipe every temporary in JSON, curl, OpenSSL, MLS,
  the allocator, the caller or process memory.
* The FFI grant trusts native shared objects. Blood capabilities do not
  sandbox C code. The native layer reads its trust environment, can open
  sockets, uses system randomness and holds cryptographic state. It supports
  one synchronous owner per handle. The only callbacks are private to C/C++.
  Curl global initialization and the libdave log sink are process-wide.

## Bot session

The client requests [Get Gateway Bot](https://docs.discord.com/developers/events/gateway#get-gateway-bot)
over REST v10. It rejects additional shards and an exhausted session-start
budget. A [429](https://docs.discord.com/developers/topics/rate-limits)
delays discovery by the JSON retry_after in seconds. Three retries are allowed
and delays above one minute are surfaced to the application. Identifies are
at least five seconds apart, decrement the reported start budget and stop
on exhaustion. At most 120 outbound Gateway commands fit a rolling minute.
The caller must coordinate multiple clients using the same token.

[Gateway v10](https://docs.discord.com/developers/events/gateway) uses JSON
and zlib-stream. The inflater lives for the connection and waits for the
sync-flush suffix across WebSocket boundaries. Empty or malformed payloads
fail closed. HTTP bodies are capped at 64 KiB. A single assembled WebSocket
payload must fit 4 MiB and the expanded dispatch must be smaller than 4 MiB.
The first heartbeat has random jitter. Server requests are answered
immediately. A missed ACK, a disconnected socket or a reconnect request
suspends media. Resume retains the session, last dispatch sequence and
validated resume URL. Replayed sequence numbers are ignored.
[Close codes](https://docs.discord.com/developers/topics/opcodes-and-status-codes)
4007 and 4009 invalidate the session. Invalid Session waits one to five
seconds and honors the resumable flag. The five reconnect delays are 0.5,
1, 2, 4 and 8 seconds. A stable online minute resets that budget. Fresh
READY discards the prior directory, pending selection and call.

Intents are GUILDS and GUILD_VOICE_STATES (129). The [Gateway intent rules](https://docs.discord.com/developers/events/gateway#gateway-intents)
cover current-user member updates. [Guild, role, channel, member and voice
state dispatches](https://docs.discord.com/developers/events/gateway-events)
feed a regular voice channel directory. The [permission calculation](https://docs.discord.com/developers/topics/permissions)
applies base roles, administrator, everyone overwrite, aggregate role
overwrites, then the bot's overwrite. View Channel, Connect and Speak are
required. Capacity excludes the bot. Move Members bypasses the user limit.
This is a local preflight. Discord remains authoritative and a join may
still time out.

## Voice and encrypted media

[Voice connections v8](https://docs.discord.com/developers/topics/voice-connections)
use a self-deafened Gateway voice-state update, the bot's own voice session
and a fresh server endpoint and token. A switch waits for the previous
channel's null acknowledgement. It retries leave up to three total sends
at three-second intervals. The initial leave yields 100 ms for socket
teardown. A Gateway resume makes the outstanding leave due again. A new
voice session drops the old endpoint, keys, socket and queue.

The v8 heartbeat includes the last numbered message as seq_ack, initially
-1. JSON carries seq, binary messages prefix a big-endian uint16 sequence
and single-byte opcode. Voice server crash 4015 permits an explicit Resume.
Resume retains the UDP socket, RTP state, DAVE group and transport key, then
requires opcode 9. Removal or termination 4014/4022 forbids a resume.
A checked retry never issues a new Gateway join.

UDP discovery uses the echoed SSRC and the observed IPv4 address and port.
Three probes are allowed. Speaking is sent before RTP. Only the mandatory
`aead_xchacha20_poly1305_rtpsize` transport mode is selected. AES-GCM is
outside this version. A 32-byte transport key and DAVE v1 are required.

[The DAVE protocol](https://daveprotocol.com/) and [libdave C API](https://github.com/discord/libdave/blob/b5463c443df74db75a713c775b09a847621e6d62/cpp/includes/dave/dave.h)
define group operations. [dave.blood](../discord/dave.blood) tracks recognized
users (11/13), prepares epochs (24), installs the external sender (25), sends
a key package (26), processes proposals (27/28), and applies commits or
welcomes (29/30). Transition zero executes immediately. For a numbered
transition, readiness (23) leaves the prior sender ratchet in place until
execute (22). A five-second transition timeout, mismatched transition,
passthrough, missing key or downgrade stops transmission. Invalid commit or
welcome recovery (31) is capped at two resets per link. A sole participant
can wait indefinitely for the first key.

[media.cpp](../native/media.cpp) owns the DAVE handles, uses its C API for
Opus frames and delegates transport encryption to
[libsodium](https://doc.libsodium.org/secret-key_cryptography/aead/chacha20-poly1305/xchacha20-poly1305_construction).
The production path never decrypts. [libopus](https://opus-codec.org/docs/opus_api-1.6/group__opus__decoder.html)
parses packet structure and duration. The caller owns encoding and audio
content. Structural validation cannot guarantee a successful decode.

[media.blood](../discord/media.blood) queues plaintext Opus for at most six
packets. Control frames drain first. A partial message or exhausted frame
budget prevents sending. Each due packet is DAVE-encrypted and then sealed
with the 12-byte RTP header as associated data. The four-byte big-endian
counter is zero-padded to a 24-byte nonce and appended unpadded after the
ciphertext and tag. It advances across links and failed writes for this
client. Exhaustion fails closed. As required by the protocol, a new session
relies on the server providing fresh transport keys. The RTP payload type
is 120. Sequence and 48 kHz timestamp advance by one and 960 respectively
after a complete UDP write. Deadlines use a monotonic clock, absorb ordinary
jitter and reset after missed slots. No polling call emits a catch-up burst.

## Binding contract

The only FFI symbols allowed to the package are `bd_*`. A Transfer owns one
libcurl easy handle on one multi handle, the copied authorization line and
an optional zlib stream. Its read result is one plus the byte count so an
empty close frame differs from “would block”. A partial WebSocket write
ends the connection. Fragment flags follow [curl_ws_recv](https://curl.se/libcurl/c/curl_ws_recv.html).
The group object owns one libdave session and encryptor. The binding catches
native exceptions, frees result handles and checks each output length.
Blood owns all input and output slices. No native callback retains a slice
or calls Blood. Raw handles stay private to [native.blood](../discord/native.blood).

The [HTTP User Agent](https://docs.discord.com/developers/reference#user-agent)
in [wire.blood](../discord/wire.blood) identifies the project by its GitHub
URL, package name and version. The URL is metadata, not a connection target.
