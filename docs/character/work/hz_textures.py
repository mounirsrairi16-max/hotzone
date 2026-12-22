"""Procedural tileable fabric textures (+ normal maps) for the HOTZONE military uniform.
Pure numpy + zlib PNG writer, no PIL. Run: python3.11 hz_textures.py tex
Outputs <name>.png (sRGB colour) and <name>_n.png (tangent-space normal map, OpenGL +Y).
"""
import numpy as np, zlib, struct, os


def write_png(path, rgb):
    """rgb: float array (h, w, 3) in 0..1 sRGB. Writes an 8-bit RGB PNG."""
    h, w, _ = rgb.shape
    a = np.clip(rgb * 255.0 + 0.5, 0, 255).astype(np.uint8)
    raw = b"".join(b"\x00" + a[y].tobytes() for y in range(h))

    def chunk(tag, data):
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b"")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(png)


def fft_noise(n, sigma, seed):
    """Tileable smooth noise, zero mean / unit std. sigma = feature size as a fraction of the tile."""
    rng = np.random.default_rng(seed)
    f = np.fft.rfft2(rng.standard_normal((n, n)))
    ky = np.fft.fftfreq(n)[:, None]
    kx = np.fft.rfftfreq(n)[None, :]
    g = np.exp(-(kx * kx + ky * ky) * (sigma * n) ** 2)
    x = np.fft.irfft2(f * g, s=(n, n))
    return (x - x.mean()) / (x.std() + 1e-9)


def _weave(n, period, strength):
    """Fine grid: darker lines every `period` pixels."""
    y, x = np.mgrid[0:n, 0:n]
    lx = ((x % period) == 0).astype(float)
    ly = ((y % period) == 0).astype(float)
    return 1.0 - strength * np.clip(lx + ly, 0, 1)


def weave_height(n, period):
    """Plain-weave ripple height (warp/weft over-under), tileable when period divides n."""
    y, x = np.mgrid[0:n, 0:n]
    return np.sin(2 * np.pi * (x + 0.5) / period) * 0.5 + np.sin(2 * np.pi * (y + 0.5) / period) * 0.5


def _c(hexrgb):
    return np.array([(hexrgb >> 16) & 255, (hexrgb >> 8) & 255, hexrgb & 255], dtype=float) / 255.0


def normal_map(height, strength):
    """Tangent-space normal map from a tileable height field."""
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * 0.5
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * 0.5
    nx = -dx * strength
    ny = dy * strength
    nz = np.ones_like(nx)
    l = np.sqrt(nx * nx + ny * ny + 1.0)
    return np.stack([nx / l * 0.5 + 0.5, ny / l * 0.5 + 0.5, nz / l * 0.5 + 0.5], axis=-1)


def camo(n=1024, seed=11):
    """MultiCam-style layered blotch camouflage, tileable. Returns (colour, height)."""
    f = 0.80 * fft_noise(n, 0.085, seed) + 0.36 * fft_noise(n, 0.045, seed + 1) + 0.42 * fft_noise(n, 0.20, seed + 2)
    f = (f - f.mean()) / f.std()
    # olive drab base, brown, coyote tan, sand highlight, dark green-brown, dark brown specks
    cols = np.array([_c(0x4F4D37), _c(0x6C5A3E), _c(0x8F7D59), _c(0xAA9A73), _c(0x393A2B), _c(0x4B392A)])
    idx = np.zeros((n, n), dtype=np.int32)
    idx[f > -0.10] = 1
    idx[f > 0.48] = 2
    idx[f > 0.98] = 3
    idx[f < -0.85] = 4
    spec = fft_noise(n, 0.028, seed + 5)
    idx[spec > 2.05] = 5
    out = cols[idx]
    shade = (_weave(n, 4, 0.030) * _weave(n, 128, 0.045))[..., None]
    grain = fft_noise(n, 0.004, seed + 3)[..., None] * 0.035
    h = weave_height(n, 4) * 0.40 + fft_noise(n, 0.020, seed + 6) * 1.0 + fft_noise(n, 0.005, seed + 7) * 0.5
    return np.clip(out * shade + grain, 0, 1), h


def fabric(n=512, base=0x424632, seed=21, ripstop=1, grain=0.035, noise=0.045):
    """Woven ripstop cloth. Returns (colour, height)."""
    col = _c(base)
    n1 = fft_noise(n, 0.012, seed)[..., None] * noise
    n2 = fft_noise(n, 0.06, seed + 1)[..., None] * noise * 0.5
    wv = weave_height(n, 4)
    shade = ((1.0 + 0.030 * wv) * _weave(n, 4, 0.045) * _weave(n, 64, 0.11 * ripstop))[..., None]
    out = col[None, None, :] * (1.0 + n1 + n2) * shade
    g = fft_noise(n, 0.004, seed + 2)[..., None] * grain
    h = wv * 0.55 + fft_noise(n, 0.018, seed + 4) * 0.9 + fft_noise(n, 0.005, seed + 5) * 0.55
    return np.clip(out + g, 0, 1), h


def leather(n=512, base=0x7C6A49, seed=31):
    """Coyote boot leather: fine grain, creases, scuffs. Returns (colour, height)."""
    col = _c(base)
    n1 = fft_noise(n, 0.008, seed)[..., None] * 0.085
    n2 = fft_noise(n, 0.03, seed + 1)[..., None] * 0.07
    crease = fft_noise(n, 0.022, seed + 3)
    crease_d = np.clip(np.abs(crease) - 1.05, 0, 1)[..., None]
    g = fft_noise(n, 0.003, seed + 2)[..., None] * 0.045
    out = col[None, None, :] * (1.0 + n1 + n2) * (1.0 - 0.28 * crease_d) + g
    h = fft_noise(n, 0.006, seed + 8) * 0.8 + fft_noise(n, 0.02, seed + 9) * 0.7 - crease_d[..., 0] * 2.2
    return np.clip(out, 0, 1), h


def build_all(out_dir):
    os.makedirs(out_dir, exist_ok=True)
    files = {
        "camo.png": camo(),
        "fabric_olive.png": fabric(base=0x3F4433, seed=21, ripstop=1),
        "fabric_black.png": fabric(base=0x242628, seed=41, ripstop=0, grain=0.03, noise=0.05),
        "fabric_tan.png": fabric(base=0x8A7755, seed=51, ripstop=1),
        "fabric_od.png": fabric(base=0x4A4E37, seed=61, ripstop=0),
        "leather_boot.png": leather(base=0x7C6A49, seed=31),
        "rubber_black.png": fabric(base=0x1B1C1D, seed=71, ripstop=0, grain=0.025, noise=0.04),
    }
    strength = {"camo.png": 0.40, "fabric_olive.png": 0.30, "fabric_black.png": 0.28, "fabric_tan.png": 0.30,
                "fabric_od.png": 0.28, "leather_boot.png": 0.45, "rubber_black.png": 0.22}
    for name, (col, h) in files.items():
        p = os.path.join(out_dir, name)
        write_png(p, col)
        pn = os.path.join(out_dir, name[:-4] + "_n.png")
        write_png(pn, normal_map(h, strength[name]))
        print("TEX", p, col.shape, "normal", os.path.basename(pn))
    return list(files.keys())


if __name__ == "__main__":
    import sys
    build_all(sys.argv[1] if len(sys.argv) > 1 else ".")
