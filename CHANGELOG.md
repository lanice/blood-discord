# Changelog

## 0.1.0 — Unreleased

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
