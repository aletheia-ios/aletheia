#!/usr/bin/env python3
import struct
import sys
import zlib
from pathlib import Path

VERSIONS = {"drift-newer": "99.0.0", "drift-older": "0.0.1"}


# must match LibraryBackupEnvelope.swift: "ALTH", u16 format, u32 payload size, zlib payload
def unwrap(data: bytes) -> bytes:
    assert data[:4] == b"ALTH", "not a backup file"
    size = struct.unpack(">I", data[6:10])[0]
    payload = zlib.decompress(data[10:])
    assert len(payload) == size, "size header does not match the payload"
    return payload


def wrap(payload: bytes, version: int) -> bytes:
    return b"ALTH" + struct.pack(">HI", version, len(payload)) + zlib.compress(payload)


def varint(data: bytes, at: int) -> tuple[int, int]:
    value = shift = 0

    while True:
        byte = data[at]
        value |= (byte & 0x7F) << shift
        at += 1

        if byte < 0x80:
            return value, at

        shift += 7


def encode(value: int) -> bytes:
    out = bytearray()

    while True:
        byte = value & 0x7F
        value >>= 7

        if value:
            out.append(byte | 0x80)
        else:
            out.append(byte)
            return bytes(out)


# tag 0x0a is field 1, exported_by_app_version, which swift-protobuf always writes first
def with_version(payload: bytes, version: str) -> bytes:
    rest = payload
    if payload[:1] == b"\x0a":
        length, at = varint(payload, 1)
        rest = payload[at + length :]

    text = version.encode()
    return b"\x0a" + encode(len(text)) + text + rest


def main() -> None:
    seed, out = Path(sys.argv[1]), Path(sys.argv[2])
    data = seed.read_bytes()
    envelope = struct.unpack(">H", data[4:6])[0]
    payload = unwrap(data)
    out.mkdir(parents=True, exist_ok=True)

    for name, version in VERSIONS.items():
        changed = with_version(payload, version)
        assert with_version(changed, version) == changed
        (out / f"{name}.althbackup").write_bytes(wrap(changed, envelope))

    (out / "broken.althbackup").write_bytes(b"not a backup")


if __name__ == "__main__":
    main()
