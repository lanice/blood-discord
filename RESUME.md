# Candidate work log

Updated 2026-12-29 on sencha, x86_64 Linux. Blood 0.0.26. All credentials
used in tests are synthetic. This checkout is unpublished and untagged.

## Milestones

* 09b2440–6ca7ab1 established Git consumption, OpenSSL-backed HTTPS/WSS,
  UDP, clocks and independent libdave. The first link missed a runtime
  search path. The pinned shell now supplies it.
* 4436bab–1d75bc9 added typed discovery, permission and capacity tracking,
  bounded Gateway recovery, checked voice resume, DAVE and paced media.
* 84924c8–c1aa813 added an independent authenticated listener, the finite
  example and hardening. The first installed soak exposed premature loss
  of DAVE readiness. Keep the current sender ratchet until execute. A
  fragmented control message exposed an extra write. Require both control
  streams to drain first. Hide static MLS++ symbols to avoid duplicate
  destruction when another implementation is loaded.
* b617472–c5ba20b documented installation and release, extended isolation,
  checked two consecutive resumes, verified queued Opus across a rekey
  with a fresh decoder, and added native sanitizer and grant checks.

## Evidence

See [verification commands](docs/verification.md) and [pins](THIRD_PARTY.md).

* Clean clone, `nix build`, `blood check`, `blood lint`, 22 tests in dev,
  release, ASan, UBSan and guard modes, and both release examples passed.
  `nix develop -c scripts/consumer` passed a bare Git install and offline
  rebuild. Removing any one of FFI, Clock, Net or Random was rejected.
* `nix flake check -L` passed both production and native ASan/UBSan probes.
  Each passed 26 tests plus a 205-packet listener run and 105 packets from
  the example. The instrumented harness links ASan before the redirect
  and excludes the preload from the compiler to resolve loader failures.
* `nix build .#soak --no-link -L` passed 15,000 authenticated packets with
  rekey and recovery at 1a13592. Longest steady interval was 27.1 ms.
  The downstream desktop also passed its own 15,000-packet rehearsal.
  A disposable downstream project switched to Git with both lockfiles
  pinned and passed its installed rehearsal without a workspace snapshot.

## Next action

Verify every new release commit from a clean clone, including the separate
Git consumer and both sandbox builds. No known offline failure is open.
The owner still needs to choose the license, repository and project URL,
and approve a private live test. No live acceptance or publication was
attempted. Follow the [release checklist](docs/release.md) after approval.
