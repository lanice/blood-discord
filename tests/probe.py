"""Transport probes run inside a networkless Nix builder."""
import asyncio
import contextlib
import logging
import socket
import ssl
from websockets.asyncio.server import serve

class Echo(asyncio.DatagramProtocol):
    def connection_made(self, transport):
        self.transport = transport

    def datagram_received(self, data, address):
        self.transport.sendto(data, address)

async def reply(ws):
    await ws.send(await ws.recv())

def http(ws, req):
    if req.path == "/probe":
        return ws.respond(200, "ok")

async def main():
    logging.getLogger("websockets.server").setLevel(logging.CRITICAL)
    assert [name for _, name in socket.if_nameindex()] == ["lo"]
    udp, _ = await asyncio.get_running_loop().create_datagram_endpoint(Echo, local_addr=("127.0.0.1", 30450))
    async with contextlib.AsyncExitStack() as stack:
        for port, name in enumerate(("trusted", "wrong", "unknown"), 30450):
            ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
            ctx.load_cert_chain(name+".pem", name+".key")
            await stack.enter_async_context(serve(reply, "127.0.0.1", port, ssl=ctx, process_request=http))
        child = await asyncio.create_subprocess_exec("blood", "test", "--release", "--show-output")
        assert await child.wait() == 0
    udp.close()

asyncio.run(main())
