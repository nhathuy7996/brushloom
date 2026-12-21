"""Prototype: split a character from a reference image into rig-ready layers.

Pipeline (costs measured from the API's own token counts):
  1. OpenAI image edit: the character redrawn as a cut-out parts sheet
     (separate parts, hidden areas filled in, same style, transparent bg).
  2. Parts are cut from the sheet by alpha connected components (free).
  3. A cheap vision model names each part, orders them back to front and
     suggests the joint (pivot) of each.
  4. Each part is found again on the reference by masked template matching
     over scales (free), so the layers line up with the original pose.
  5. Writes an .ora (opens in Brushloom), a comparison image and a report.

Usage:
  python tool/ai_proto/proto.py REF.png [--crop x0,y0,x1,y1] [--quality high]
  python tool/ai_proto/proto.py REF.png --offline SHEET.png   # no API calls

The API key is read from the OPENAI_API_KEY environment variable or from
tool/ai_proto/.env (a line OPENAI_API_KEY=...). That file is git-ignored.
"""

from __future__ import annotations

import argparse
import base64
import io
import json
import os
import sys
import time
import urllib.error
import urllib.request
import uuid
import zipfile
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent

# Prices per 1M tokens, from developers.openai.com/api/docs/pricing
# (read 2026-12-21). Update here if they change.
PRICES = {
    "gpt-image-2.6-sunburst": {"text_in": 5.00, "image_in": 8.00, "image_out": 30.00},
    "gpt-image-2.6-flare": {"text_in": 5.00, "image_in": 8.00, "image_out": 30.00},
    "gpt-4.1-mini": {"text_in": 0.40, "image_in": 0.40, "text_out": 1.60},
    "gpt-5.6-terra": {"text_in": 2.00, "image_in": 2.00, "text_out": 12.00},
    "gpt-5.4-mini": {"text_in": 0.75, "image_in": 0.75, "text_out": 4.50},
}

IMAGE_MODEL = "gpt-image-2.6-sunburst"
VISION_MODEL = "gpt-5.6-terra"
VISION_FALLBACK = "gpt-4.1-mini"

SHEET_PROMPT = """The attached image shows a 2D cartoon game character (ignore the background, other objects, the ground shadow and any glow effects).

Make a CUT-OUT SPRITE SHEET of this exact character for 2D skeletal animation rigging:
- Separate the character into its individual rig parts: head (with ears and face), torso/body, each arm, each leg/foot, and every held prop (e.g. a weapon) as its own complete object. Use one piece per part; do not merge parts.
- Draw every part COMPLETE: fill in everything that is hidden behind other parts in the original (for example the part of the body behind an arm, the back arm behind the body, a weapon's blade or handle behind the head or hand), so each part looks right on its own when rotated around its joint.
- Keep the EXACT same art style: same outline colour and thickness, same flat colours and shading, same proportions and details. Do not redesign or beautify.
- Keep every part at the SAME SCALE and the SAME ORIENTATION as in the original image (do not rotate parts).
- Transparent background. Lay the parts out with clear empty space between them; nothing overlapping or touching, nothing touching the edges.
- No text, no labels, no grid, no shadows."""

LIST_PROMPT = """This image shows a 2D cartoon game character (ignore the background, other objects, ground shadow and glow effects).
List the separate parts an animator would cut it into for 2D skeletal rigging: head (with ears and face; keep facial features on the head), torso/body, EVERY arm (also an arm that is mostly hidden or only shows a hand holding something), each leg/foot, tail if any, and every held prop (e.g. a weapon) as its own part. Only parts of this character. Look carefully: a short stubby arm in front of the body is still an arm. Name arms and legs by depth: _front (nearer the viewer) and _back.
For each part give: "name" (short snake_case, e.g. head, body, arm_front, arm_back, leg_front, leg_back, sword), "description" (one short sentence saying where it is in the image and what it looks like, so it can be found), "z" drawing order (0 = furthest back), and its joint/pivot (where it attaches to its parent: neck, shoulder, hip, grip) as fractions of the WHOLE image: "px" from the left, "py" from the top.
Answer with JSON only: {"parts":[{"name":"head","description":"...","z":3,"px":0.5,"py":0.4}, ...]}"""

PART_PROMPT = """Keep ONLY this part of the character: {name}: {description}
Remove everything else (the rest of the character, the background, other objects, the ground shadow and glow) so it is fully transparent.
Where the {name} is hidden behind other parts ({others}), draw the hidden portion in, so the {name} is COMPLETE on its own and can be rotated around its joint for animation.
Keep the {name} at EXACTLY the same position, size and orientation in the frame as in the input image, and keep the exact same art style: same outline colour and thickness, same flat colours and shading. Do not redraw or move what is visible; only add what was hidden. Draw only the {name} itself: no features that belong to other parts (for example no face, snout or ears on a body, no hand or prop on an arm unless it is part of the arm). No text, no shadow."""

VISION_PROMPT = """Image 1 is a cartoon character. Image 2 is a cut-out sheet of its parts, each marked with a red number.
For every numbered part return: what it is (short snake_case name like head, body, arm_front, arm_back, leg_front, leg_back, sword), its drawing order "z" (0 = furthest back, higher = in front) as it appears in image 1, and its joint/pivot point where it attaches to the parent part (e.g. neck for the head, shoulder for an arm, hip for a leg, grip for a held prop), as fractions (0..1) of that part's own box: px from its left, py from its top. Mark "use": false for anything that is not a character part (stray marks, duplicates).
Answer with JSON only: {"parts":[{"id":1,"name":"head","z":3,"px":0.5,"py":0.9,"use":true}, ...]}"""


# ---------------------------------------------------------------- API calls

def api_key() -> str:
    key = os.environ.get("OPENAI_API_KEY", "").strip()
    env = HERE / ".env"
    if not key and env.exists():
        for line in env.read_text(encoding="utf-8").splitlines():
            if line.strip().startswith("OPENAI_API_KEY="):
                key = line.split("=", 1)[1].strip().strip('"').strip("'")
    if not key:
        sys.exit("No API key: set OPENAI_API_KEY or put it in tool/ai_proto/.env (see README).")
    return key


def _post(url: str, body: bytes, content_type: str, timeout: int = 600, fatal: bool = True) -> dict:
    req = urllib.request.Request(url, data=body, method="POST")
    req.add_header("Authorization", f"Bearer {api_key()}")
    req.add_header("Content-Type", content_type)
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            return json.loads(r.read())
    except urllib.error.HTTPError as e:
        msg = f"API error {e.code}: {e.read().decode('utf-8', 'replace')[:2000]}"
        if fatal:
            sys.exit(msg)
        raise RuntimeError(msg) from None


def image_edit(image_png: bytes, prompt: str, quality: str, size: str) -> tuple[Image.Image, dict]:
    boundary = uuid.uuid4().hex
    parts: list[bytes] = []

    def field(name: str, value: str) -> None:
        parts.append(f'--{boundary}\r\nContent-Disposition: form-data; name="{name}"\r\n\r\n{value}\r\n'.encode())

    for k, v in {"model": IMAGE_MODEL, "prompt": prompt, "quality": quality, "size": size,
                 "background": "transparent", "output_format": "png", "n": "1"}.items():
        field(k, v)
    parts.append(
        f'--{boundary}\r\nContent-Disposition: form-data; name="image[]"; filename="ref.png"\r\n'
        f"Content-Type: image/png\r\n\r\n".encode() + image_png + b"\r\n")
    parts.append(f"--{boundary}--\r\n".encode())
    res = _post("https://api.openai.com/v1/images/edits", b"".join(parts), f"multipart/form-data; boundary={boundary}")
    img = Image.open(io.BytesIO(base64.b64decode(res["data"][0]["b64_json"]))).convert("RGBA")
    return img, res.get("usage", {})


def vision_json(images: list[bytes], prompt: str) -> tuple[dict, dict]:
    content = [{"type": "text", "text": prompt}] + [
        {"type": "image_url", "image_url": {"url": "data:image/png;base64," + base64.b64encode(b).decode()}}
        for b in images
    ]
    return _vision(VISION_MODEL, content)


def _vision(model: str, content: list) -> tuple[dict, dict]:
    global VISION_MODEL
    body = json.dumps({
        "model": model,
        "messages": [{"role": "user", "content": content}],
        "response_format": {"type": "json_object"},
    }).encode()
    try:
        res = _post("https://api.openai.com/v1/chat/completions", body, "application/json", fatal=False)
    except RuntimeError as e:
        if model == VISION_FALLBACK:
            sys.exit(str(e))
        print(f"{model} failed ({str(e)[:120]}); using {VISION_FALLBACK}")
        VISION_MODEL = VISION_FALLBACK
        return _vision(VISION_FALLBACK, content)
    return json.loads(res["choices"][0]["message"]["content"]), res.get("usage", {})


def image_cost(usage: dict) -> float:
    p = PRICES[IMAGE_MODEL]
    d = usage.get("input_tokens_details", {})
    text_in = d.get("text_tokens", 0)
    image_in = d.get("image_tokens", usage.get("input_tokens", 0) - text_in)
    return (text_in * p["text_in"] + image_in * p["image_in"] + usage.get("output_tokens", 0) * p["image_out"]) / 1e6


def chat_cost(usage: dict) -> float:
    p = PRICES.get(VISION_MODEL, PRICES[VISION_FALLBACK])
    return (usage.get("prompt_tokens", 0) * p["text_in"] + usage.get("completion_tokens", 0) * p["text_out"]) / 1e6


# ------------------------------------------------------------ image helpers

def png_bytes(img: Image.Image) -> bytes:
    b = io.BytesIO()
    img.save(b, "PNG")
    return b.getvalue()


def key_white(img: Image.Image) -> Image.Image:
    """Sheets drawn on white (offline mode): white connected to the border
    becomes transparent, soft edges get partial alpha."""
    rgb = np.asarray(img.convert("RGB")).astype(np.float32)
    white = (rgb.min(2) > 225).astype(np.uint8)
    n, lab = cv2.connectedComponents(white, connectivity=4)
    border = set(np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))) - {0}
    bg = np.isin(lab, list(border)) & (white == 1)
    near = cv2.dilate(bg.astype(np.uint8), np.ones((5, 5), np.uint8)) > 0
    alpha = np.where(bg, 0, 255).astype(np.float32)
    edge = near & ~bg
    alpha[edge] = np.clip((250 - rgb[..., 1][edge]) / 210, 0, 1) * 255
    return Image.fromarray(np.dstack([rgb, alpha]).astype(np.uint8), "RGBA")


def cut_parts(sheet: Image.Image, min_frac: float = 0.002) -> list[dict]:
    """Parts = connected blobs of the sheet's alpha (small gaps bridged)."""
    a = np.asarray(sheet)
    alpha = a[..., 3]
    solid = (alpha > 40).astype(np.uint8)
    bridged = cv2.dilate(solid, np.ones((7, 7), np.uint8))
    n, lab, stats, _ = cv2.connectedComponentsWithStats(bridged, connectivity=8)
    total = alpha.size
    parts = []
    for i in range(1, n):
        x, y, w, h, area = stats[i]
        if area < total * min_frac:
            continue
        own = (lab == i) & (alpha > 0)
        crop = a[y:y + h, x:x + w].copy()
        crop[..., 3] = np.where(own[y:y + h, x:x + w], crop[..., 3], 0)
        parts.append({"box": (int(x), int(y), int(w), int(h)), "rgba": crop})
    parts.sort(key=lambda p: (p["box"][1] // 80, p["box"][0]))
    for k, p in enumerate(parts, 1):
        p["id"] = k
    return parts


def numbered(sheet: Image.Image, parts: list[dict]) -> Image.Image:
    im = Image.new("RGBA", sheet.size, (255, 255, 255, 255))
    im.alpha_composite(sheet)
    d = ImageDraw.Draw(im)
    try:
        font = ImageFont.truetype("arial.ttf", 40)
    except OSError:
        font = ImageFont.load_default()
    for p in parts:
        x, y, w, h = p["box"]
        d.rectangle([x, y, x + w, y + h], outline=(255, 0, 0, 255), width=3)
        d.text((x + 6, y + 2), str(p["id"]), fill=(255, 0, 0, 255), font=font)
    return im.convert("RGB")


class Target:
    """The reference prepared for matching: Lab colours and the distance to
    the nearest line (outline / edge), both at half size for speed."""

    def __init__(self, rgb: np.ndarray, factor: int = 2):
        self.factor = factor
        h, w = rgb.shape[:2]
        small = cv2.resize(rgb, (w // factor, h // factor), interpolation=cv2.INTER_AREA)
        self.lab = cv2.cvtColor(small, cv2.COLOR_RGB2LAB).astype(np.float32)
        edges = cv2.Canny(cv2.GaussianBlur(cv2.cvtColor(small, cv2.COLOR_RGB2GRAY), (3, 3), 0), 40, 110)
        dt = cv2.distanceTransform((edges == 0).astype(np.uint8), cv2.DIST_L2, 3)
        self.dt = np.minimum(dt, 8.0).astype(np.float32)  # truncated: occlusion is not punished forever


def _warp(part: np.ndarray, angle: float, scale: float) -> np.ndarray:
    h, w = part.shape[:2]
    m = cv2.getRotationMatrix2D((w / 2, h / 2), angle, scale)
    cos, sin = abs(m[0, 0]), abs(m[0, 1])
    nw, nh = int(h * sin + w * cos) + 2, int(h * cos + w * sin) + 2
    m[0, 2] += nw / 2 - w / 2
    m[1, 2] += nh / 2 - h / 2
    return cv2.warpAffine(part, m, (nw, nh), flags=cv2.INTER_AREA, borderValue=(0, 0, 0, 0))


def _score_maps(t: Target, p: np.ndarray) -> np.ndarray | None:
    """Cost at every offset (lower is better): how far the part's lines are
    from the reference's lines, plus how different its colours are."""
    alpha = p[..., 3]
    mask = (alpha > 128).astype(np.float32)
    n = mask.sum()
    if n < 25 or p.shape[0] >= t.dt.shape[0] or p.shape[1] >= t.dt.shape[1]:
        return None
    rgb = p[..., :3].copy()
    gray = cv2.cvtColor(rgb, cv2.COLOR_RGB2GRAY)
    edges = cv2.Canny(cv2.GaussianBlur(gray, (3, 3), 0), 40, 110)
    edges[cv2.erode((alpha > 128).astype(np.uint8), np.ones((3, 3), np.uint8)) == 0] = 0
    sil = (alpha > 128).astype(np.uint8)
    edges = np.maximum(edges, cv2.morphologyEx(sil, cv2.MORPH_GRADIENT, np.ones((3, 3), np.uint8)) * 255)
    e = (edges > 0).astype(np.float32)
    ne = e.sum()
    if ne < 10:
        return None
    chamfer = cv2.matchTemplate(t.dt, e, cv2.TM_CCORR) / ne  # mean distance to a reference line
    lab = cv2.cvtColor(rgb, cv2.COLOR_RGB2LAB).astype(np.float32)
    colour = cv2.matchTemplate(t.lab, lab, cv2.TM_SQDIFF, mask=cv2.merge([mask] * 3))
    colour = np.sqrt(np.maximum(colour, 0) / n) / 40.0  # ~0 same, ~1 very different
    return chamfer + 3.0 * colour


def register(t: Target, part: np.ndarray, scales, angles) -> tuple[float, int, int, float, float]:
    """Best (cost, x, y, scale, angle) of [part] on the reference, in full-size
    pixels. [part]'s top-left after rotation and scaling goes at (x, y)."""
    f = t.factor
    best = (1e9, 0, 0, 1.0, 0.0)
    for a in angles:
        for s in scales:
            p = _warp(part, a, s / f)
            cost = _score_maps(t, p)
            if cost is None:
                continue
            _, _, loc, _ = cv2.minMaxLoc(cost)
            c = float(cost[loc[1], loc[0]])
            if c < best[0]:
                best = (c, loc[0] * f, loc[1] * f, s, a)
    return best


def register_near(t: Target, part: np.ndarray, x0: int, y0: int, reach: int = 24) -> tuple[float, int, int, float, float]:
    """Small correction of a part that should already be in place at (x0, y0)."""
    f = t.factor
    best = (1e9, x0, y0, 1.0, 0.0)
    for a in (-3.0, -1.5, 0.0, 1.5, 3.0):
        for s in (0.94, 0.97, 1.0, 1.03, 1.06):
            p = _warp(part, a, s / f)
            cost = _score_maps(t, p)
            if cost is None:
                continue
            # Where the part's centre would be if left in place.
            cx = (x0 + part.shape[1] / 2) / f - p.shape[1] / 2
            cy = (y0 + part.shape[0] / 2) / f - p.shape[0] / 2
            xa, ya = int(max(0, cx - reach / f)), int(max(0, cy - reach / f))
            xb, yb = int(min(cost.shape[1], cx + reach / f + 1)), int(min(cost.shape[0], cy + reach / f + 1))
            if xb <= xa or yb <= ya:
                continue
            win = cost[ya:yb, xa:xb]
            _, _, loc, _ = cv2.minMaxLoc(win)
            c = float(win[loc[1], loc[0]])
            if c < best[0]:
                # Back to full-size, unrotated top-left for the composer.
                best = (c, (xa + loc[0]) * f, (ya + loc[1]) * f, s, a)
    return best


def keep_main(rgba: np.ndarray) -> np.ndarray:
    """Drops specks the model left around a part (keeps blobs >= 5% of the biggest)."""
    solid = (rgba[..., 3] > 40).astype(np.uint8)
    n, lab, stats, _ = cv2.connectedComponentsWithStats(cv2.dilate(solid, np.ones((5, 5), np.uint8)), connectivity=8)
    if n <= 2:
        return rgba
    big = stats[1:, cv2.CC_STAT_AREA].max()
    keep = np.isin(lab, [i for i in range(1, n) if stats[i, cv2.CC_STAT_AREA] >= big * 0.05])
    out = rgba.copy()
    out[..., 3] = np.where(keep, out[..., 3], 0)
    return out


def register_part(t: Target, part: np.ndarray, scale_hint: float | None = None) -> tuple[float, int, int, float, float]:
    # Coarse: all angles, wide scales. Then fine around the best.
    scales = np.geomspace(0.3, 2.5, 16) if scale_hint is None else scale_hint * np.geomspace(0.8, 1.25, 7)
    c, x, y, s, a = register(t, part, scales, np.arange(-180, 180, 15))
    c, x, y, s, a = register(t, part, s * np.geomspace(0.9, 1.11, 7), a + np.arange(-12, 13, 3))
    return register(t, part, s * np.array([0.97, 1.0, 1.03]), a + np.array([-1.5, 0, 1.5]))


# ------------------------------------------------------------------- .ora

def write_ora(path: Path, width: int, height: int, layers: list[tuple[str, Image.Image, bool]]) -> None:
    """layers: (name, full-canvas RGBA image, hidden_in_timelapse), bottom first."""
    merged = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    for _, im, hidden in layers:
        if not hidden:
            merged.alpha_composite(im)
    stack = ['<?xml version="1.0" encoding="UTF-8"?>',
             f'<image version="0.0.5" w="{width}" h="{height}"><stack>']
    for i, (name, _, hidden) in reversed(list(enumerate(layers))):  # top first in ORA
        vis = "hidden" if hidden else "visible"
        extra = ' brushloom:timelapse="hidden"' if hidden else ""
        stack.append(f'<layer name="{name}" src="data/layer{i}.png" x="0" y="0" opacity="1.0" '
                     f'visibility="{vis}"{extra}/>')
    stack.append("</stack></image>")
    thumb = merged.copy()
    thumb.thumbnail((256, 256))
    with zipfile.ZipFile(path, "w") as z:
        z.writestr(zipfile.ZipInfo("mimetype"), "image/openraster", compress_type=zipfile.ZIP_STORED)
        z.writestr("stack.xml", "\n".join(stack).replace("<image ", '<image xmlns:brushloom="https://brushloom.app/ora" '),
                   compress_type=zipfile.ZIP_DEFLATED)
        for i, (_, im, _) in enumerate(layers):
            z.writestr(f"data/layer{i}.png", png_bytes(im), compress_type=zipfile.ZIP_DEFLATED)
        z.writestr("mergedimage.png", png_bytes(merged), compress_type=zipfile.ZIP_DEFLATED)
        z.writestr("Thumbnails/thumbnail.png", png_bytes(thumb), compress_type=zipfile.ZIP_DEFLATED)


# ------------------------------------------------------------------- main

def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("ref")
    ap.add_argument("--crop", help="x0,y0,x1,y1 of the character in the reference")
    ap.add_argument("--quality", default="high", choices=["low", "medium", "high", "xhigh", "max"])
    ap.add_argument("--size", default="1024x1024")
    ap.add_argument("--offline", help="use this existing sheet instead of calling the image API")
    ap.add_argument("--mode", default="combo", choices=["combo", "parts", "sheet"],
                    help="parts: one call per part, kept in place (default); sheet: one call for a parts sheet")
    ap.add_argument("--sheet", help="combo mode: reuse this sheet.png instead of generating one")
    ap.add_argument("--workers", type=int, default=4, help="parallel image calls in parts mode")
    ap.add_argument("--out", default=str(HERE / "out"))
    args = ap.parse_args()

    t0 = time.time()
    out = Path(args.out) / time.strftime("%Y%m%d-%H%M%S")
    (out / "parts").mkdir(parents=True, exist_ok=True)
    report: dict = {"ref": args.ref, "image_model": IMAGE_MODEL, "quality": args.quality, "steps": {}}

    ref = Image.open(args.ref).convert("RGB")
    if args.crop:
        ref = ref.crop(tuple(int(v) for v in args.crop.split(",")))
    # Work at ~1024 px: the API's size, and enough detail for matching.
    k = 1024 / max(ref.size)
    ref = ref.resize((round(ref.width * k), round(ref.height * k)), Image.LANCZOS)
    ref.save(out / "ref.png")
    target = np.asarray(ref)

    if args.mode == "parts":
        run_parts_mode(args, ref, out, report, t0)
        return
    if args.mode == "combo":
        run_combo_mode(args, ref, out, report, t0)
        return

    # 1. Parts sheet.
    t = time.time()
    if args.offline:
        sheet = key_white(Image.open(args.offline))
        usage, cost = {}, 0.0
    else:
        sheet, usage = image_edit(png_bytes(ref), SHEET_PROMPT, args.quality, args.size)
        cost = image_cost(usage)
    sheet.save(out / "sheet.png")
    report["steps"]["sheet"] = {"seconds": round(time.time() - t, 1), "usage": usage, "usd": round(cost, 4)}

    # 2. Cut.
    parts = cut_parts(sheet)
    numbered(sheet, parts).save(out / "sheet_numbered.png")
    print(f"{len(parts)} parts on the sheet")

    # 3. Names, order, pivots.
    t = time.time()
    if args.offline:
        info = {"parts": [{"id": p["id"], "name": f"part{p['id']}", "z": p["id"], "px": 0.5, "py": 0.5, "use": True}
                          for p in parts]}
        vusage, vcost = {}, 0.0
    else:
        info, vusage = vision_json([png_bytes(ref), png_bytes(numbered(sheet, parts))], VISION_PROMPT)
        vcost = chat_cost(vusage)
    report["steps"]["label"] = {"seconds": round(time.time() - t, 1), "usage": vusage, "usd": round(vcost, 5),
                                "answer": info}
    by_id = {int(p.get("id", -1)): p for p in info.get("parts", [])}

    # 4. Put every part back where it is in the reference.
    t = time.time()
    tgt = Target(target)
    found = []
    for p in parts:
        meta = by_id.get(p["id"], {"name": f"part{p['id']}", "z": p["id"], "px": 0.5, "py": 0.5, "use": True})
        if not meta.get("use", True):
            continue
        cost, x, y, s, a = register_part(tgt, p["rgba"])
        found.append([p, meta, cost, x, y, s, a])
        print(f"  {meta.get('name')}: cost {cost:.2f} scale {s:.2f} angle {a:.0f}")
    # Parts of one sheet share a scale: retry outliers near the common one.
    if len(found) > 2:
        common = float(np.median([f[5] for f in found]))
        for f in found:
            if abs(np.log(f[5] / common)) > 0.2:
                c2 = register_part(tgt, f[0]["rgba"], scale_hint=common)
                if c2[0] < f[2] + 0.3:
                    f[2:] = list(c2)
    report["steps"]["register"] = {"seconds": round(time.time() - t, 1)}

    # 5. Layers, bottom first.
    W, H = ref.size
    layers: list[tuple[str, Image.Image, bool]] = [("reference", ref.convert("RGBA"), True)]
    rig = []
    for p, meta, score, x, y, s, a in sorted(found, key=lambda f: f[1].get("z", 0)):
        im = Image.fromarray(_warp(p["rgba"], a, s), "RGBA")
        layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        layer.paste(im, (int(x), int(y)), im)
        name = str(meta.get("name", f"part{p['id']}"))
        layers.append((name, layer, False))
        Image.fromarray(p["rgba"], "RGBA").save(out / "parts" / f"{name}.png")
        rig.append({"name": name, "z": meta.get("z"), "cost": round(float(score), 3), "scale": round(float(s), 3),
                    "angle": round(float(a), 1),
                    "x": int(x), "y": int(y), "w": im.width, "h": im.height,
                    "pivot": [round(int(x) + float(meta.get("px", 0.5)) * im.width, 1),
                              round(int(y) + float(meta.get("py", 0.5)) * im.height, 1)]})
    write_ora(out / "result.ora", W, H, layers)

    # Side by side: reference | assembled | assembled over a faded reference.
    assembled = Image.new("RGBA", (W, H), (255, 255, 255, 255))
    for _, im, hidden in layers[1:]:
        assembled.alpha_composite(im)
    overlay = Image.blend(ref.convert("RGBA"), Image.new("RGBA", (W, H), (255, 255, 255, 255)), 0.6)
    for _, im, _ in layers[1:]:
        o = im.copy()
        o.putalpha(o.getchannel("A").point(lambda v: v * 0.75))
        overlay.alpha_composite(o)
    cmp = Image.new("RGB", (W * 3 + 20, H), (40, 40, 40))
    cmp.paste(ref, (0, 0))
    cmp.paste(assembled.convert("RGB"), (W + 10, 0))
    cmp.paste(overlay.convert("RGB"), (W * 2 + 20, 0))
    cmp.save(out / "compare.png")

    total = sum(s.get("usd", 0) for s in report["steps"].values())
    report["rig"] = rig
    report["total_usd"] = round(total, 4)
    report["total_seconds"] = round(time.time() - t0, 1)
    (out / "report.json").write_text(json.dumps(report, indent=2, ensure_ascii=False), encoding="utf-8")
    print(json.dumps({"out": str(out), "parts": [(r["name"], r["cost"], r["scale"], r["angle"]) for r in rig],
                      "usd": report["total_usd"], "seconds": report["total_seconds"]}, indent=1))


def run_parts_mode(args, ref: Image.Image, out: Path, report: dict, t0: float) -> None:
    from concurrent.futures import ThreadPoolExecutor

    W, H = ref.size
    # The API works on a square here: pad (edge colour) and crop back after.
    side = max(W, H)
    pad = np.asarray(ref)
    pad = cv2.copyMakeBorder(pad, 0, side - H, 0, side - W, cv2.BORDER_REPLICATE)
    padded = png_bytes(Image.fromarray(pad))
    size = f"{side}x{side}"

    t = time.time()
    info, vusage = vision_json([png_bytes(ref)], LIST_PROMPT)
    plist = [p for p in info.get("parts", []) if p.get("name")]
    report["steps"]["list"] = {"seconds": round(time.time() - t, 1), "usage": vusage,
                               "usd": round(chat_cost(vusage), 5), "answer": info}
    print("parts:", ", ".join(p["name"] for p in plist))

    def one(p: dict):
        others = ", ".join(q["name"] for q in plist if q is not p) or "other parts"
        prompt = PART_PROMPT.format(name=p["name"], description=p.get("description", ""), others=others)
        t1 = time.time()
        img, usage = image_edit(padded, prompt, args.quality, size)
        img = img.resize((side, side), Image.LANCZOS) if img.size != (side, side) else img
        return p, img.crop((0, 0, W, H)), usage, time.time() - t1

    t = time.time()
    with ThreadPoolExecutor(max_workers=max(1, args.workers)) as ex:
        results = list(ex.map(one, plist))
    calls = []
    for p, img, usage, sec in results:
        c = image_cost(usage)
        calls.append({"part": p["name"], "seconds": round(sec, 1), "usage": usage, "usd": round(c, 4)})
        img.save(out / "parts" / f"raw_{p['name']}.png")
    report["steps"]["parts"] = {"seconds": round(time.time() - t, 1), "calls": calls,
                                "usd": round(sum(c["usd"] for c in calls), 4)}

    # Small corrections so visible edges sit exactly on the reference.
    t = time.time()
    tgt = Target(np.asarray(ref))
    layers: list[tuple[str, Image.Image, bool]] = [("reference", ref.convert("RGBA"), True)]
    rig = []
    for p, img, _, _ in sorted(results, key=lambda r: r[0].get("z", 0)):
        a = keep_main(np.asarray(img))
        ys, xs = np.nonzero(a[..., 3] > 40)
        if len(xs) == 0:
            print(f"  {p['name']}: empty result")
            continue
        x0, y0, x1, y1 = xs.min(), ys.min(), xs.max() + 1, ys.max() + 1
        crop = a[y0:y1, x0:x1]
        cost, x, y, s, ang = register_near(tgt, crop, int(x0), int(y0))
        warped = _warp(crop, ang, s)
        # register_near gives the warped top-left at half-size steps; keep centre stable.
        layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        im = Image.fromarray(warped, "RGBA")
        layer.paste(im, (int(x), int(y)), im)
        layers.append((p["name"], layer, False))
        Image.fromarray(crop, "RGBA").save(out / "parts" / f"{p['name']}.png")
        moved = float(np.hypot(x + warped.shape[1] / 2 - (x0 + crop.shape[1] / 2),
                               y + warped.shape[0] / 2 - (y0 + crop.shape[0] / 2)))
        rig.append({"name": p["name"], "z": p.get("z"), "cost": round(cost, 3), "scale": s, "angle": ang,
                    "moved_px": round(moved, 1), "pivot": [round(float(p.get("px", 0.5)) * W, 1),
                                                           round(float(p.get("py", 0.5)) * H, 1)]})
        print(f"  {p['name']}: cost {cost:.2f}, corrected by {moved:.0f}px, scale {s}, angle {ang}")
    report["steps"]["register"] = {"seconds": round(time.time() - t, 1)}
    finish(out, ref, layers, rig, report, t0)


COMBO_LIST_PROMPT = """This image shows a 2D cartoon game character (ignore the background, other objects, ground shadow and glow effects). The image is {w} x {h} pixels.
List the separate parts an animator would cut it into for 2D skeletal (cutout) rigging: head (ears and face belong to the head), torso/body, EVERY arm (also an arm that is mostly hidden or only shows a hand; a short stubby arm in front of the body is still an arm), each leg/foot, tail if any, and every held prop (a weapon is ONE part including its handle). Name arms and legs by depth: _front (nearer the viewer) and _back. Do not list the same thing twice.
For each part give:
- "name": snake_case
- "look": one short sentence describing its shape and colours as a stand-alone piece
- "box": [x0, y0, x1, y1] in pixels: the box the WHOLE part would cover in this image if nothing hid it (estimate hidden portions)
- "z": drawing order, 0 = furthest back; the part drawn in front of another has the higher z
- "pivot": [x, y] in pixels: its joint with its parent (neck, shoulder, hip, grip of a prop)
- "parent": name of the part it attaches to ("" for the body)
Answer with JSON only: {{"parts":[{{"name":"body","look":"...","box":[0,0,0,0],"z":1,"pivot":[0,0],"parent":""}}, ...]}}"""

COMBO_SHEET_PROMPT = """The attached image shows a 2D cartoon game character. Make a CUT-OUT PUPPET SPRITE SHEET of this exact character for 2D skeletal animation, with exactly these {n} separate pieces, one of each, nothing else:
{items}
Rules:
- Every piece COMPLETE and clean on its own: draw in everything hidden in the original (the back arm, the body behind the arms, the whole weapon). The body has NO arms, NO head and NO legs drawn on it; the head has no body; arms are just the arms.
- Keep every piece at the SAME SIZE as in the original and in the SAME ORIENTATION/ANGLE as in the original (if the weapon is diagonal in the original, draw it with the same diagonal angle).
- EXACT same art style: same outline colour and thickness, same flat colours and shading, same eye and face details. Do not redesign.
- Transparent background. Pieces well separated with clear empty space between them, none touching each other or the edges. No text, no labels, no shadows, no glow."""

COMBO_LABEL_PROMPT = """Image 1 is a cartoon character. Image 2 is a sprite sheet of its cut-out pieces, each marked with a red number. The expected pieces are:
{names}
Match EVERY numbered piece to one expected name (each name used once). Think about shape: legs/feet are small dark stubs at the bottom, arms are elongated skin-coloured pieces, the weapon is the long prop. For a pair (two arms or two legs) pick the one that best fits each description. Use "skip" only for a stray mark.
Answer with JSON only: {{"match":[{{"id":1,"name":"head"}}, ...]}}"""


def register_in_box(t: Target, part: np.ndarray, box, angles, reach_frac: float = 0.35):
    """Best (cost, x, y, scale, angle) of a sheet piece placed in [box]
    (where the vision model says the whole part is): scale follows the box,
    position is searched only around the box centre."""
    f = t.factor
    bx0, by0, bx1, by1 = box
    bw, bh = max(8.0, bx1 - bx0), max(8.0, by1 - by0)
    cx, cy = (bx0 + bx1) / 2, (by0 + by1) / 2
    reach = reach_frac * max(bw, bh) + 10
    best = (1e9, 0, 0, 1.0, 0.0)
    for a in angles:
        r = _warp(part, a, 1.0)
        ys, xs = np.nonzero(r[..., 3] > 40)
        if len(xs) == 0:
            continue
        rw, rh = xs.max() - xs.min() + 1, ys.max() - ys.min() + 1
        s0 = float(np.sqrt((bw / rw) * (bh / rh)))
        for s in s0 * np.array([0.8, 0.9, 1.0, 1.1, 1.25]):
            p = _warp(part, a, s / f)
            cost = _score_maps(t, p)
            if cost is None:
                continue
            # top-left (half size) that puts the piece's centre on the box centre
            ox, oy = cx / f - p.shape[1] / 2, cy / f - p.shape[0] / 2
            xa, ya = int(max(0, ox - reach / f)), int(max(0, oy - reach / f))
            xb, yb = int(min(cost.shape[1], ox + reach / f + 1)), int(min(cost.shape[0], oy + reach / f + 1))
            if xb <= xa or yb <= ya:
                continue
            win = cost[ya:yb, xa:xb]
            _, _, loc, _ = cv2.minMaxLoc(win)
            c = float(win[loc[1], loc[0]])
            # a little pull towards the box centre, so weak matches stay put
            d = np.hypot(xa + loc[0] - ox, ya + loc[1] - oy) * f / max(bw, bh)
            c += 1.5 * d
            if c < best[0]:
                best = (c, (xa + loc[0]) * f, (ya + loc[1]) * f, float(s), float(a))
    return best


def register_prior(t: Target, part: np.ndarray, box, scales, angles, weight: float = 2.0):
    """Like register() over the whole image, plus a cost for being far from
    [box]'s centre (in units of the image size)."""
    f = t.factor
    bx0, by0, bx1, by1 = (float(v) for v in box)
    cx, cy = (bx0 + bx1) / 2 / f, (by0 + by1) / 2 / f
    hh, ww = t.dt.shape
    diag = np.hypot(hh, ww)
    best = (1e9, 0, 0, 1.0, 0.0)
    for a in angles:
        for s in scales:
            p = _warp(part, float(a), float(s) / f)
            cost = _score_maps(t, p)
            if cost is None:
                continue
            yy, xx = np.mgrid[0:cost.shape[0], 0:cost.shape[1]].astype(np.float32)
            d = np.hypot(xx + p.shape[1] / 2 - cx, yy + p.shape[0] / 2 - cy) / diag
            total = cost + weight * d
            # Stay near the box: the vision model's boxes are good, chamfer alone can wander.
            reach = (0.35 * max(bx1 - bx0, by1 - by0) + 16) / f
            total[d * diag > reach] = 1e9
            _, _, loc, _ = cv2.minMaxLoc(total)
            c = float(total[loc[1], loc[0]])
            if c < best[0]:
                best = (c, loc[0] * f, loc[1] * f, float(s), float(a))
    return best


def _box_dist(placed, part: np.ndarray, box) -> float:
    _, x, y, s, a = placed
    p = _warp(part, a, s)
    px, py = x + p.shape[1] / 2, y + p.shape[0] / 2
    return float(np.hypot(px - (float(box[0]) + float(box[2])) / 2, py - (float(box[1]) + float(box[3])) / 2))


def run_combo_mode(args, ref: Image.Image, out: Path, report: dict, t0: float) -> None:
    W, H = ref.size
    refpng = png_bytes(ref)

    # 1. What the parts are and where (vision).
    t = time.time()
    info, vusage = vision_json([refpng], COMBO_LIST_PROMPT.format(w=W, h=H))
    plist = []
    seen = set()
    for p in info.get("parts", []):
        n = str(p.get("name", "")).strip()
        if n and n not in seen and isinstance(p.get("box"), list) and len(p["box"]) == 4:
            seen.add(n)
            plist.append(p)
    report["steps"]["list"] = {"seconds": round(time.time() - t, 1), "usage": vusage,
                               "usd": round(chat_cost(vusage), 5), "answer": info, "model": VISION_MODEL}
    print("parts:", ", ".join(p["name"] for p in plist))
    boxes = ref.convert("RGB").copy()
    d = ImageDraw.Draw(boxes)
    for p in plist:
        d.rectangle([float(v) for v in p["box"]], outline=(255, 0, 0), width=3)
        d.text((float(p["box"][0]) + 4, float(p["box"][1]) + 2), p["name"], fill=(255, 0, 0))
        if isinstance(p.get("pivot"), list) and len(p["pivot"]) == 2:
            x, y = (float(v) for v in p["pivot"])
            d.ellipse([x - 6, y - 6, x + 6, y + 6], outline=(0, 0, 255), width=3)
    boxes.save(out / "boxes.png")

    # 2. One puppet sheet with exactly those pieces.
    t = time.time()
    items = "\n".join(f"- {p['name']}: {p.get('look', '')}" for p in plist)
    side = max(W, H)
    pad = cv2.copyMakeBorder(np.asarray(ref), 0, side - H, 0, side - W, cv2.BORDER_REPLICATE)
    if args.sheet:
        sheet, usage = Image.open(args.sheet).convert("RGBA"), {}
    else:
        sheet, usage = image_edit(png_bytes(Image.fromarray(pad)), COMBO_SHEET_PROMPT.format(n=len(plist), items=items),
                                  args.quality, f"{side}x{side}")
    sheet.save(out / "sheet.png")
    report["steps"]["sheet"] = {"seconds": round(time.time() - t, 1), "usage": usage, "usd": round(image_cost(usage), 4)}

    # 3. Cut and match pieces to names.
    parts = cut_parts(sheet)
    num = numbered(sheet, parts)
    num.save(out / "sheet_numbered.png")
    t = time.time()
    names = [p["name"] for p in plist]
    m, musage = vision_json([refpng, png_bytes(num)], COMBO_LABEL_PROMPT.format(
        names="\n".join(f"- {p['name']}: {p.get('look', '')}" for p in plist)))
    report["steps"]["match"] = {"seconds": round(time.time() - t, 1), "usage": musage,
                                "usd": round(chat_cost(musage), 5), "answer": m}
    piece_of: dict[str, dict] = {}
    by_id = {p["id"]: p for p in parts}
    for e in m.get("match", []):
        n, i = e.get("name"), e.get("id")
        if n in names and i in by_id and n not in piece_of:
            piece_of[n] = by_id[i]
    print(f"{len(parts)} pieces on the sheet; matched: {', '.join(piece_of)}")

    # 4. Place each piece on the reference. The sheet keeps the original
    # size and angle (asked for), so search near scale 1 / angle 0 over the
    # whole image, with a soft pull towards the vision model's box.
    t = time.time()
    tgt = Target(np.asarray(ref))
    named = [(p, piece_of[p["name"]]) for p in plist if p["name"] in piece_of]
    for p in plist:
        if p["name"] not in piece_of:
            print(f"  {p['name']}: not on the sheet")
    big = sorted(named, key=lambda q: -q[1]["rgba"].shape[0] * q[1]["rgba"].shape[1])[:2]
    sc = [register_prior(tgt, q[1]["rgba"], q[0]["box"], np.geomspace(0.7, 1.4, 9), np.arange(-8, 9, 4))[3] for q in big]
    common = float(np.median(sc)) if sc else 1.0
    print(f"  common scale {common:.2f}")
    placed = {}
    for p, piece in named:
        rgba = piece["rgba"]
        r = register_prior(tgt, rgba, p["box"], common * np.geomspace(0.88, 1.13, 5), np.arange(-12, 13, 4))
        r = register_prior(tgt, rgba, p["box"], r[3] * np.array([0.97, 1.0, 1.03]), r[4] + np.array([-2.0, 0, 2]))
        placed[p["name"]] = r
    # Pairs (arm_front/arm_back, leg_front/leg_back): swap if the other one's box fits better.
    for p, piece in named:
        n = p["name"]
        if n.endswith("_front"):
            o = n[:-6] + "_back"
            if o in placed:
                po = next(q for q, _ in named if q["name"] == o)
                cur = _box_dist(placed[n], piece_of[n]["rgba"], p["box"]) + _box_dist(placed[o], piece_of[o]["rgba"], po["box"])
                sw = _box_dist(placed[n], piece_of[n]["rgba"], po["box"]) + _box_dist(placed[o], piece_of[o]["rgba"], p["box"])
                if sw < cur * 0.7:
                    print(f"  swapping {n} and {o}")
                    piece_of[n], piece_of[o] = piece_of[o], piece_of[n]
                    placed[n], placed[o] = placed[o], placed[n]
    layers: list[tuple[str, Image.Image, bool]] = [("reference", ref.convert("RGBA"), True)]
    rig = []
    for p in sorted(plist, key=lambda q: float(q.get("z", 0))):
        if p["name"] not in placed:
            continue
        c, x, y, s, a = placed[p["name"]]
        rgba = piece_of[p["name"]]["rgba"]
        im = Image.fromarray(_warp(rgba, a, s), "RGBA")
        layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        layer.paste(im, (int(x), int(y)), im)
        layers.append((p["name"], layer, False))
        Image.fromarray(rgba, "RGBA").save(out / "parts" / f"{p['name']}.png")
        rig.append({"name": p["name"], "z": p.get("z"), "parent": p.get("parent", ""), "cost": round(c, 3),
                    "scale": round(s, 3), "angle": round(a, 1), "pivot": p.get("pivot")})
        print(f"  {p['name']}: cost {c:.2f} scale {s:.2f} angle {a:.0f}")
    report["steps"]["register"] = {"seconds": round(time.time() - t, 1)}
    finish(out, ref, layers, rig, report, t0, reorder=True)


def order_by_occlusion(ref_rgb: np.ndarray, layers: list[tuple[str, Image.Image, bool]], hint: dict[str, float]):
    """Back-to-front order from the reference itself: where two layers
    overlap, the one whose colours match the reference there is in front."""
    lab = cv2.cvtColor(ref_rgb, cv2.COLOR_RGB2LAB).astype(np.float32)
    arrs = {n: np.asarray(im) for n, im, _ in layers}
    names = list(arrs)
    wins = {n: 0.0 for n in names}
    pairs = []
    for i, a in enumerate(names):
        for b in names[i + 1:]:
            ma = arrs[a][..., 3] > 200
            mb = arrs[b][..., 3] > 200
            both = ma & mb
            if both.sum() < 150:
                continue
            la = cv2.cvtColor(arrs[a][..., :3], cv2.COLOR_RGB2LAB).astype(np.float32)
            lb = cv2.cvtColor(arrs[b][..., :3], cv2.COLOR_RGB2LAB).astype(np.float32)
            ea = float(np.linalg.norm(la[both] - lab[both], axis=1).mean())
            eb = float(np.linalg.norm(lb[both] - lab[both], axis=1).mean())
            front, back = (a, b) if ea < eb else (b, a)
            margin = abs(ea - eb)
            pairs.append((front, back, round(margin, 1), int(both.sum())))
            wins[front] += 1
            wins[back] -= 1
    order = sorted(names, key=lambda n: (wins[n], hint.get(n, 0)))
    return order, pairs


def finish(out: Path, ref: Image.Image, layers, rig, report: dict, t0: float, reorder: bool = True) -> None:
    W, H = ref.size
    if reorder:
        layers = _reorder(ref, layers, rig, report)
    _finish(out, ref, layers, rig, report, t0)


def _reorder(ref, layers, rig, report):
    W, H = ref.size
    hint = {r["name"]: float(r.get("z") or 0) for r in rig}
    order, pairs = order_by_occlusion(np.asarray(ref), layers[1:], hint)
    report["occlusion"] = [{"front": f, "back": b, "colour_margin": m, "overlap_px": n} for f, b, m, n in pairs]
    by_name = {n: (n, im, h) for n, im, h in layers[1:]}
    layers = layers[:1] + [by_name[n] for n in order]
    report["order_back_to_front"] = order
    print("order (back to front):", " < ".join(order))
    return layers


def _finish(out: Path, ref: Image.Image, layers, rig, report: dict, t0: float) -> None:
    W, H = ref.size
    write_ora(out / "result.ora", W, H, layers)
    assembled = Image.new("RGBA", (W, H), (255, 255, 255, 255))
    for _, im, _ in layers[1:]:
        assembled.alpha_composite(im)
    overlay = Image.blend(ref.convert("RGBA"), Image.new("RGBA", (W, H), (255, 255, 255, 255)), 0.6)
    for _, im, _ in layers[1:]:
        o = im.copy()
        o.putalpha(o.getchannel("A").point(lambda v: int(v * 0.75)))
        overlay.alpha_composite(o)
    # Exploded view: every layer on its own, to judge the filled-in parts.
    n = max(1, len(layers) - 1)
    cols = min(4, n)
    rows = (n + cols - 1) // cols
    th = 300
    tw = round(W * th / H)
    exploded = Image.new("RGB", (cols * (tw + 10), rows * (th + 10)), (200, 200, 205))
    for i, (name, im, _) in enumerate(layers[1:]):
        box = im.getbbox() or (0, 0, W, H)
        c = im.crop(box)
        c.thumbnail((tw, th))
        bg = Image.new("RGBA", (tw, th), (235, 235, 240, 255))
        bg.alpha_composite(c, ((tw - c.width) // 2, (th - c.height) // 2))
        ImageDraw.Draw(bg).text((6, 4), name, fill=(200, 0, 0, 255))
        exploded.paste(bg.convert("RGB"), ((i % cols) * (tw + 10), (i // cols) * (th + 10)))
    exploded.save(out / "exploded.png")
    cmp = Image.new("RGB", (W * 3 + 20, H), (40, 40, 40))
    cmp.paste(ref, (0, 0))
    cmp.paste(assembled.convert("RGB"), (W + 10, 0))
    cmp.paste(overlay.convert("RGB"), (W * 2 + 20, 0))
    cmp.save(out / "compare.png")
    total = sum(s.get("usd", 0) for s in report["steps"].values())
    report["rig"] = rig
    report["total_usd"] = round(total, 4)
    report["total_seconds"] = round(time.time() - t0, 1)
    (out / "report.json").write_text(json.dumps(report, indent=2, ensure_ascii=False), encoding="utf-8")
    print(json.dumps({"out": str(out), "usd": report["total_usd"], "seconds": report["total_seconds"]}, indent=1))


if __name__ == "__main__":
    main()
