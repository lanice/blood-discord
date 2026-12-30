# blood-discord

Send audio to a Discord voice channel from a [Blood](https://github.com/anomalyco/blood) bot. You supply 20 ms Opus packets and drive the event loop. `discord` handles channel discovery, DAVE encryption and packet timing.

Each client can send to one regular server voice channel at a time. It doesn’t receive audio or handle chat.

## Install

From your application directory on x86_64 Linux, use the Nix shell for Blood 0.0.26 and the matching native library:

```sh
nix develop github:lanice/blood-discord/v0.1.1
blood pkg add https://github.com/lanice/blood-discord.git --tag v0.1.1 \
  --name discord --path discord --caps Clock,Net,Random --allow-ffi
blood pkg lock
```

[Building without Nix](docs/guide.md#building-without-nix) · [Client API and example](docs/api.md#example) · [Voice sender](examples/send.blood)

## Try it without a bot token

From a clone of this repository:

```sh
nix develop -c blood run example.main
```

The [offline example](examples/offline.blood) checks the native clock and validates an Opus packet without contacting Discord.

**v0.1.1:** [Isolated voice tests](docs/verification.md) passed. Live Discord testing is incomplete.

[Troubleshooting](docs/guide.md#compatibility-and-troubleshooting) · [Protocol](docs/protocol.md) · [Changelog](CHANGELOG.md) · [MIT license](LICENSE) · [Third-party notices](THIRD_PARTY.md)
