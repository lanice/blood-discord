# Using Discord voice

## Install from Git

Run these commands in your Blood 0.0.29 application, not in this workspace:

```sh
blood pkg add github:lanice/blood-discord@v0.2.4 \
  --path discord --caps Clock,Net,Random --allow-ffi
blood pkg lock
blood pkg fetch
blood check
```

`--path discord` selects the [library](../discord/package.blood) rather than the
workspace. The package and namespace are both `discord`. To pin a specific
commit instead, replace `v0.2.4` after the `@` with the full commit SHA.
Commit `package.blood` and `package.lock` together. See `blood guide packages`.

Your application's `caps` must cover `.Clock`, `.Net` and `.Random`.
Grant these and `allow_ffi: true` to the direct dependency. No callback
or transitive grants are needed. The [example application](../examples/package.blood)
also uses `.Stdio`, `.Env` and `.Fs` for its own input and output.
The FFI grant trusts native code; see the [trust boundary](protocol.md#trust-boundary).

### Native link requirements

Blood fetches source, **not** the native binding. The manifest permits
`bd_*` and links `-ldiscord_io`. Build the binding from the **same Git
revision** as the locked package. For v0.2.4, enter the pinned Nix shell
from your application directory and build your own entry point:

```sh
nix develop github:lanice/blood-discord/v0.2.4
blood build app.main --release -o app
```

For a local revision, use `nix develop /absolute/path/to/blood-discord`
with that revision checked out. The shell supplies Blood, Clang, the native
binding and both link-time and runtime search paths.

### Building without Nix

The following is a manual Linux build, not a separately supported platform.
Install Blood 0.0.29, Clang 16+, GNU C11 and C++17 compilers, and development
headers and libraries for:

* standalone libdave 1.3.0 (`dave/dave.h`, `libdave.so`), not D++;
* libcurl with HTTPS, WSS, AsynchDNS and OpenSSL 3 (check `curl -V` for
  the matching build), plus a trusted CA bundle;
* zlib, libsodium and libopus.

If building libdave, use CMake 3.20+, OpenSSL 3, nlohmann/json and the
[exact MLS++ revision and flags](../nix/dave.nix). Build static, position-independent
MLS++ with `MLS_CXX_NAMESPACE=mlspp` and `DISABLE_GREASE=ON`. Build libdave
from `cpp/` with `BUILD_SHARED_LIBS=ON`, `PERSISTENT_KEYS=OFF` and
`CMAKE_SHARED_LINKER_FLAGS=-Wl,--exclude-libs,ALL` to keep MLS++ symbols
private. See [versions and licenses](../THIRD_PARTY.md).

With those dependencies on the compiler and loader paths, run this from
the repository root. The temporary directory holds the binding and examples:

```sh
out=$(mktemp -d)
cc -O2 -fPIC -std=gnu11 -pthread -c native/network.c -o "$out/network.o"
c++ -O2 -fPIC -std=c++17 -shared -pthread -Wl,-z,defs \
  native/media.cpp "$out/network.o" -ldave -lcurl -lz -lsodium -lopus \
  -o "$out/libdiscord_io.so"
export LIBRARY_PATH="$out${LIBRARY_PATH:+:$LIBRARY_PATH}"
export LD_LIBRARY_PATH="$out${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
blood build example.main --release -o "$out/offline"
"$out/offline"
blood build example.send.main --release -o "$out/sender"
```

For deployment, install the matching library and its dependencies in trusted
loader paths instead of relying on the temporary directory.

## Send a short diagnostic

The complete [finite sender](../examples/send.blood) handles events, waits
for keys, refills up to 60 ms, adds five trailing silence packets and
waits for confirmed departure. It requires an explicit `--send` switch,
numeric guild and channel IDs, a packet file and the bare bot token on
stdin. It exits on interruption, failure or a stalled stream. It never
looks for credentials. [Live testing](verification.md#testing-with-discord)
has the opt-in commands and instructions for a consenting listener.

Use a bot installed in the intended guild. Grant **View Channel**, **Connect**
and **Speak** on the regular voice channel. Privileged intents and chat
permissions are unnecessary. Have a listener join first. An empty room may
have no DAVE sender key.

An application owns one linear `discord.Client`. Provide `discord.Native`
at the executable boundary. Helpers can declare `needs { discord.Io }`.
The main loop follows this sequence.

1. Open with the bare token and immediately arrange `defer discord.Client.close(move client)`.
2. Call `client.step()` every 1–5 ms during playback. Drain `client.next_event()`
   until empty on each pass.
3. Pick a `.ChannelChanged(ch)` and call `client.join(ch.target, 1)`.
   Use a fresh nonzero request number for each join or resume.
4. Wait for `.Voice { request: 1, transport: true, encrypted: true }`.
   Pause on `ServerMute { muted: true, .. }` without leaving. Keep polling and
   wait for unmute and fresh readiness. Call `client.send(packet)` while space is available. Only `.Queued`
   accepts a copy. `.Written` confirms a complete local encrypted datagram.
   A remote listener must confirm sound.
5. Handle `.Failed` and `.Interrupted` before rendering more audio. To
   leave gracefully call `client.leave()` and keep driving events while
   `client.is_leaving()`. Close consumes the client even on an error path.

See [the API contract](api.md) for event fields, failure recovery and
a short example. [Protocol and security notes](protocol.md) explain
the trust store, memory ownership, encryption and retry bounds.

## Compatibility and troubleshooting

* One bot, one shard and one active call per client. IPv4 UDP, Gateway v10,
  voice v8, DAVE v1 and XChaCha20-Poly1305 rtpsize only. No stage channels,
  chat, user accounts, receiving, mixing or codec implementation.
* **Missing library or unsupported protocol** — use the matching development
  shell. Check `ldd ./sender` and `nix build .#native`. Many curl builds
  disable WebSockets.
* **Certificate** — check the system clock, trusted CA bundle and hostname.
  Set `SSL_CERT_FILE` only to a trusted production bundle. Never disable
  either verification check.
* **Denied, Full or Missing** — check the selected guild, channel type,
  bot roles, channel overwrites and voice capacity.
* **No encrypted readiness** — check outbound UDP, a connected listener
  and DAVE support. Leave and join explicitly after resolving a removal.
* **No sound after Written** — confirm the source packet contents, bot
  mute state, listener volume and actual remote reception. Monitor the
  caller's poll cadence and queued duration.
