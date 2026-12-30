# blood-discord

Send audio to a Discord voice channel from a [Blood](https://github.com/anomalyco/blood) bot.
Your application supplies 20 ms Opus packets and drives the event loop.

- Discover voice channels and check permissions and capacity before joining.
- Negotiate DAVE encryption and send authenticated RTP packets at 20 ms intervals.
- Track queued audio, local writes and interruptions so your player can decide when to resume.
- Trace connection setup with [`step_traced()`](docs/api.md#ownership-and-progress) without logging credentials or packet contents.

## Install

From a Blood 0.0.27 project on x86_64 Linux:

```sh
blood pkg add github:lanice/blood-discord@v0.2.1 \
  --path discord --caps Clock,Net,Random --allow-ffi
blood pkg lock
```

The package links against `libdiscord_io`. Follow the [native setup guide](docs/guide.md#native-link-requirements) to build the matching library.

## Send a short clip

This helper joins a selected channel, waits for encryption and keeps up to 60 ms of
audio queued. Pass raw Opus packets ending with five [silence packets](docs/api.md#packet-contract).
Provide `discord.Native` at the entry point alongside the host's Clock, Random and Net.

```blood
namespace demo

pub fn clip(token: [u8], target: discord.Destination, packets: Vec<Vec<u8>>)
    -> bool needs { discord.Io } {
    if packets.is_empty() { return false }
    let .Ok(client) = try discord.Client.open(token) else { return false }
    defer discord.Client.close(move client)
    let requested = false
    let ready = false
    let queued: u64 = 0
    let written: u64 = 0
    let end = discord.now_ms() + 30000
    while discord.now_ms() < end {
        client.step()
        while client.next_event() is .Some(event) {
            match event {
                .ChannelChanged(ch) if !requested && ch.target == target => {
                    requested = true
                    client.join(target, 1)
                }
                .Voice { request: 1, transport, encrypted } => ready = transport && encrypted
                .Written { request: 1, .. } => written += 1
                .ServerMute { muted: true, .. } | .Interrupted | .Failed { .. } => { return false }
                _ => {}
            }
        }
        if written == packets.len() { return true }
        while ready && queued < packets.len() && client.buffered_ms() < 60 {
            if client.send(packets[queued]) != .Queued { return false }
            queued += 1
        }
        std.sys.Clock.sleep(std.time.millis(2))
    }
    false
}
```

The helper times out after 30 seconds. A `true` result means the local socket accepted
every packet, not that a listener heard the clip. The [complete sender](examples/send.blood)
shows how to read a bot token from stdin, append silence and wait for a confirmed leave.

## Requirements and limits

- The bot needs **View Channel**, **Connect** and **Speak**. A listener must be present for DAVE key exchange.
- Each client sends to one regular server voice channel at a time. No stage channels, chat, audio capture or encoding.
- Call `client.step()` every 1–5 ms during playback. The client does not run a background thread for you.
- For continuous playback, handle [`ServerMute`](docs/api.md#events-and-recovery) by pausing your producer and continuing to poll. The short clip above stops instead.
- **v0.2.1:** [Isolated voice tests](docs/verification.md) passed. A user reported that it works well on Discord in SirenSynth. The full live checklist has not been recorded for this version.

## Documentation

[Offline example](examples/offline.blood) · [Client API](docs/api.md) · [Packet format](docs/api.md#packet-contract) · [Troubleshooting](docs/guide.md#compatibility-and-troubleshooting) · [Protocol](docs/protocol.md)

[Changelog](CHANGELOG.md) · [MIT license](LICENSE) · [Third-party notices](THIRD_PARTY.md)
