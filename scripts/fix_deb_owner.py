#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
fix_deb_owner.py — 把 deb 内所有文件/目录的属主统一修正为 root:root (uid=0/gid=0)。

背景：GitHub Actions 的 macOS runner 上，Theos 自带的 fakeroot.sh 找不到
fakeroot/fauxsu 时会直接以当前构建用户(uid=501)运行 dm.pl，导致 deb 内文件属主为
501:20，不符合越狱包 root:wheel 的规范，个别注入器/安装器可能因此拒绝加载 dylib。

本脚本不改变压缩格式（Theos rootless 产物为 control.tar.gz + data.tar.lzma，
lzma 已在目标设备验证可安装，避免改用 xz/zstd 带来的兼容性变量），仅：
  1. 解析 ar 归档；
  2. 解压 control/data tar，把每个成员 uid/gid/uname/gname 归零；
  3. 用相同压缩格式重新压缩并按原成员顺序重建 ar。

用法：python3 fix_deb_owner.py <file.deb> [more.deb ...]
"""

import sys
import io
import gzip
import lzma
import tarfile

AR_MAGIC = b"!<arch>\n"
AR_FMAG = b"`\n"


def parse_ar(data: bytes):
    if data[:8] != AR_MAGIC:
        raise ValueError("not a valid ar/deb archive (bad global magic)")
    members = []
    off = 8
    while off + 60 <= len(data):
        hdr = data[off:off + 60]
        if hdr[58:60] != AR_FMAG:
            raise ValueError("bad ar member magic at offset %d: %r" % (off, hdr[58:60]))
        name = hdr[0:16].decode("ascii").strip()
        mtime = hdr[16:28].decode("ascii").strip() or "0"
        mode = hdr[40:48].decode("ascii").strip() or "100644"
        size = int(hdr[48:58].decode("ascii").strip())
        start = off + 60
        body = data[start:start + size]
        if len(body) != size:
            raise ValueError("truncated ar member %s" % name)
        members.append({"name": name, "mtime": mtime, "mode": mode, "body": body})
        off = start + size
        if size % 2 == 1:  # ar 成员数据按 2 字节对齐，奇数补一个 \n
            off += 1
    return members


def _decompress(body: bytes, name: str) -> bytes:
    if name.endswith(".tar.gz") or name.endswith(".tgz"):
        return gzip.decompress(body)
    if name.endswith(".tar.lzma"):
        return lzma.decompress(body)  # FORMAT_AUTO，兼容 alone/xz
    if name.endswith(".tar.xz"):
        return lzma.decompress(body)
    if name.endswith(".tar"):
        return body
    raise ValueError("unsupported tar member: %s" % name)


def _compress(tar_bytes: bytes, name: str) -> bytes:
    if name.endswith(".tar.gz") or name.endswith(".tgz"):
        return gzip.compress(tar_bytes, compresslevel=9, mtime=0)
    if name.endswith(".tar.lzma"):
        # .lzma 旧格式（FORMAT_ALONE），与 Theos/dm.pl 产物一致，iOS 老 dpkg 可解。
        return lzma.compress(tar_bytes, format=lzma.FORMAT_ALONE, preset=9)
    if name.endswith(".tar.xz"):
        return lzma.compress(tar_bytes, format=lzma.FORMAT_XZ, preset=9)
    return tar_bytes


def rewrite_tar(body: bytes, name: str) -> bytes:
    raw = _decompress(body, name)
    src = tarfile.open(fileobj=io.BytesIO(raw), mode="r:*")
    out = io.BytesIO()
    # USTAR 最保守，目标路径均短于 100 字符；避免 PAX 扩展在老 dpkg 上的兼容问题。
    dst = tarfile.open(fileobj=out, mode="w", format=tarfile.USTAR_FORMAT)
    try:
        for member in src.getmembers():
            member.uid = 0
            member.gid = 0
            member.uname = "root"
            member.gname = "root"
            if member.isfile():
                f = src.extractfile(member)
                dst.addfile(member, f)
            else:
                dst.addfile(member)
    finally:
        dst.close()
        src.close()
    return _compress(out.getvalue(), name)


def build_ar(members) -> bytes:
    out = bytearray(AR_MAGIC)
    for m in members:
        name_b = m["name"].encode("ascii")
        if len(name_b) > 16:
            raise ValueError("ar member name too long: %s" % m["name"])
        hdr = bytearray(60)
        hdr[0:16] = name_b.ljust(16, b" ")
        hdr[16:28] = m["mtime"].encode("ascii").ljust(12, b" ")
        hdr[28:34] = b"0".ljust(6, b" ")   # uid
        hdr[34:40] = b"0".ljust(6, b" ")   # gid
        hdr[40:48] = m["mode"].encode("ascii").ljust(8, b" ")
        hdr[48:58] = str(len(m["body"])).encode("ascii").ljust(10, b" ")
        hdr[58:60] = AR_FMAG
        out += hdr
        out += m["body"]
        if len(m["body"]) % 2 == 1:
            out += b"\n"
    return bytes(out)


def fix_deb(path: str) -> bool:
    with open(path, "rb") as f:
        data = f.read()
    members = parse_ar(data)
    changed = []
    for m in members:
        n = m["name"]
        if n.endswith((".tar.gz", ".tgz", ".tar.lzma", ".tar.xz", ".tar")):
            new_body = rewrite_tar(m["body"], n)
            if new_body != m["body"]:
                changed.append(n)
            m["body"] = new_body
    new_data = build_ar(members)
    with open(path, "wb") as f:
        f.write(new_data)
    print("[fix_deb_owner] %s: %d -> %d bytes, rewritten=%s"
          % (path, len(data), len(new_data), ",".join(changed) or "none"))
    return True


if __name__ == "__main__":
    if len(sys.argv) < 2:
        print("usage: fix_deb_owner.py <file.deb> [more.deb ...]", file=sys.stderr)
        sys.exit(2)
    for p in sys.argv[1:]:
        fix_deb(p)
