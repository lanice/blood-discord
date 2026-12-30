import json
import time
import zlib


class Bot:
    def __init__(self):
        self.attempt = 0
        self.begin = 0
        self.pings = 0
        self.resumes = 0

    def http(self, ws, req):
        if req.path != "/api/v10/gateway/bot":
            return
        assert req.headers["User-Agent"] == (
            "DiscordBot (https://github.com/lanice/blood-discord, 0.2.1) "
            "blood-discord/0.2.1"
        )
        if req.headers["Authorization"] == "Bot reject-canary":
            return ws.respond(401, "Unauthorized token reject-canary")
        assert req.headers["Authorization"] == "Bot only-in-tests"
        self.attempt += 1
        if self.attempt == 1:
            self.begin = time.monotonic()
            return ws.respond(429, '{"retry_after":0.15}')
        assert time.monotonic() - self.begin >= 0.15
        return ws.respond(
            200,
            json.dumps(
                {
                    "url": "wss://gateway.discord.gg",
                    "shards": 1,
                    "session_start_limit": {"remaining": 2, "max_concurrency": 1},
                }
            ),
        )

    async def gateway(self, ws):
        assert ws.request.path == "/?v=10&encoding=json&compress=zlib-stream"
        stream = zlib.compressobj()

        async def send(op, data, kind=None, seq=None):
            blob = stream.compress(
                json.dumps({"op": op, "d": data, "t": kind, "s": seq}).encode()
            ) + stream.flush(zlib.Z_SYNC_FLUSH)
            await ws.send(blob[:-2])
            await ws.send(blob[-2:])

        await send(10, {"heartbeat_interval": 300.0})
        async for raw in ws:
            msg = json.loads(raw)
            data = msg["d"]
            if msg["op"] == 2:
                assert data["token"] == "only-in-tests" and data["intents"] == 129
                await send(
                    0,
                    {
                        "user": {"id": "42", "bot": True, "username": "Bot"},
                        "session_id": "opaque",
                        "resume_gateway_url": "wss://gateway.discord.gg",
                    },
                    "READY",
                    15,
                )
            elif msg["op"] == 1:
                self.pings += 1
            elif msg["op"] == 6:
                assert self.pings and data == {
                    "session_id": "opaque",
                    "token": "only-in-tests",
                    "seq": 15,
                }
                self.resumes += 1
                await send(0, {}, "RESUMED", 16)
