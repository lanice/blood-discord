# discord for Blood

A bot voice sender for regular Discord guild voice channels. Supply encoded
20 ms Opus packets. The library discovers channels, manages one voice
connection, negotiates DAVE v1, encrypts and paces RTP, and reports completed
UDP writes. Your application owns audio production, credentials, UI and the
decision to retry.

**v0.1.0 candidate, unpublished.** Tested offline on x86_64 Linux with
Blood 0.0.26. The project owner still needs to choose a license and a
repository. There is no release tag yet. Live Discord delivery has not been
tested. See [release gates](docs/release.md).

## Try it offline

Use Git and Nix with flakes on x86_64 Linux. From a clean checkout run

```sh
nix build .#native --no-link
nix develop -c blood run example.main
nix develop -c scripts/consumer
nix flake check -L
```

The first command builds the native binding. The second checks an Opus
silence packet and a monotonic clock without a token or connection.
The third installs the current commit through a temporary Git remote into a
separate project. It removes the remote before compiling and running offline.
The last command requires an isolated Nix sandbox with only loopback. Its
independent listener authenticates and compares the actual packets sent by
the library and [example sender](examples/send.blood). Run the optional
five-minute version with `nix build .#soak --no-link -L`.

The first build needs public dependencies and the pinned compiler release.
No installed Blood or globally configured native libraries are required.
The development shell supplies the compiler, Clang, link path, runtime
search path, Git, Python, libopus and the binding. The standalone package is
[discord/](discord/package.blood). Programs live in [examples/](examples/).

## Install from Git

Blood 0.0.26 distributes third-party packages by Git revision or tag. Its
`blood guide packages` describes the Git workflow. There is no central
registry to publish to. You can install **this checkout** before a public
repository exists. Run these in the library's development shell with a
checkout path suitable for a file URL.

```sh
nix develop
library=$PWD
revision=$(git rev-parse HEAD)
project=$(mktemp -d)
cd "$project"
cp "$library"/examples/{offline,send}.blood .
cat >package.blood <<'BLOOD'
Package {
    name: "external"
    toolchain: "0.0.26"
    entry: "example.main"
    caps: [.Stdio, .Env, .Fs, .Clock, .Net, .Random]
}
BLOOD
blood pkg add "file://$library" --rev "$revision" --name discord \
  --path discord --caps Clock,Net,Random --allow-ffi
blood pkg lock
blood pkg fetch --offline
blood check
blood build example.main --release -o offline
./offline
blood build example.send.main --release -o sender
```

In a project other developers will fetch, use its approved HTTPS Git URL
instead of a machine-local file URL. Set `DISCORD_REPO` and `REVISION` to
the URL and full commit you verified, then run the following in the
consuming package.

```sh
blood pkg add "$DISCORD_REPO" --rev "$REVISION" --name discord \
  --path discord --caps Clock,Net,Random --allow-ffi
blood pkg lock
blood pkg fetch
```

Commit both `package.blood` and `package.lock`. The direct dependency needs
`.Clock`, `.Net`, `.Random` and `allow_ffi: true`. No callback grants,
transitive capabilities or additional Blood dependencies are needed.
The sample executable uses Stdio, Env and Fs to read arguments, a file
and stdin. Keep those privileges in the executable.

### Native link requirements

Blood fetches the package source. It does **not** install its native
libraries. Use the **same Git revision** for the binding. From your
application directory, `nix develop "$library" -c blood build example.send.main --release -o sender`
uses the library's pinned development environment.

For an existing Linux toolchain, supply `libdiscord_io.so` to the C linker
and loader. The package's FFI manifest permits only `bd_*` and adds
`-ldiscord_io`. Its dependencies include standalone libdave, MLS++,
WebSocket-enabled libcurl with asynchronous DNS and OpenSSL 3, zlib,
libsodium and libopus. There is no D++ dependency. Building from source
requires C11 with GNU extensions, C++17 and CMake. Follow
[nix/native.nix](nix/native.nix) and [nix/dave.nix](nix/dave.nix) for exact
flags and pins. The tested environment is the Nix development shell.
[Dependency versions and notices](THIRD_PARTY.md) include the native
runtime and upstream licensing information.

## Send a short diagnostic

The complete [finite sender](examples/send.blood) handles events, waits
for keys, refills up to 60 ms, adds five trailing silence packets and
waits for confirmed departure. It requires an explicit `--send` switch,
numeric guild and channel IDs, a packet file and the bare bot token on
stdin. It exits on interruption, failure or a stalled stream. It never
looks for credentials. [Live acceptance](docs/verification.md#opt-in-live-acceptance)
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
   Call `client.send(packet)` while space is available. Only `.Queued`
   accepts a copy. `.Written` confirms a complete local encrypted datagram.
   A remote listener must confirm sound.
5. Handle `.Failed` and `.Interrupted` before rendering more audio. To
   leave gracefully call `client.leave()` and keep driving events while
   `client.is_leaving()`. Close consumes the client even on an error path.

See [the API contract](docs/api.md) for event fields, failure recovery and
a short example. [Protocol and security notes](docs/protocol.md) explain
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

[Verification](docs/verification.md) · [Changelog](CHANGELOG.md) ·
[Maintainer log](RESUME.md)
