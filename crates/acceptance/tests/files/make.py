"""Writes plan-43.bin and public.key again, with Python and openssl and nothing from this project.

The layout is copied from the text in crates/plan/src/lib.rs. The secret key is thrown away.
"""
import hashlib
import pathlib
import struct
import subprocess
import tempfile

here = pathlib.Path(__file__).parent
program = b"hello"
signed = b"wallpln1" + struct.pack("<QQ32s32sQQQ", 1, 43, b"box-1", b"\x05" * 32, 0, 1, 1)
signed += struct.pack("<32sQQ", b"control", 1, 2)
signed += struct.pack("<QQQQQ32s", 0, 0x2000000, 0x200000, 0, len(program), hashlib.sha256(program).digest())
with tempfile.TemporaryDirectory() as folder:
    key, text = f"{folder}/key", f"{folder}/text"
    pathlib.Path(text).write_bytes(signed)
    subprocess.run(["openssl", "genpkey", "-algorithm", "ed25519", "-out", key], check=True)
    public = subprocess.run(["openssl", "pkey", "-in", key, "-pubout", "-outform", "DER"], check=True, capture_output=True).stdout
    signature = subprocess.run(["openssl", "pkeyutl", "-sign", "-rawin", "-inkey", key, "-in", text], check=True, capture_output=True).stdout
(here / "public.key").write_bytes(public[-32:])
(here / "plan-43.bin").write_bytes(signature + bytes(64) + signed)
