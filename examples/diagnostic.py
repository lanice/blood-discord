"""Write two seconds of stereo test tones as length-prefixed Opus packets."""

import ctypes as c
import math
import os
import struct
import sys

opus = c.CDLL(os.environ.get("OPUS_LIBRARY", "libopus.so.0"))
opus.opus_encoder_create.restype = c.c_void_p
opus.opus_encoder_create.argtypes = [c.c_int, c.c_int, c.c_int, c.POINTER(c.c_int)]
opus.opus_encode_float.argtypes = [
    c.c_void_p,
    c.POINTER(c.c_float),
    c.c_int,
    c.c_char_p,
    c.c_int,
]
opus.opus_encoder_destroy.restype = None
opus.opus_encoder_destroy.argtypes = [c.c_void_p]
error = c.c_int()
encoder = opus.opus_encoder_create(48000, 2, 2049, c.byref(error))
if not encoder or error.value:
    raise RuntimeError("Cannot start Opus")
try:
    out = c.create_string_buffer(1275)
    for frame in range(100):
        # Distinct left and right diagnostic frequencies, ramped at both ends.
        pcm = (c.c_float * 1920)(
            *(
                0.08
                * min(1, i / 960, (95999 - i) / 960)
                * math.sin(math.tau * hz * i / 48000)
                for i in range(frame * 960, frame * 960 + 960)
                for hz in (440, 660)
            )
        )
        size = opus.opus_encode_float(encoder, pcm, 960, out, len(out))
        if size <= 0:
            raise RuntimeError("Opus encode failed")
        sys.stdout.buffer.write(struct.pack("!H", size) + out.raw[:size])
finally:
    opus.opus_encoder_destroy(encoder)
