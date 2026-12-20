"""Check Swift-encoded USB packets with Python's standard JSON/HMAC receiver primitives."""
import base64
import hashlib
import hmac
import json
import sys


def verify(path):
    frames = json.loads(path.read_text())
    assert set(frames) == {"sample", "location", "clockReply"}
    packets = {}
    for kind, encoded in frames.items():
        frame = base64.b64decode(encoded, validate=True)
        size = int.from_bytes(frame[:2], "big")
        assert size == len(frame) - 2 and 33 <= size <= 1400
        tag, body = frame[2:34], frame[34:]
        assert hmac.compare_digest(tag, hmac.digest(bytes.fromhex("ab" * 32), body, hashlib.sha256))
        packet = json.loads(body)
        assert packet["version"] == 2 and packet["type"] == kind
        assert packet["session"].lower() == "12345678-1234-1234-1234-123456789abc"
        packets[kind] = packet
    sample = packets["sample"]
    assert sample["sensor"] == "accelerometer" and sample["sequence"] == 42
    assert (sample["timestamp"], sample["x"], sample["y"], sample["z"]) == (100.25, 0, -1, 0.125)
    fix = packets["location"]["fix"]
    assert (fix["latitude"], fix["longitude"], fix["speed"], fix["bearingDeg"]) == (37, -122, 10, 90)
    reply = packets["clockReply"]
    assert reply["challenge"].lower() == "87654321-4321-4321-4321-cba987654321"
    assert (reply["phoneReceived"], reply["phoneSent"]) == (100.26, 100.27)
    print("Swift/Python IMU, GPS and clock-reply wire checks passed")


if __name__ == "__main__":
    from pathlib import Path
    verify(Path(sys.argv[1]))
