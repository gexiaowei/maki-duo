#!/usr/bin/env python3
"""Generate a deterministic macOS Finder .DS_Store for a styled DMG volume.

Zero third-party dependencies (Python 3 standard library only) and completely
headless (does not invoke Finder / AppleScript), so it runs reliably both
locally and on headless GitHub Actions macOS runners.
"""

from __future__ import annotations

import argparse
import os
import plistlib
import struct
import sys
from pathlib import Path

# Seconds between HFS epoch (1904-01-01 00:00:00 UTC) and Unix epoch (1970-01-01)
HFS_EPOCH_OFFSET = 2082844800


def _to_hfs_timestamp(unix_ts: float) -> int:
    val = int(unix_ts) + HFS_EPOCH_OFFSET
    return max(0, min(0xFFFFFFFF, val))


def _pascal_fixed(text: str, total_size: int) -> bytes:
    raw = text.encode("utf-8")[: total_size - 1]
    return bytes([len(raw)]) + raw + b"\x00" * (total_size - 1 - len(raw))


def _alias_tag(tag: int, payload: bytes) -> bytes:
    pad = b"\x00" if (len(payload) % 2 == 1) else b""
    return struct.pack(">hH", tag, len(payload)) + payload + pad


def build_alias_v2(mount_point: Path, rel_path: str, volume_name: str) -> bytes:
    """Build a standard macOS Alias v2 record pointing to rel_path inside mount_point."""
    target_path = mount_point / rel_path
    parent_path = target_path.parent

    vol_st = os.stat(mount_point)
    parent_st = os.stat(parent_path)
    target_st = os.stat(target_path)

    vol_ctime = getattr(vol_st, "st_birthtime", vol_st.st_mtime)
    target_ctime = getattr(target_st, "st_birthtime", target_st.st_mtime)

    filename = target_path.name
    parent_name = parent_path.name
    rel_parts = Path(rel_path).parts
    carbon_path = volume_name + ":" + ":".join(rel_parts)

    # Collect ancestor CNIDs (excluding volume root inode 2 and target itself)
    cnid_path: list[int] = []
    cur = parent_path
    while cur != mount_point and cur != cur.parent:
        cnid_path.append(os.stat(cur).st_ino)
        cur = cur.parent

    tags = bytearray()
    tags += _alias_tag(0, parent_name.encode("utf-8"))
    if cnid_path:
        tags += _alias_tag(1, b"".join(struct.pack(">I", c) for c in cnid_path))
    tags += _alias_tag(2, carbon_path.encode("utf-8"))

    fn_u16 = filename.encode("utf-16-be")
    tags += _alias_tag(14, struct.pack(">H", len(fn_u16) // 2) + fn_u16)

    vn_u16 = volume_name.encode("utf-16-be")
    tags += _alias_tag(15, struct.pack(">H", len(vn_u16) // 2) + vn_u16)

    tags += _alias_tag(18, rel_path.encode("utf-8"))
    tags += _alias_tag(19, str(mount_point).encode("utf-8"))
    tags += struct.pack(">hH", -1, 0)  # End of tags marker

    fixed_header_size = 150
    total_size = fixed_header_size + len(tags)

    header = bytearray()
    header += b"\x00\x00\x00\x00"  # appinfo (4)
    header += struct.pack(">H", total_size)  # recsize (2)
    header += struct.pack(">H", 2)  # version = 2 (2)
    header += struct.pack(">H", 0)  # kind = 0 (file) (2)
    header += _pascal_fixed(volume_name, 28)  # volname (28)
    header += struct.pack(">I", _to_hfs_timestamp(vol_ctime))  # vol creation date (4)
    header += b"H+"  # filesystem type HFS+ (2)
    header += struct.pack(">H", 5)  # disk type = ejectable / disk image (2)
    header += struct.pack(">I", parent_st.st_ino)  # parent CNID (4)
    header += _pascal_fixed(filename, 64)  # filename (64)
    header += struct.pack(">I", target_st.st_ino)  # target CNID (4)
    header += struct.pack(">I", _to_hfs_timestamp(target_ctime))  # target creation date (4)
    header += b"\x00\x00\x00\x00"  # file type (4)
    header += b"\x00\x00\x00\x00"  # file creator (4)
    header += struct.pack(">h", -1)  # nlvl_from (2)
    header += struct.pack(">h", -1)  # nlvl_to (2)
    header += struct.pack(">I", 0x00000D02)  # volume attributes (4)
    header += struct.pack(">H", 0)  # volume fsid (2)
    header += b"\x00" * 10  # reserved (10)
    assert len(header) == fixed_header_size

    return bytes(header) + bytes(tags)


def _encode_record(filename: str, struct_id: bytes, data_type: bytes, value: bytes | int) -> bytes:
    assert len(struct_id) == 4 and len(data_type) == 4
    fn_u16 = filename.encode("utf-16-be")
    out = bytearray()
    out += struct.pack(">I", len(fn_u16) // 2)
    out += fn_u16
    out += struct_id
    out += data_type
    if data_type == b"blob":
        assert isinstance(value, (bytes, bytearray))
        out += struct.pack(">I", len(value))
        out += value
    elif data_type in (b"long", b"shor"):
        assert isinstance(value, int)
        out += struct.pack(">I", value)
    elif data_type == b"bool":
        assert isinstance(value, int)
        out += struct.pack(">B", 1 if value else 0)
    elif data_type == b"type":
        assert isinstance(value, (bytes, bytearray)) and len(value) == 4
        out += value
    else:
        raise ValueError(f"Unsupported DS_Store data_type: {data_type!r}")
    return bytes(out)


def build_dsstore(records: list[tuple[str, bytes, bytes, bytes | int]]) -> bytes:
    """Serialize a list of (filename, struct_id, data_type, value) into a .DS_Store file."""
    # Sort strictly by case-insensitive UTF-16BE filename, then 4-byte struct_id
    sorted_records = sorted(
        records,
        key=lambda r: (r[0].lower().encode("utf-16-be"), r[1]),
    )

    # Encode B-tree leaf node (Block 2, 4096 bytes)
    leaf = bytearray()
    leaf += struct.pack(">II", 0, len(sorted_records))
    for fn, sid, dtype, val in sorted_records:
        leaf += _encode_record(fn, sid, dtype, val)

    node_size = 4096
    if len(leaf) > node_size:
        raise ValueError(f"DS_Store B-tree leaf overflow: {len(leaf)} > {node_size}")
    leaf += b"\x00" * (node_size - len(leaf))

    # Encode DSDB B-tree header (Block 1, 64 bytes)
    dsdb = struct.pack(
        ">IIIII",
        2,  # root node block ID
        0,  # tree levels (0 = single leaf)
        len(sorted_records),  # record count
        1,  # node count
        node_size,  # page size
    )
    dsdb += b"\x00" * (64 - len(dsdb))

    # Buddy Allocator layout over 8192 bytes (0x2000) after the 4-byte file prefix:
    #   0x0000..0x0020 (32B,  k=5): Bud1 header (allocated, implicit)
    #   0x0020..0x0040 (32B,  k=5): free
    #   0x0040..0x0080 (64B,  k=6): Block 1 (DSDB)
    #   0x0080..0x0100 (128B, k=7): free
    #   0x0100..0x0200 (256B, k=8): free
    #   0x0200..0x0400 (512B, k=9): free
    #   0x0400..0x0800 (1024B,k=10): free
    #   0x0800..0x1000 (2048B,k=11): Block 0 (Root allocator directory)
    #   0x1000..0x2000 (4096B,k=12): Block 2 (B-tree leaf node)
    root_offset = 0x0800
    root_size = 0x0800
    dsdb_offset = 0x0040
    leaf_offset = 0x1000

    block_addrs = [
        root_offset | 11,  # Block 0: 0x0800, 2^11 = 2048
        dsdb_offset | 6,   # Block 1: 0x0040, 2^6  = 64
        leaf_offset | 12,  # Block 2: 0x1000, 2^12 = 4096
    ]

    root = bytearray()
    root += struct.pack(">II", len(block_addrs), 0)
    for addr in block_addrs:
        root += struct.pack(">I", addr)
    # Pad offset table to 256 entries
    root += struct.pack(">I", 0) * (256 - len(block_addrs))

    # Directory TOC: 1 entry ("DSDB" -> block 1)
    root += struct.pack(">I", 1)
    root += struct.pack(">B", 4) + b"DSDB" + struct.pack(">I", 1)

    # Free lists for k = 0..31
    free_map = {
        5: [0x0020],
        7: [0x0080],
        8: [0x0100],
        9: [0x0200],
        10: [0x0400],
    }
    for k in range(32):
        entries = free_map.get(k, [])
        root += struct.pack(">I", len(entries))
        for off in entries:
            root += struct.pack(">I", off)

    assert len(root) <= root_size
    root += b"\x00" * (root_size - len(root))

    # Assemble complete 8192-byte buddy space
    body = bytearray(0x2000)
    # Bud1 header at body[0:32]
    bud1 = struct.pack(">4sIII", b"Bud1", root_offset, root_size, root_offset) + (b"\x00" * 16)
    body[0x0000:0x0020] = bud1
    body[dsdb_offset : dsdb_offset + len(dsdb)] = dsdb
    body[root_offset : root_offset + len(root)] = root
    body[leaf_offset : leaf_offset + len(leaf)] = leaf

    # Prefix with 4-byte alignment version = 1
    return struct.pack(">I", 1) + bytes(body)


def main() -> int:
    parser = argparse.ArgumentParser(description="Write Finder .DS_Store for a DMG volume")
    parser.add_argument("--mount", required=True, help="Mounted DMG volume path")
    parser.add_argument("--volume-name", required=True, help="DMG volume name")
    parser.add_argument("--background", required=True, help="Relative path to background image inside mount")
    parser.add_argument("--width", type=int, default=660, help="Window content width in pt")
    parser.add_argument("--height", type=int, default=400, help="Window content height in pt")
    parser.add_argument("--titlebar-height", type=int, default=28, help="Finder window titlebar height in pt")
    parser.add_argument("--icon-size", type=int, default=120, help="Icon size in pt")
    parser.add_argument("--text-size", type=int, default=13, help="Icon label text size in pt")
    parser.add_argument("--app-name", default="Maki Duo.app", help="Application bundle filename")
    parser.add_argument("--app-x", type=int, default=180)
    parser.add_argument("--app-y", type=int, default=212)
    parser.add_argument("--apps-x", type=int, default=480)
    parser.add_argument("--apps-y", type=int, default=212)
    args = parser.parse_args()

    mount = Path(args.mount)
    alias_bytes = build_alias_v2(mount, args.background, args.volume_name)

    win_w = args.width
    win_h = args.height + args.titlebar_height

    bwsp = plistlib.dumps(
        {
            "ContainerShowSidebar": False,
            "ShowPathbar": False,
            "ShowSidebar": False,
            "ShowStatusBar": False,
            "ShowTabView": False,
            "ShowToolbar": False,
            "SidebarWidth": 0,
            "WindowBounds": f"{{{{200, 140}}, {{{win_w}, {win_h}}}}}",
        },
        fmt=plistlib.FMT_BINARY,
    )

    icvp = plistlib.dumps(
        {
            "arrangeBy": "none",
            "backgroundColorBlue": 1.0,
            "backgroundColorGreen": 1.0,
            "backgroundColorRed": 1.0,
            "backgroundImageAlias": alias_bytes,
            "backgroundType": 2,
            "gridOffsetX": 0.0,
            "gridOffsetY": 0.0,
            "gridSpacing": 100.0,
            "iconSize": float(args.icon_size),
            "labelOnBottom": True,
            "showIconPreview": True,
            "showItemInfo": False,
            "textSize": float(args.text_size),
            "viewOptionsVersion": 1,
        },
        fmt=plistlib.FMT_BINARY,
    )

    def iloc(x: int, y: int) -> bytes:
        return struct.pack(">IIII", x, y, 0xFFFFFFFF, 0xFFFF0000)

    records: list[tuple[str, bytes, bytes, bytes | int]] = [
        (".", b"bwsp", b"blob", bwsp),
        (".", b"icvp", b"blob", icvp),
        (".", b"vSrn", b"long", 1),
        (".", b"vstl", b"type", b"icnv"),
        (args.app_name, b"Iloc", b"blob", iloc(args.app_x, args.app_y)),
        ("Applications", b"Iloc", b"blob", iloc(args.apps_x, args.apps_y)),
    ]

    dsstore_bytes = build_dsstore(records)
    dsstore_path = mount / ".DS_Store"
    dsstore_path.write_bytes(dsstore_bytes)
    return 0


if __name__ == "__main__":
    sys.exit(main())
