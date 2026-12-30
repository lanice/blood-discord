# Third-party dependencies

The [MIT license](LICENSE) covers blood-discord, not its dependencies.
The x86_64 Linux build pins sources in [flake.lock](flake.lock),
[nix/dave.nix](nix/dave.nix) and [nix/native.nix](nix/native.nix).
The Nix binding installs the project license and the notices below:

```sh
out=$(nix build .#native --no-link --print-out-paths)
cat "$out"/share/licenses/discord-io/*.txt
```

| Component | Pin | License | Use |
| --- | --- | --- | --- |
| [libdave](https://github.com/discord/libdave/tree/b5463c443df74db75a713c775b09a847621e6d62/cpp) | v1.3.0/cpp | MIT, Discord | DAVE C API and the independent test peer's external sender |
| [WebRTC](licenses/WebRTC.txt) | As included by libdave | BSD-3-Clause, The WebRTC project authors | [LEB128 routines](https://github.com/discord/libdave/blob/b5463c443df74db75a713c775b09a847621e6d62/cpp/src/utils/leb128.cpp) |
| [MLS++](https://github.com/cisco/mlspp/tree/1cc50a124a3bc4e143a787ec934280dc70c1034d) | 1cc50a124a3bc4e143a787ec934280dc70c1034d | BSD-2-Clause, Cisco Systems | MLS implementation linked privately into libdave |
| [JSON for Modern C++](https://github.com/nlohmann/json/tree/v3.12.0) | 3.12.0 | MIT | Header dependency for MLS++ |
| [OpenSSL](https://github.com/openssl/openssl/tree/openssl-3.5.8) | 3.5.8 | Apache-2.0 | TLS and upstream MLS/DAVE primitives |
| [curl](https://github.com/curl/curl/tree/curl-8_22_0) | 8.22.0 | curl | HTTP, WebSockets, verified TLS via OpenSSL |
| [zlib](https://github.com/madler/zlib/tree/v1.3.2) | 1.3.2 | Zlib | Streaming Gateway inflate |
| [libsodium](https://github.com/jedisct1/libsodium/tree/2c61b499e7cea2d873a9afee220c946601f78beb) | 1.0.22-unstable-2026-08-13 | ISC | Authenticated RTP encryption |
| [Opus](https://github.com/xiph/opus/tree/v1.6.1) | 1.6.1 | BSD-3-Clause and included notices | Packet parser and duration, diagnostic encoder in the example only |

[JSON for Modern C++ notices](https://github.com/nlohmann/json/tree/v3.12.0#license)
include the UTF-8 decoder (© 2008–2009 Björn Hoehrmann, MIT), Grisu2
(© 2009 Florian Loitsch, MIT), Hedley (Evan Nemerson, CC0-1.0) and the
pre-C++14 Abseil fallback (Apache-2.0, not used in this C++17 build).

The native output also links the normal GNU/Linux runtimes, glibc 2.44
(LGPL-2.1-or-later and bundled notices) and GCC 16.2 libgcc/libstdc++
(GPL-3.0-or-later with the GCC runtime library exception).
[Blood 0.0.26](https://github.com/anomalyco/blood/tree/v0.0.26) is MIT.
The compiler distribution includes LICENSE, UNICODE-LICENSE.txt and
THIRD-PARTY-NOTICES.md under `$(nix build .#blood --no-link --print-out-paths)/lib/blood`.
Python, websockets, the OpenSSL command line, Git, CMake, Nix, LLVM and the
test listener are development or verification tools.

The Git package distributes source and build recipes, not dependency binaries.
Preserve the applicable licenses and notices in non-Nix builds too. Before
redistributing binaries, review the full runtime closure, including any
bundled system libraries and their source distribution requirements.
