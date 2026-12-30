# Verifying blood-discord

## Offline release checks

Run these from a clean Git checkout on x86_64 Linux with Nix sandboxing on.
The Nix downloads can use public sources. The peer processes run inside
builders that require loopback as their only network interface. Record the
revision, compiler version, test results and packet counts for each release
commit. A local UDP write alone is not a listener check.

```sh
git status --short
git rev-parse HEAD
nix build .#native --no-link --print-out-paths
nix develop -c bash -ec '
  blood -V
  blood check
  blood lint
  export BLOOD_NO_VERDICT_CACHE=1
  blood test
  blood test --release
  blood test --release --asan
  blood test --release --ubsan
  blood test --release --guard
  blood build example.main --release -o "$TMPDIR/offline"
  "$TMPDIR/offline"
  blood build example.send.main --release -o "$TMPDIR/sender"
  ruff check tests examples
  ruff format --check tests examples
  nixfmt --check flake.nix nix/*.nix
'
nix develop -c scripts/consumer
nix flake check -L
nix build .#soak --no-link -L
```

The flake runs the short suite twice. The `probe` check uses the production
binding. The `bindings` check rebuilds the C and C++ bridge with GCC AddressSanitizer
and UndefinedBehaviorSanitizer. It links the sanitizer runtime first and
loads it ahead of the test redirect in the child process. This covers the
bridge code. Third-party library internals are outside the instrumentation.

To force a repeat of an already built suite, use the commands below. These
builds produce empty success markers. Review the logs for packet counts
and timing.

```sh
nix build .#checks.x86_64-linux.probe --no-link --rebuild -L
nix build .#checks.x86_64-linux.bindings --no-link --rebuild -L
nix build .#soak --no-link --rebuild -L
```

* The unit tests use synthetic dispatches, explicit timestamps and test
  clocks. They cover rate limits, invalid sessions, permission precedence,
  capacity, leave confirmation, stale membership, terminal errors,
  malformed packets, missing keys, transitions, sequence wrap and queue
  bounds. Blood's sanitizer modes only instrument the objects it builds.
* The consumer test uses the committed examples, the documented API helper
  and a bare Git clone. It installs by revision, verifies the commit and
  content hash, fetches into a second cache, moves the remote away and
  builds offline. It runs the offline example, checks that the sender
  refuses an implicit launch and verifies the loader links and lockfile.
  It then removes the FFI, Clock, Net and Random grants one at a time.
  Each incomplete configuration must fail with the corresponding diagnostic.
* The probe checks HTTPS and WSS certificate trust and hostname independently,
  connected UDP, monotonic time, HTTP 401 and 429, split zlib traffic,
  an unanswered heartbeat and session resume. Test-only DNS and port
  redirection preserve Host, TLS name and SNI. Keep those hooks and roots
  out of deployment environments.
* A separate Python Gateway and voice server use an upstream MLS external
  sender, a separate libdave session, a decoder replaced at each epoch,
  and a libsodium receiver. No sender binding is linked into the receiver.
  The fixture authenticates and byte-compares the Opus, checks sequence,
  timestamps, SSRC, nonce uniqueness, pacing and bounded queuing. It rejects
  any join for the denied and full channels. It checks a 4015 resume, withholds
  a voice ACK while sending a stale one, and requires a second checked resume.
  During rekey it authenticates five packets with the old decoder. Then it
  fragments the execute message, queues one more packet, destroys the old
  decoder and verifies that only the new decoder receives that packet.
  It also tries to provoke a write during a partial control message before
  removal, then moves the bot following an explicit rejoin. The regular run
  verifies 205 packets plus 105 from the example, including its five silence
  packets.
* The optional five-minute soak verifies 15,000 packets with the same
  handshake and rekey. It measures the continuous sections separately
  from the intentional hold for the transition and reconnect. Each
  interval must be below 200 ms. Each long section may drift by at most
  500 ms late or 80 ms early. Control messages, listener assertions and
  the final write count still apply.

## Opt-in live acceptance

**Separate authorization is required.** The offline checks do not contact
Discord. A local listener cannot establish production interoperability or
what someone heard over a real connection. Keep live results separate from
offline evidence; record any skipped cases as outstanding.

1. Obtain the owner's approval, a test bot, a private test guild and a
   consenting listener. Use bot credentials only. Give the bot View
   Channel, Connect and Speak in two regular voice channels. Check the
   permission overwrites. Do not use a user token.
2. Start a clean development shell without test certificate or redirection
   settings. Join the first channel as the listener. Turn the volume down.
   Build the finite diagnostic, then enter the two numeric IDs when prompted.

```sh
nix develop
blood build example.send.main --release -o sender
python3 examples/diagnostic.py >frames.bin
(
  set +x
  ulimit -c 0
  read -rp 'Guild ID: ' guild
  read -rp 'Channel ID: ' channel
  read -rsp 'Bare bot token: ' bot_token
  printf '\n'
  printf '%s' "$bot_token" | ./sender --send "$guild" "$channel" frames.bin
)
```

3. Check the bot identity, its self-deafened membership, the local count
   of 105 writes and confirmed departure. Ask the listener to confirm the
   short left/right diagnostic. Record local and remote results separately.
4. Using a longer controlled stream and a client with explicit retry
   controls, repeat with guest arrival and departure, a channel switch,
   an interruption and checked resume. Verify no stale audio after the
   switch and no automatic rejoin after a move, kick or leave. Test denied
   and full channels and a missing listener.
5. End the session, revoke temporary access, and rotate the bot token if
   it may have been exposed. Record date, revision, platform, test cases
   and observations. Omit credentials, keys, payloads and private IDs.
