# Work log

- Initial inspection on sencha. Blood 0.0.26 guides and pinned sources reviewed. Existing consumer baseline passed stereo, cached low-level check, installed rehearsal and 18 voice tests. No live network testing authorized.
- First increment. Minimal Opus duration API, separate example, independent Nix pin and Git smoke test. Local check, lint and one test passed. First shell run found missing libopus runpath, now set explicitly. Next run the clean consumer test and finish checking the native dependency builds.

- Git snapshot 09b2440 locked, fetched offline, built and ran in an unrelated directory. Missing FFI or Clock refused. Independent libdave 1.3.0 + MLS++ 1cc50a1 and curl 8.22.0 OpenSSL 3.5.8 built. `nix build .#checks.x86_64-linux.probe` passed four release tests including both certificate failures, WSS echo, HTTPS response, UDP, timer and DAVE without keys. Next implement directory and Gateway.
- Directory increment. Four release tests pass, including ordered channel overwrites, capacity, administrator and Move Members, membership changes, stale cache removal and event overflow. Native Git consumer repeated successfully at 6ca7ab1. Next integrate bot login, heartbeat and reconnect.
- Bot increment. Nine sandbox release tests passed including a real HTTPS 429 delay, split zlib-stream dispatch, identification, missed ACK, resume with session and sequence. Clocked tests cover expiry and 4007/4009. Next implement DAVE epochs, RTP and call lifecycle.
- Media increment. Eight release unit tests passed. Queue stores at most six plaintext Opus packets, with per-write DAVE and transport protection. The counter belongs to the client and advances even on send errors. Next exercise the full protocol with an upstream MLS test peer.
