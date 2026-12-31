"""Writes DDS textures the way the game's own are stored: DXT1 (colour, bump) and DXT5 (gloss in
the alpha channel), with mipmaps. A plain numpy block compressor: each 4x4 block gets the two
end colours of its main colour axis and every pixel the nearest of the four blends."""
import struct
import numpy as np
from PIL import Image


def _blocks(a):
    """(h, w, c) -> (blocks, 16, c), padding the edges up to a multiple of 4."""
    h, w, c = a.shape
    ph, pw = (-h) % 4, (-w) % 4
    if ph or pw:
        a = np.pad(a, ((0, ph), (0, pw), (0, 0)), mode="edge")
        h, w = a.shape[:2]
    return a.reshape(h // 4, 4, w // 4, 4, c).transpose(0, 2, 1, 3, 4).reshape(-1, 16, c)


def _to565(c):
    r = np.round(c[:, 0] * 31 / 255).astype(np.uint16)
    g = np.round(c[:, 1] * 63 / 255).astype(np.uint16)
    b = np.round(c[:, 2] * 31 / 255).astype(np.uint16)
    return (r << 11) | (g << 5) | b


def _from565(v):
    r = ((v >> 11) & 31).astype(np.float32) * 255 / 31
    g = ((v >> 5) & 63).astype(np.float32) * 255 / 63
    b = (v & 31).astype(np.float32) * 255 / 31
    return np.stack([r, g, b], axis=1)


def _colour_blocks(rgb):
    px = _blocks(rgb.astype(np.float32))                       # (n, 16, 3)
    mean = px.mean(axis=1, keepdims=True)
    d = px - mean
    cov = np.einsum("nij,nik->njk", d, d)
    _, vecs = np.linalg.eigh(cov + np.eye(3, dtype=np.float32) * 1e-3)
    axis = vecs[:, :, 2]                                       # main axis of each block
    t = np.einsum("nij,nj->ni", d, axis)
    hi = np.clip(mean[:, 0] + axis * t.max(axis=1, keepdims=True), 0, 255)
    lo = np.clip(mean[:, 0] + axis * t.min(axis=1, keepdims=True), 0, 255)
    c0, c1 = _to565(hi), _to565(lo)
    swap = c0 < c1
    c0, c1 = np.where(swap, c1, c0), np.where(swap, c0, c1)
    same = c0 == c1                                            # flat block: avoid the 3-colour mode
    c0 = np.where(same & (c0 < 0xFFFF), c0 + 1, c0)
    c1 = np.where(same & (c0 == 0xFFFF) & (c1 == 0xFFFF), c1 - 1, c1)
    p0, p1 = _from565(c0), _from565(c1)
    palette = np.stack([p0, p1, (2 * p0 + p1) / 3, (p0 + 2 * p1) / 3], axis=1)      # (n, 4, 3)
    dist = ((px[:, :, None, :] - palette[:, None, :, :]) ** 2).sum(axis=3)        # (n, 16, 4)
    idx = dist.argmin(axis=2).astype(np.uint32)
    bits = (idx << (2 * np.arange(16, dtype=np.uint32))).sum(axis=1).astype(np.uint32)
    out = np.empty(len(px), dtype=[("c0", "<u2"), ("c1", "<u2"), ("bits", "<u4")])
    out["c0"], out["c1"], out["bits"] = c0, c1, bits
    return out


def _alpha_blocks(alpha):
    px = _blocks(alpha[..., None].astype(np.float32))[:, :, 0]      # (n, 16)
    a0 = px.max(axis=1)
    a1 = px.min(axis=1)
    a0 = np.where(a0 == a1, np.minimum(a1 + 1, 255), a0)
    a1 = np.where(a0 == a1, a1 - 1, a1)
    a0, a1 = np.round(a0), np.round(a1)
    levels = np.stack([a0, a1] + [((7 - k) * a0 + k * a1) / 7 for k in range(1, 7)], axis=1)   # (n, 8)
    idx = np.abs(px[:, :, None] - levels[:, None, :]).argmin(axis=2).astype(np.uint64)
    bits = (idx << (3 * np.arange(16, dtype=np.uint64))).sum(axis=1)
    out = np.empty(len(px), dtype=[("a0", "u1"), ("a1", "u1"), ("b", "u1", 6)])
    out["a0"], out["a1"] = a0.astype(np.uint8), a1.astype(np.uint8)
    out["b"] = (bits[:, None] >> (8 * np.arange(6, dtype=np.uint64))).astype(np.uint8)
    return out


def _mips(img):
    levels = [img]
    while levels[-1].width > 1 or levels[-1].height > 1:
        last = levels[-1]
        levels.append(last.resize((max(1, last.width // 2), max(1, last.height // 2)), Image.BOX))
    return levels


def write(img, path, alpha=False):
    """img: a PIL image. alpha=True keeps the alpha channel (DXT5), otherwise DXT1."""
    img = img.convert("RGBA")
    levels = _mips(img)
    w, h = img.size
    body = []
    for level in levels:
        a = np.asarray(level, dtype=np.uint8)
        colour = _colour_blocks(a[..., :3])
        if alpha:
            al = _alpha_blocks(a[..., 3])
            merged = np.empty(len(colour), dtype=[("a", al.dtype), ("c", colour.dtype)])
            merged["a"], merged["c"] = al, colour
            body.append(merged.tobytes())
        else:
            body.append(colour.tobytes())
    flags = 0x1 | 0x2 | 0x4 | 0x1000 | 0x20000 | 0x80000
    head = [124, flags, h, w, len(body[0]), 0, len(levels)] + [0] * 11
    pixel_format = [32, 0x4, struct.unpack("<I", b"DXT5" if alpha else b"DXT1")[0], 0, 0, 0, 0, 0]
    caps = [0x1000 | 0x400008, 0, 0, 0, 0]
    with open(path, "wb") as fh:
        fh.write(b"DDS " + struct.pack("<31I", *(head + pixel_format + caps)))
        for chunk in body:
            fh.write(chunk)
