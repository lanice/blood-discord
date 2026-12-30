"""A separate Voice v8 server, MLS service and authenticated UDP receiver."""

import asyncio
import ctypes as ct
import json
import os
import socket
import ssl
import struct
import sys
import time
from itertools import pairwise
from pathlib import Path

from websockets.asyncio.server import serve
from websockets.exceptions import ConnectionClosed

lib = ct.CDLL(os.environ["RECEIVER"])
for function in (lib.execute, lib.finish):
    function.argtypes = ()
    function.restype = None
lib.verify.argtypes = (ct.c_char_p, ct.c_size_t, ct.c_char_p, ct.c_size_t)
example = "--example" in sys.argv
rotate_at = int(os.environ["ROTATE"])
total = int(os.environ["PACKETS"])
silence = bytes.fromhex("f8fffe")
expected = []
if example:
    raw = Path("frames.bin").read_bytes()
    while raw:
        size = int.from_bytes(raw[:2], "big")
        expected.append(raw[2 : 2 + size])
        raw = raw[2 + size :]
    assert len(expected) == 100
    expected.extend([silence] * 5)
else:
    expected = [silence] * total
for name in ("setup", "welcome", "invite", "install"):
    fn = getattr(lib, name)
    fn.restype = ct.c_size_t
    fn.argtypes = [ct.c_char_p] + (
        [ct.c_char_p, ct.c_size_t] if name in ("welcome", "install") else []
    )


def message(fn, *args):
    out = ct.create_string_buffer(65536)
    n = fn(out, *args)
    assert 0 < n < len(out)
    return out.raw[:n]


MODE = "aead_xchacha20_poly1305_rtpsize"


class Service(asyncio.DatagramProtocol):
    def __init__(self):
        self.seq = 0
        self.received = []
        self.speaking = False
        self.resumes = 0
        self.dropped_at = None
        self.joins = 0
        self.failed = False
        self.phase = 0
        self.left = False

    def connection_made(self, transport):
        self.udp = transport

    def datagram_received(self, data, addr):
        try:
            if data == struct.pack("!HHI66x", 1, 70, 98):
                self.port = addr[1]
                self.udp.sendto(
                    struct.pack("!HHI64sH", 2, 70, 98, b"127.0.0.1", addr[1]), addr
                )
                return
            payload = expected[len(self.received)]
            assert self.speaking and self.phase in (1, 2)
            assert lib.verify(data, len(data), payload, len(payload)) == 1
            header, seq, stamp, source = struct.unpack_from("!HHII", data)
            assert header == 0x8078 and source == 98
            self.received.append((time.monotonic(), seq, stamp, data[-4:]))
            if not example and len(self.received) == rotate_at:
                asyncio.create_task(self.rotate())
            if not example and len(self.received) == total:
                asyncio.create_task(self.remove())
        except Exception:
            self.failed = True
            raise

    async def remove(self):
        # No media may leave behind a partially read control message. Wait
        # until the first fragment has reached the peer before offering work.
        async def fragment():
            yield '{"op":21,"d":'
            await asyncio.sleep(0.08)
            await self.dispatch("GUILD_UPDATE", id="10", name="blocked")
            await asyncio.sleep(0.15)
            await self.state(None)
            await asyncio.sleep(0.05)
            yield '{"transition_id":42,"protocol_version":0}}'

        try:
            await self.voice.send(fragment())
        except ConnectionClosed:
            pass

    async def rotate(self):
        await self.voice.send(json.dumps({"op": 11, "d": {"user_ids": ["44"]}}))
        await self.voice.send(struct.pack("!HB", 3, 27) + message(lib.invite))

    async def dispatch(self, kind, **data):
        self.seq += 1
        await self.gateway.send(
            json.dumps({"op": 0, "t": kind, "s": self.seq, "d": data})
        )

    async def state(self, room):
        await self.dispatch(
            "VOICE_STATE_UPDATE",
            user_id="42",
            guild_id="10",
            channel_id=room,
            session_id="voice",
        )

    async def account(self, ws):
        self.gateway = ws
        await ws.send('{"op":10,"d":{"heartbeat_interval":700}}')
        async for frame in ws:
            msg = json.loads(frame)
            data = msg["d"]
            if msg["op"] == 2:
                assert data["token"] == "media-canary" and data["intents"] == 129
                await self.dispatch(
                    "READY",
                    user={"id": "42", "username": "Bot", "bot": True},
                    session_id="a",
                    resume_gateway_url="wss://gateway.discord.gg",
                )
                await self.dispatch(
                    "GUILD_CREATE",
                    id="10",
                    name="room",
                    roles=[{"id": "10", "permissions": "3146752"}],
                    members=[{"user": {"id": "42"}, "roles": []}],
                    channels=[
                        {"id": "90", "name": "talk", "type": 2},
                        {
                            "id": "91",
                            "name": "denied",
                            "type": 2,
                            "permission_overwrites": [
                                {"id": "42", "type": 1, "deny": "2097152", "allow": "0"}
                            ],
                        },
                        {"id": "92", "name": "full", "type": 2, "user_limit": 1},
                    ],
                    voice_states=[{"user_id": "99", "channel_id": "92"}],
                )
            elif msg["op"] == 1:
                await ws.send('{"op":11}')
            elif msg["op"] == 4 and data["channel_id"] is None:
                assert not self.left and len(self.received) == len(expected)
                self.left = True
                await self.state(None)
            else:
                assert (
                    msg["op"] == 4 and data["channel_id"] == "90" and data["self_deaf"]
                )
                self.joins += 1
                if self.joins == 2:
                    assert not example and len(self.received) == total
                    await self.state("91")
                    continue
                assert self.joins == 1
                await self.state("90")
                await self.dispatch(
                    "VOICE_SERVER_UPDATE",
                    guild_id="10",
                    token="voice-canary",
                    endpoint="voice.discord.media:30443",
                )

    async def call(self, ws):
        # The fixture also redirects port 443 here. Verify the client kept
        # the advertised port rather than silently falling back to 443.
        assert ws.request.headers["Host"] == "voice.discord.media:30443"
        self.voice = ws
        await ws.send('{"op":8,"d":{"heartbeat_interval":400}}')
        async for frame in ws:
            if isinstance(frame, bytes):
                if frame[0] == 26:
                    await asyncio.sleep(0.15)
                    assert not self.received
                    await ws.send(json.dumps({"op": 11, "d": {"user_ids": ["43"]}}))
                    await ws.send(struct.pack("!HB", 1, 25) + message(lib.setup))
                    welcome = message(lib.welcome, frame[1:], len(frame) - 1)
                    self.phase = 1
                    await ws.send(struct.pack("!HBH", 2, 30, 0) + welcome)
                else:
                    assert frame[0] == 28
                    commit = message(lib.install, frame[1:], len(frame) - 1)
                    await ws.send(struct.pack("!HBH", 4, 29, 7) + commit)
                continue
            msg = json.loads(frame)
            op, data = msg["op"], msg["d"]
            if op in (0, 7):
                assert data["session_id"] == "voice" and data["token"] == "voice-canary"
            if op == 0:
                assert (
                    data["user_id"] == "42" and data["max_dave_protocol_version"] == 1
                )
                await ws.send(
                    json.dumps(
                        {
                            "op": 2,
                            "d": {
                                "ssrc": 98,
                                "ip": "127.0.0.1",
                                "port": 30444,
                                "modes": [MODE],
                            },
                        }
                    )
                )
            elif op == 1:
                assert data["data"] == {
                    "address": "127.0.0.1",
                    "port": self.port,
                    "mode": MODE,
                }
                await ws.send(
                    json.dumps(
                        {
                            "op": 4,
                            "d": {
                                "mode": MODE,
                                "secret_key": [73] * 32,
                                "dave_protocol_version": 1,
                            },
                        }
                    )
                )
            elif op == 5:
                self.speaking = data["speaking"] == 1 and data["ssrc"] == 98
                if self.resumes == 2:
                    self.phase = 2
                    await self.dispatch("GUILD_UPDATE", id="10", name="rotated")
            elif op == 23:
                assert data["transition_id"] == 7
                await self.dispatch("GUILD_UPDATE", id="10", name="transition")
                async with asyncio.timeout(1):
                    while len(self.received) < rotate_at + 5:
                        await asyncio.sleep(0.002)
                self.phase = 0

                async def execute(transition):
                    # Hold a packet in the client's plaintext queue across
                    # activation. The old decoder is destroyed before release.
                    yield '{"op":22,"seq":5,"d":'
                    await asyncio.sleep(0.08)
                    await self.dispatch("GUILD_UPDATE", id="10", name="crossover")
                    await asyncio.sleep(0.08)
                    assert len(self.received) == rotate_at + 5
                    lib.execute()
                    self.phase = 2
                    yield json.dumps(transition) + "}"

                await ws.send(execute(data))
            elif op == 3:
                if (
                    data["seq_ack"] == 5
                    and self.resumes == 0
                    and len(self.received) == rotate_at + 6
                ):
                    self.speaking = False
                    await ws.close(4015)
                elif self.resumes == 1:
                    # A stale ACK is not an ACK for the current heartbeat.
                    assert self.dropped_at is None
                    self.speaking = False
                    self.dropped_at = time.monotonic()
                    await ws.send(json.dumps({"op": 6, "d": {"t": data["t"] - 1}}))
                else:
                    await ws.send(json.dumps({"op": 6, "d": data}))
            elif op == 7:
                assert data["seq_ack"] == 5
                self.resumes += 1
                if self.resumes == 2:
                    assert time.monotonic() - self.dropped_at > 0.32
                await ws.send('{"op":9,"d":null}')
            else:
                raise AssertionError(op)

    async def route(self, ws):
        try:
            if ws.request.path == "/?v=8":
                await self.call(ws)
            else:
                await self.account(ws)
        except ConnectionClosed:
            return
        except Exception:
            self.failed = True
            raise


def http(ws, req):
    if req.path.endswith("/gateway/bot"):
        assert req.headers["Authorization"] == "Bot media-canary"
        return ws.respond(
            200,
            json.dumps(
                {
                    "url": "wss://gateway.discord.gg",
                    "shards": 1,
                    "session_start_limit": {"remaining": 5, "max_concurrency": 1},
                }
            ),
        )


async def main():
    assert [name for _, name in socket.if_nameindex()] == ["lo"]
    ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    ctx.load_cert_chain("trusted.pem", "trusted.key")
    peer = Service()
    udp, _ = await asyncio.get_running_loop().create_datagram_endpoint(
        lambda: peer, local_addr=("127.0.0.1", 30444)
    )
    async with serve(peer.route, "127.0.0.1", 30443, ssl=ctx, process_request=http):
        os.environ["LD_PRELOAD"] = os.environ.get("TEST_PRELOAD", "") + os.path.abspath(
            "redirect.so"
        )
        if example:
            child = await asyncio.create_subprocess_exec(
                "./sender",
                "--send",
                "10",
                "90",
                "frames.bin",
                stdin=asyncio.subprocess.PIPE,
            )
            await child.communicate(b"media-canary")
            rc = child.returncode
            assert peer.left
        else:
            child = await asyncio.create_subprocess_exec(
                "blood",
                "test",
                "--release",
                "--show-output",
                "--timeout",
                str(30 + total // 50),
                "-k",
                "independent listener",
            )
            rc = await child.wait()
        print(len(peer.received), "authenticated packets")
        assert (
            rc == 0
            and not peer.failed
            and peer.left
            and peer.joins == (1 if example else 2)
            and peer.resumes == (0 if example else 2)
        )
    udp.close()
    lib.finish()
    packets = peer.received
    assert len(packets) == len({p[3] for p in packets}) == len(expected)
    for i, (_, seq, stamp, _) in enumerate(packets):
        assert (
            seq == (packets[0][1] + i) % 65536
            and stamp == (packets[0][2] + i * 960) % 2**32
        )
    for batch in (
        [packets[:100]] if example else [packets[:rotate_at], packets[rotate_at + 6 :]]
    ):
        elapsed = batch[-1][0] - batch[0][0]
        drift = elapsed - (len(batch) - 1) * 0.02
        longest = max(b[0] - a[0] for a, b in pairwise(batch))
        print(
            f"{len(batch)} packets in {elapsed:.3f}s, longest interval {longest * 1000:.1f}ms"
        )
        assert -0.08 < drift < (0.22 if len(batch) <= 100 else 0.50)
        assert longest < 0.20


asyncio.run(main())
