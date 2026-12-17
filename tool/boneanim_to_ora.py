"""Convert a Bone Anim project (.boneanim.json) into a layered OpenRaster (.ora).

Every slot becomes one layer, posed in the setup pose, in draw order.
Attachments of the "default" skin and of the skins that are active in the
editor are visible; attachments of the other skins become hidden layers placed
right above their slot, so they can be switched on and edited in Brushloom.

    python tool/boneanim_to_ora.py project.boneanim.json out.ora [--scale 3]

--scale is pixels per world unit. Default: the native resolution of the art
(largest image-pixels / attachment-size ratio), capped at 3.
Requires Pillow.
"""
import argparse
import base64
import io
import math
import zipfile
from xml.sax.saxutils import quoteattr

from PIL import Image


def trs(x, y, rot, sx=1.0, sy=1.0):
    c, s = math.cos(math.radians(rot)), math.sin(math.radians(rot))
    return (c * sx, s * sx, -s * sy, c * sy, x, y)


def mul(p, q):
    a, b, c, d, tx, ty = p
    a2, b2, c2, d2, tx2, ty2 = q
    return (a * a2 + c * b2, b * a2 + d * b2,
            a * c2 + c * d2, b * c2 + d * d2,
            a * tx2 + c * ty2 + tx, b * tx2 + d * ty2 + ty)


def apply(m, x, y):
    a, b, c, d, tx, ty = m
    return a * x + c * y + tx, b * x + d * y + ty


def invert(m):
    a, b, c, d, tx, ty = m
    det = a * d - b * c
    ia, ib, ic, id_ = d / det, -b / det, -c / det, a / det
    return (ia, ib, ic, id_, -(ia * tx + ic * ty), -(ib * tx + id_ * ty))


def decode(data_url):
    return Image.open(io.BytesIO(base64.b64decode(data_url.split(',', 1)[1]))).convert('RGBA')


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('project')
    ap.add_argument('out')
    ap.add_argument('--scale', type=float)
    ap.add_argument('--pad', type=float, default=24, help='margin in world units')
    ap.add_argument('--preview', help='also save the flattened picture as PNG')
    args = ap.parse_args()

    import json
    with open(args.project, encoding='utf-8') as f:
        p = json.load(f)

    # Bone world matrices in the setup pose (parents come first in the list,
    # but resolve recursively to be safe).
    bones = {b['name']: b for b in p['bones']}
    world = {}

    def bone_world(name):
        if name not in world:
            b = bones[name]
            local = trs(b.get('x', 0), b.get('y', 0), b.get('rot', 0), b.get('sx', 1), b.get('sy', 1))
            world[name] = mul(bone_world(b['parent']), local) if b.get('parent') else local
        return world[name]

    active = ['default'] + [s for s in p.get('active', []) if s != 'default']
    skins = {s['name']: s for s in p['skins']}
    images = {k: decode(v) for k, v in p['images'].items()}

    def visible_attachment(slot):
        att = None
        for sk in p['skins']:  # later skins win
            if sk['name'] in active and slot in sk['attachments']:
                att = sk['attachments'][slot]
        return att

    # (layer name, attachment, visible) in draw order, bottom first.
    entries = []
    for slot in p['slots']:
        name = slot['name']
        shown = visible_attachment(name)
        if shown is not None and shown.get('image') in images:
            entries.append((name, slot['bone'], shown, True))
        seen = {shown.get('image')} if shown else set()
        for sk in p['skins']:
            att = sk['attachments'].get(name)
            if not att or att.get('image') in seen or att.get('image') not in images:
                continue
            seen.add(att['image'])
            img = images[att['image']]
            if img.width <= 4 and img.height <= 4:
                continue  # placeholder (e.g. an empty 4x4 sword)
            entries.append((f'{name} [{sk["name"]}]', slot['bone'], att, False))

    # Attachment matrix: image pixel (u, v) -> world.
    placed = []
    for lname, bone, att, vis in entries:
        img = images[att['image']]
        w, h = att['w'], att['h']
        m = mul(bone_world(bone), trs(att.get('x', 0), att.get('y', 0), att.get('rot', 0),
                                      att.get('sx', 1), att.get('sy', 1)))
        m = mul(m, (w / img.width, 0, 0, h / img.height, -w / 2, -h / 2))
        placed.append((lname, img, m, vis))

    # Native resolution of the art, capped so a 30+ layer file stays light
    # enough for an iPad (every layer is a full-canvas image there).
    scale = args.scale or min(3.0, max(img.width / att['w'] for _, _, att, _ in entries
                                       for img in [images[att['image']]]))
    scale = round(scale, 3)

    xs, ys = [], []
    for _, img, m, _ in placed:
        for u, v in ((0, 0), (img.width, 0), (0, img.height), (img.width, img.height)):
            x, y = apply(m, u, v)
            xs.append(x)
            ys.append(y)
    x0, y0 = min(xs) - args.pad, min(ys) - args.pad
    W = math.ceil((max(xs) + args.pad - x0) * scale)
    H = math.ceil((max(ys) + args.pad - y0) * scale)
    to_canvas = (scale, 0, 0, scale, -x0 * scale, -y0 * scale)

    layers = []
    for lname, img, m, vis in placed:
        full = mul(to_canvas, m)
        inv = invert(full)
        # Premultiplied while resampling, so edges do not get dark fringes.
        src = img.convert('RGBa')
        out = src.transform((W, H), Image.AFFINE, (inv[0], inv[2], inv[4], inv[1], inv[3], inv[5]),
                            resample=Image.BICUBIC).convert('RGBA')
        box = out.getbbox()
        if box is None:
            continue
        layers.append((lname, out.crop(box), box[0], box[1], vis))

    merged = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    for _, im, x, y, vis in layers:
        if vis:
            merged.alpha_composite(im, (x, y))

    def png(im):
        buf = io.BytesIO()
        im.save(buf, 'PNG', optimize=True)
        return buf.getvalue()

    stack = [f'<image w="{W}" h="{H}" version="0.0.5">', '<stack>']
    files = []
    # OpenRaster lists the top layer first.
    for i, (lname, im, x, y, vis) in reversed(list(enumerate(layers))):
        src = f'data/layer{i:03d}.png'
        files.append((src, png(im)))
        stack.append(f'<layer name={quoteattr(lname)} src="{src}" x="{x}" y="{y}" opacity="1.0" '
                     f'visibility="{"visible" if vis else "hidden"}" composite-op="svg:src-over"/>')
    stack += ['</stack>', '</image>']

    thumb = merged.copy()
    thumb.thumbnail((256, 256))
    with zipfile.ZipFile(args.out, 'w') as z:
        z.writestr(zipfile.ZipInfo('mimetype'), 'image/openraster', compress_type=zipfile.ZIP_STORED)
        z.writestr('stack.xml', '\n'.join(stack), compress_type=zipfile.ZIP_DEFLATED)
        for src, data in files:
            z.writestr(src, data, compress_type=zipfile.ZIP_STORED)
        z.writestr('mergedimage.png', png(merged), compress_type=zipfile.ZIP_STORED)
        z.writestr('Thumbnails/thumbnail.png', png(thumb), compress_type=zipfile.ZIP_STORED)
    if args.preview:
        merged.save(args.preview)
    shown = sum(1 for l in layers if l[4])
    print(f'{args.out}: {W}x{H} px (scale {scale}), {len(layers)} layers, {shown} visible, '
          f'skins on: {", ".join(active)}')


if __name__ == '__main__':
    main()
