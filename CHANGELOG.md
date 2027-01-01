# Changelog

## 0.2.5

* Build and test with Blood 0.0.30. No API or behavior changes.

## 0.2.4

* Build and test with Blood 0.0.29. No API or behavior changes.
* Declare the native library with Blood's new per-target `links`.

## 0.2.3

* Build and test with Blood 0.0.28. No API or behavior changes.

## 0.2.2

* Fix the native build with newer nixpkgs, which fetches libopus from Git. The
  license notices are now copied from both source archives and directories.
* Update nixpkgs: curl 8.24.0, OpenSSL 3.5.10, zlib 1.4 and a newer libsodium.
* No API or behavior changes.

## 0.2.1

* Build and test with Blood 0.0.27. No API or behavior changes.

## 0.2.0

* A server mute now suspends sending without ending the voice session, even
  when joining an already-muted channel. Queued audio is discarded. Keep
  polling while muted so a moderator can unmute the bot in place.
* **API change:** exhaustive `Event` matches must handle `ServerMute { request,
  muted }`. Wait for unmute and fresh voice readiness before sending again.
  Self-mute and suppression still report `Failure.Muted`.

## 0.1.1 — 2026-12-29

* Honor non-default WebSocket ports in `VOICE_SERVER_UPDATE`. Previously,
  joining failed with `Failure.Protocol` when Discord assigned such an endpoint.
* Add `Client.step_traced()` for opt-in, typed voice diagnostics without logging
  private data. Existing `Client.step()` callers need no changes.

## 0.1.0 — 2026-12-29

Initial `discord` package for Blood 0.0.26 on x86_64 Linux. Each bot client
supports one shard and one active regular guild voice channel. Send only;
applications supply encoded Opus.

* Discover channels, check permissions and capacity, switch channels and
  handle interruptions with bounded Gateway recovery and explicit voice resume.
* Send paced 20 ms Opus packets with DAVE v1 and authenticated RTP. The
  queue holds at most six packets. Write events confirm local UDP writes.
* Build the native binding with Nix or an existing Linux toolchain. Try the
  offline example or opt-in diagnostic sender. Verification includes a Git
  consumer, isolated listener, sanitizer checks and a five-minute soak.

The isolated soak authenticated 15,000 packets. Playback was reported to
work in SirenSynth, but [live Discord testing](docs/verification.md#testing-with-discord)
remains incomplete for this version.
