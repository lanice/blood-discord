# Client API

Run `blood map --sig 'discord.*'` in the development shell for the
compiler's view. The API is polled and single-owner. Each client has one
login, one selected channel and at most one pending replacement.

## Example

This helper sends a short, already encoded clip. Supply a finite sequence
including five final silence packets. Provide `discord.Native` alongside
the host's Clock, Random and Net at the executable boundary. The helper
stops on faults and counts complete writes. For file parsing, explicit
departure, error reporting and longer streams see [send.blood](../examples/send.blood).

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
                .Voice { request: 1, encrypted, .. } => ready = encrypted
                .Written { request: 1, .. } => written += 1
                .Interrupted | .Failed { .. } => { return false }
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

## Ownership and progress

* `Client.open(token)` copies 1–512 printable non-space ASCII bytes. Pass the
  bare bot token without the Bot prefix or a newline. It fails with Token
  for invalid input. The caller owns and should wipe its input. The first
  step starts REST discovery. Opening alone cannot authenticate.
* `client.step()` advances discovery, the two WebSockets, heartbeat timers,
  UDP discovery, MLS and at most one scheduled write. Call every 1–5 ms
  while transmitting. Continue driving the connection while idle. Budget
  time for local cryptography, native calls and resolver cleanup. Use a
  dedicated owner outside a real-time audio callback. No background task
  can send without the caller advancing the client.
* `client.step_traced()` advances the same state as `step()` and additionally
  needs `discord.VoiceTrace`. Provide a layer implementing `fn mark(stage: discord.VoiceStage)`
  to observe voice routing, WebSocket, UDP and DAVE progress. Markers are
  synchronous; keep the handler short. They contain only fixed categories,
  numeric close codes and opcodes, never identifiers, addresses or payloads.
  They are diagnostic, not readiness signals. Use `next_event()` for policy.
* `client.next_event()` pops an optional typed event in order. Drain until
  empty after each step. Backpressure is fail-closed at 8,192 events. An
  overflow replaces the queue with one account failure.
* `client.join(target, request)` queues an explicit selection. Construct
  `Destination { guild: GuildId { value: ... }, channel: ChannelId { value: ... } }`
  from snowflakes or reuse `ch.target`. Use a new nonzero request number
  for each selection and resume. Zero is reserved for terminal account
  failures. Supplying zero stops the client. A new selection cancels the
  previous one. Ignore already queued events for older requests.
* `client.leave()` cancels any pending join, closes the voice socket and
  discards queued media immediately. Continue driving while
  `client.is_leaving()` is true. A successful switch waits for the matching
  null voice-state echo. Also drain terminal errors after the flag clears.
  Leave keeps the account connection open.
* `discord.Client.close(move client)` consumes the linear value, cancels
  local work, attempts a final leave when connected and releases handles.
  It does not wait for remote acknowledgement. Install it with `defer`
  as soon as open succeeds. It is required even after a terminal failure.
* `discord.now_ms()` returns monotonic time for local deadlines.

## Events and recovery

| Event | Meaning and caller action |
| --- | --- |
| SignedIn { user, name } | Bot identity is verified. Wait for channel events. |
| Guild { id, name } / GuildRemoved(id) | Insert or refresh a guild. Removing a guild also invalidates its channels. |
| ChannelChanged(ch) / ChannelRemoved(id) | Upsert or remove by channel ID. Channel includes target, name, allowed and full. Preflight is checked again at join. |
| Interrupted | Suspend the producer. Unwritten packets are discarded. The Gateway is attempting bounded recovery. |
| Restored | The account connection recovered. Wait for fresh voice readiness. A fresh Identify also invalidates old selection and directory state. |
| Voice { request, transport, encrypted } | Only both flags true on the selected request allow sending. Either can change after initial setup. |
| Written { request, sequence, timestamp } | A complete protected datagram reached the local UDP socket. No remote acknowledgement is implied. |
| Failed { request, reason } | Request zero terminates this client. Other failures apply to the matching voice operation. |

`client.resume(target, request)` is a caller-selected WebSocket recovery
attempt. Wait for an online account. Use the same destination and a new
request number. The library checks current membership and permissions and
requires a retained voice link. Resume never sends a join command. A call
that has moved or ended needs an explicit user choice. Limit retries in the
application. Leave when abandoning the selection.

| Failure | Suggested handling |
| --- | --- |
| Token | Correct the bot credential. Avoid printing it. |
| Network / Certificate | Check reachability or CA configuration. Reopen only after an account failure is resolved. |
| RateLimited / Sharding | Stop retrying. Wait for rate limits or use a sharded implementation. |
| Protocol / Overflow / LeaveTimeout | Stop the affected session, check version and poll cadence, then reconnect explicitly. |
| Missing / Denied / Full / Muted | Refresh the choice after fixing access, occupancy or mute state. |
| Moved / Removed | Clear the choice. Require explicit rejoin. |
| Encryption | Stop producing media. Check DAVE support and key exchange before a fresh selection. |
| Transport | Consider a bounded checked resume while still present. A new voice session requires a new join. |

## Packet contract

`discord.valid_duration(packet)` asks libopus to parse the framing and
verify exactly 960 samples at the 48 kHz RTP rate. `client.send(packet)`
accepts one such raw Opus packet of 1–1,275 bytes. No Ogg wrapper, RTP
header or length prefix belongs in this call. Encoding and channel count
belong to the application. The demo file uses a two-byte big-endian
length followed by that many Opus bytes, repeated 1–3,000 times. The
sender appends five 20 ms silence packets (`f8 ff fe`) before leaving.

| Enqueue | Consequence |
| --- | --- |
| Queued | A copy is in the sole media queue. The input can be reused immediately. |
| Full | Six packets are waiting. Retain the next packet and retry after a write. |
| NotReady | Hold the producer until the current request has encryption. |
| InvalidPacket | Check packet framing, length and duration. |

`client.buffered_ms()` reports 0 through 120 ms of queued audio in 20 ms
units. Three packets (60 ms) are a practical refill target. Account loss,
leave, replacement, key loss or a failed write can discard queued packets.
Reconcile your own playback timeline using the events. A queued packet
never counts as delivered.
