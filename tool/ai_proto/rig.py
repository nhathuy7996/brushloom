"""Prototype, rig direction: reference image -> puppet kit on a template skeleton.

  1. Vision: what kind of character (humanoid / chibi / quadruped) and the
     pieces of that type's template, plus extras (cape, weapon, tail...).
  2. One image edit: a puppet sheet of exactly those pieces in a NEUTRAL
     rest pose (limbs hanging straight down, weapon horizontal), hidden
     areas drawn in.
  3. Pieces cut by alpha; vision names them and marks each joint on the
     sheet (pixels).
  4. Pieces are assembled by joints on the template skeleton (no matching
     against the reference pose), a test pose is rendered to show the joints
     work, and .ora + rig.json are written.

Usage:
  python tool/ai_proto/rig.py REF.png [--quality high] [--sheet old/sheet.png]
"""

from __future__ import annotations

import argparse
import json
import math
import os
import sys
import time
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
import proto  # noqa: E402
from proto import chat_cost, cut_parts, image_cost, image_edit, numbered, png_bytes, vision_json, write_ora  # noqa: E402

# Template skeletons. Each bone: parent, the parent's joint it hangs from,
# and its own far joint (for its children). Order is back-to-front drawing.
TEMPLATES = {
    "humanoid": {
        "bones": [
            # name, parent, attach (joint on the parent), far joint name or None
            ("upper_arm_back", "torso", "shoulder_back", "elbow"),
            ("forearm_back", "upper_arm_back", "elbow", "hand"),
            ("thigh_back", "torso", "hip_back", "knee"),
            ("shin_back", "thigh_back", "knee", None),
            ("torso", None, None, None),
            ("thigh_front", "torso", "hip_front", "knee"),
            ("shin_front", "thigh_front", "knee", None),
            ("head", "torso", "neck", None),
            ("upper_arm_front", "torso", "shoulder_front", "elbow"),
            ("forearm_front", "upper_arm_front", "elbow", "hand"),
        ],
        "torso_joints": ["neck", "shoulder_front", "shoulder_back", "hip_front", "hip_back"],
        "pieces": """- head: the head with hair, ears, face and any hat; a short neck stub at the bottom.
- torso: chest, belly and hips in one piece (shirt, belt, the top of the trousers or skirt), with NO arms, NO head and NO legs; the shoulders and hips simply end in the clothing.
- upper_arm_front / upper_arm_back: shoulder to elbow (sleeve or shoulder armour included), hanging straight down.
- forearm_front / forearm_back: elbow to fingertips, the hand included, hanging straight down; the hand is EMPTY (holding nothing), loosely closed.
- thigh_front / thigh_back: hip to knee (trouser leg), hanging straight down.
- shin_front / shin_back: knee to sole, the foot/boot included, standing straight down.""",
    },
    "chibi": {
        "bones": [
            ("arm_back", "body", "shoulder_back", "hand"),
            ("leg_back", "body", "hip_back", None),
            ("body", None, None, None),
            ("leg_front", "body", "hip_front", None),
            ("head", "body", "neck", None),
            ("arm_front", "body", "shoulder_front", "hand"),
        ],
        "torso_joints": ["neck", "shoulder_front", "shoulder_back", "hip_front", "hip_back"],
        "pieces": """- head: the whole head with ears and face.
- body: the body with NO arms, NO head and NO legs.
- arm_front / arm_back: each whole arm with its hand (hand EMPTY), hanging straight down.
- leg_front / leg_back: each whole leg/foot, standing straight down.""",
    },
}
ROOT = {"humanoid": "torso", "chibi": "body"}
VIEWS = ("side", "front")

VIEW_RULES = {
    "side": """- VIEW: SIDE VIEW for a side-scrolling 2D game. The character faces RIGHT: head in profile or a slight 3/4 turn to the right with the eyes looking right, torso turned to the right, feet/boots pointing RIGHT. Redraw the design for this angle; the reference image is only a guide to the design and style, NOT to the angle or pose.
- The *_front limbs are the near ones, the *_back limbs the far ones (the far ones may be a touch darker).
- A weapon lies HORIZONTAL with its grip on the LEFT and the blade/tip pointing RIGHT.""",
    "front": """- VIEW: FRONT VIEW for a 2D game. The character faces the viewer: face looking at the viewer (straight on or a very slight 3/4), torso facing the viewer, feet/boots pointing toward the viewer (toes slightly outward). Redraw the design for this angle; the reference image is only a guide to the design and style, NOT to the angle or pose.
- Left and right limbs are mirror pairs: *_left goes on the LEFT side of the image, *_right on the RIGHT side of the image.
- A weapon stands VERTICAL with its grip at the TOP and the blade/tip pointing DOWN.""",
}


def _ren(x):
    return x.replace("_front", "_right").replace("_back", "_left") if isinstance(x, str) else x


def template(kind: str, view: str) -> dict:
    t = TEMPLATES[kind]
    if view == "side":
        return t
    root = ROOT[kind]
    bones = [tuple(_ren(v) for v in b) for b in t["bones"]]
    legs = [b for b in bones if b[0].startswith(("thigh", "shin", "leg"))]
    arms = [b for b in bones if b[0].startswith(("upper_arm", "forearm", "arm"))]
    rest = [b for b in bones if b not in legs and b not in arms]
    bones = legs + [b for b in rest if b[0] == root] + [b for b in rest if b[0] != root] + arms
    return {"bones": bones, "torso_joints": [_ren(j) for j in t["torso_joints"]], "pieces": _ren(t["pieces"])}

CLASSIFY_PROMPT = """This image shows a game character (ignore background, ground shadow and effects).
1. "type": "humanoid" (normal human-like proportions, arms and legs long enough to bend at elbow and knee) or "chibi" (very short stubby limbs that do not bend).
2. "extras": separate pieces OUTSIDE the template, each with "name" (snake_case: weapon, shield, cape, tail, wings...), "look" (short description of shape and colours), "attach" (one of: hand_front, hand_back, neck, torso, hip) and "layer" ("back" = behind everything, "front" = in front of the body).
   A held weapon attaches to the hand that holds it. A cape attaches to the neck with layer "back". Do not list body parts, clothes worn on the body, or things that are part of the head (hair, hats).
3. "palette": a short sentence about the art style (line weight, shading, colours).
Answer with JSON only: {"type":"humanoid","palette":"...","extras":[{"name":"weapon","look":"...","attach":"hand_back","layer":"front"}]}"""

SHEET_PROMPT = """The attached image shows a game character. Make a CUT-OUT PUPPET PARTS SHEET of this exact character for 2D skeletal animation (like Spine), with exactly these separate pieces, one of each, nothing else:
{pieces}
{extras}
Rules:
{view_rules}
- NEUTRAL REST POSE, not the pose of the original: every limb piece hangs straight down (its joint at the top); the head and torso upright; a cape hangs flat and straight with its attached edge at the top.
- Draw every piece COMPLETE, including everything hidden in the original. At joint ends, extend the piece's OWN material a little (more sleeve, more trouser, more skin, rounded) so it can rotate without a gap. Never draw grey or flat-coloured joint caps, discs or sockets; nothing that is not part of the costume.
- EXACT same art style: {palette} Same outline, colours, shading and costume details as the original. Do not redesign.
- Keep the character's proportions: pieces at the same scale relative to each other.
- Transparent background. Pieces laid out in a grid with clear empty space between them, none touching each other or the edges. No text, no labels, no shadows, no glow."""

JOINTS_PROMPT = """This is a sprite sheet ({w} x {h} pixels) of a character's cut-out puppet pieces, each in a red numbered box. Expected pieces: {names}.
For EVERY numbered piece answer its "name" (one of the expected names, each used once; "skip" for a stray mark) and its joints as PIXEL coordinates on this sheet image:
{rules}
Put every joint where the rotation centre should be: inside the piece, at the middle of the joint's rounded end, not on the outline.
Answer with JSON only: {{"pieces":[{{"id":1,"name":"...","joints":{{"pivot":[x,y], ...}}}}, ...]}}"""


def joint_rules(t: dict, root: str, view: str, extras: list[dict]) -> str:
    side = "front = nearer the viewer" if view == "side" else "_left/_right = the LEFT/RIGHT side of the image"
    lines = [f"- {root}: " + ", ".join(f'"{j}"' for j in t["torso_joints"])
             + f" (neck = where the head joins; shoulder_* = shoulder sockets; hip_* = where the legs join; {side})"]
    for name, parent, attach, far in t["bones"]:
        if parent is None:
            continue
        j = '"pivot" (where it joins its parent: ' + attach.split("_")[0] + ")"
        if far:
            j += f', "{far}" (its far joint: {"wrist/hand centre where a held object goes" if far == "hand" else far})'
        lines.append(f"- {name}: {j}")
    for e in extras:
        lines.append(f'- {e["name"]}: "pivot" (where it is held or attached: the middle of the grip for a weapon, the top centre for a cape)')
    return "\n".join(lines)


def snap_inside(rgba: np.ndarray, x: float, y: float) -> tuple[float, float]:
    """Moves a joint onto the nearest opaque pixel of the piece (local coords)."""
    a = rgba[..., 3] > 128
    h, w = a.shape
    xi, yi = int(round(min(max(x, 0), w - 1))), int(round(min(max(y, 0), h - 1)))
    if a[yi, xi]:
        return float(xi), float(yi)
    ys, xs = np.nonzero(a)
    if len(xs) == 0:
        return x, y
    k = int(np.argmin((xs - x) ** 2 + (ys - y) ** 2))
    return float(xs[k]), float(ys[k])


def affine_about(px: float, py: float, deg: float) -> np.ndarray:
    m = cv2.getRotationMatrix2D((px, py), deg, 1.0)
    return np.vstack([m, [0, 0, 1]])


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("ref")
    ap.add_argument("--quality", default="high")
    ap.add_argument("--sheet", help="reuse the sheets of an earlier run: its output folder (plan.json, side/, front/)")
    ap.add_argument("--out", default=str(proto.HERE / "out"))
    ap.add_argument("--dir", help="write into exactly this folder (the server uses this)")
    ap.add_argument("--views", default=",".join(VIEWS), help="comma list of: " + ", ".join(VIEWS))
    args = ap.parse_args()

    t0 = time.time()
    out = Path(args.dir) if args.dir else Path(args.out) / ("rig-" + time.strftime("%Y%m%d-%H%M%S") + f"-{os.getpid()}")
    views = [v for v in args.views.split(",") if v in VIEWS] or list(VIEWS)
    out.mkdir(parents=True, exist_ok=True)
    report: dict = {"ref": args.ref, "image_model": proto.IMAGE_MODEL, "vision_model": proto.VISION_MODEL,
                    "quality": args.quality, "steps": {}}
    ref = Image.open(args.ref).convert("RGB")
    k = 1024 / max(ref.size)
    ref = ref.resize((round(ref.width * k), round(ref.height * k)), Image.LANCZOS)
    ref.save(out / "ref.png")

    # 1. Plan.
    plan_file = Path(args.sheet) / "plan.json" if args.sheet else None
    if plan_file and plan_file.exists():
        plan = json.loads(plan_file.read_text(encoding="utf-8"))
        report["steps"]["classify"] = {"reused": str(plan_file), "usd": 0}
    else:
        t = time.time()
        plan, u = vision_json([png_bytes(ref)], CLASSIFY_PROMPT)
        report["steps"]["classify"] = {"seconds": round(time.time() - t, 1), "usage": u, "usd": round(chat_cost(u), 5)}
    kind = plan.get("type") if plan.get("type") in TEMPLATES else "humanoid"
    extras = [e for e in plan.get("extras", []) if e.get("name")]
    (out / "plan.json").write_text(json.dumps(plan, indent=2, ensure_ascii=False), encoding="utf-8")
    tpl = TEMPLATES[kind]
    names = [b[0] for b in tpl["bones"]] + [e["name"] for e in extras]
    print(f"type {kind}; pieces: {', '.join(names)}")

    sheet_arg = {}
    if args.sheet:
        for v in VIEWS:
            f = Path(args.sheet) / v / "sheet.png"
            if f.exists():
                sheet_arg[v] = f
    base_report = report
    root_out = out

    def build(view: str) -> None:
        out = root_out / view
        (out / "parts").mkdir(parents=True, exist_ok=True)
        report = {**base_report, "view": view, "steps": dict(base_report["steps"])}
        tpl = template(kind, view)
        names = [b[0] for b in tpl["bones"]] + [e["name"] for e in extras]
        print(f"[{view}] pieces: {', '.join(names)}")
        sheet_file = sheet_arg.get(view)
        # 2. Sheet.
        t = time.time()
        if sheet_file:
            sheet, usage = Image.open(sheet_file).convert("RGBA"), {}
        else:
            ex = "\n".join(f"- {e['name']}: {e.get('look', '')}" for e in extras)
            prompt = SHEET_PROMPT.format(pieces=tpl["pieces"], extras=ex, view_rules=VIEW_RULES[view],
                                         palette=plan.get("palette", ""))
            size = "1024x1536" if kind == "humanoid" else "1024x1024"
            sheet, usage = image_edit(png_bytes(ref), prompt, args.quality, size)
        sheet.save(out / "sheet.png")
        report["steps"]["sheet"] = {"seconds": round(time.time() - t, 1), "usage": usage, "usd": round(image_cost(usage), 4)}

        # 3. Cut, name, joints.
        parts = cut_parts(sheet)
        num = numbered(sheet, parts)
        num.save(out / "sheet_numbered.png")
        t = time.time()
        ans, u = vision_json([png_bytes(num)], JOINTS_PROMPT.format(
            w=sheet.width, h=sheet.height, names=", ".join(names), rules=joint_rules(tpl, ROOT[kind], view, extras)))
        report["steps"]["joints"] = {"seconds": round(time.time() - t, 1), "usage": u, "usd": round(chat_cost(u), 5),
                                     "answer": ans}
        by_id = {p["id"]: p for p in parts}
        pieces: dict[str, dict] = {}
        for e in ans.get("pieces", []):
            n, i = e.get("name"), e.get("id")
            if n in names and i in by_id and n not in pieces:
                p = by_id[i]
                x0, y0 = p["box"][0], p["box"][1]
                joints = {}
                for jn, v in (e.get("joints") or {}).items():
                    if isinstance(v, list) and len(v) == 2:
                        joints[jn] = snap_inside(p["rgba"], float(v[0]) - x0, float(v[1]) - y0)
                pieces[n] = {"rgba": p["rgba"], "joints": joints}
                Image.fromarray(p["rgba"], "RGBA").save(out / "parts" / f"{n}.png")
        missing = [n for n in names if n not in pieces]
        print("matched:", ", ".join(pieces), "| missing:", ", ".join(missing) or "none")

        # Joints drawn on the sheet, to check them by eye.
        jimg = num.copy()
        d = ImageDraw.Draw(jimg)
        for p in parts:
            for e in ans.get("pieces", []):
                if e.get("id") == p["id"] and e.get("name") in pieces:
                    for jn, (x, y) in pieces[e["name"]]["joints"].items():
                        gx, gy = x + p["box"][0], y + p["box"][1]
                        d.ellipse([gx - 7, gy - 7, gx + 7, gy + 7], outline=(0, 90, 255), width=3)
                        d.text((gx + 9, gy - 6), jn, fill=(0, 90, 255))
        jimg.save(out / "joints.png")

        # 4. Assemble on the skeleton: every piece's pivot on its parent's joint.
        root = ROOT[kind]
        if root not in pieces:
            print(f"[{view}] no torso/body piece: cannot assemble")
            return
        CW, CH = 2400, 3000
        origin = {root: (CW / 2 - pieces[root]["rgba"].shape[1] / 2, CH / 2 - pieces[root]["rgba"].shape[0] / 2)}

        def joint_world(name: str, joint: str):
            j = pieces[name]["joints"].get(joint)
            if j is None:
                return None
            ox, oy = origin[name]
            return ox + j[0], oy + j[1]

        bones = {}  # name -> (parent, pivot world)
        bones[root] = (None, joint_world(root, "neck") or (CW / 2, CH / 2))
        order = [b for b in tpl["bones"]]
        for name, parent, attach, far in order:
            if parent is None or name not in pieces or parent not in origin:
                continue
            anchor = joint_world(parent, attach)
            if anchor is None:
                # fallback: guess from the parent's box
                ph, pw = pieces[parent]["rgba"].shape[:2]
                ox, oy = origin[parent]
                side = 0.3 if ("front" in attach or "left" in attach) else 0.7
                anchor = (ox + pw * side, oy + (ph * 0.1 if attach in ("neck",) or attach.startswith("shoulder")
                                                else ph * 0.9 if attach.startswith("hip") else ph * 0.95))
            pv = pieces[name]["joints"].get("pivot")
            if pv is None:
                pv = (pieces[name]["rgba"].shape[1] / 2, 6.0)
            origin[name] = (anchor[0] - pv[0], anchor[1] - pv[1])
            bones[name] = (parent, anchor)
        for e in extras:
            n = e["name"]
            if n not in pieces:
                continue
            att = e.get("attach", "torso")
            rn = (lambda x: x) if view == "side" else _ren
            host = {"hand_front": (rn("forearm_front" if kind == "humanoid" else "arm_front"), "hand"),
                    "hand_back": (rn("forearm_back" if kind == "humanoid" else "arm_back"), "hand"),
                    "neck": (root, "neck"), "torso": (root, "neck"),
                    "hip": (root, rn("hip_front"))}.get(att, (root, "neck"))
            if host[0] not in origin:
                host = (root, "neck")
            anchor = joint_world(*host) or joint_world(root, "neck") or (CW / 2, CH / 2)
            pv = pieces[n]["joints"].get("pivot") or (pieces[n]["rgba"].shape[1] / 2, pieces[n]["rgba"].shape[0] / 2)
            origin[n] = (anchor[0] - pv[0], anchor[1] - pv[1])
            bones[n] = (host[0], anchor)

        # Drawing order: back extras, template order, front extras (a held prop just under its hand).
        draw = [e["name"] for e in extras if e.get("layer") == "back" and e["name"] in origin]
        held = {}
        for e in extras:
            if e.get("layer") != "back" and e["name"] in origin:
                held.setdefault(bones[e["name"]][0], []).append(e["name"])
        for name, *_ in tpl["bones"]:
            if name in origin:
                mine = held.pop(name, [])
                under_hand = name.startswith(("forearm", "arm"))
                draw += mine if under_hand else []
                draw.append(name)
                draw += [] if under_hand else mine
        for rest in held.values():
            draw += rest

        def render(angles: dict[str, float]) -> tuple[Image.Image, dict]:
            world = {}

            def m_of(n):
                if n in world:
                    return world[n]
                parent, pivot = bones.get(n, (None, None))
                local = affine_about(pivot[0], pivot[1], -angles.get(n, 0.0)) if pivot else np.eye(3)
                world[n] = (m_of(parent) if parent else np.eye(3)) @ local
                return world[n]

            canvas = np.zeros((CH, CW, 4), np.float32)
            for n in draw:
                rgba = pieces[n]["rgba"]
                ox, oy = origin[n]
                m = m_of(n) @ np.array([[1, 0, ox], [0, 1, oy], [0, 0, 1]], np.float64)
                layer = cv2.warpAffine(rgba, m[:2], (CW, CH), flags=cv2.INTER_LINEAR, borderValue=(0, 0, 0, 0))
                a = layer[..., 3:4].astype(np.float32) / 255
                canvas[..., :3] = layer[..., :3] * a + canvas[..., :3] * (1 - a)
                canvas[..., 3:4] = a * 255 + canvas[..., 3:4] * (1 - a)
            return Image.fromarray(canvas.clip(0, 255).astype(np.uint8), "RGBA"), world

        rest, _ = render({})
        bbox = rest.getbbox()
        pad = 160
        crop = (max(0, bbox[0] - pad), max(0, bbox[1] - pad), min(CW, bbox[2] + pad), min(CH, bbox[3] + pad))
        W, H = crop[2] - crop[0], crop[3] - crop[1]

        # Test pose: arms swing, a step, head tilt (degrees, positive = counter-clockwise on screen).
        sgn = -1  # side view faces right; positive angles swing a hanging limb to the LEFT
        pose = {"head": 8 * sgn,
                "upper_arm_front": 70 * sgn, "forearm_front": 40 * sgn, "arm_front": 80 * sgn,
                "upper_arm_back": -35 * sgn, "forearm_back": 25 * sgn, "arm_back": -40 * sgn,
                "thigh_front": 30 * sgn, "shin_front": -35 * sgn, "leg_front": 25 * sgn,
                "thigh_back": -20 * sgn, "shin_back": -15 * sgn, "leg_back": -20 * sgn}
        if view == "front":  # arms out to the sides, a wide stance, head tilt
            pose = {"head": 6, "upper_arm_left": 60, "forearm_left": 35, "arm_left": 70,
                    "upper_arm_right": -75, "forearm_right": -30, "arm_right": -80,
                    "thigh_left": 14, "shin_left": -8, "leg_left": 12,
                    "thigh_right": -14, "shin_right": 8, "leg_right": -12}
        posed, _ = render(pose)
        skel = rest.copy()
        d = ImageDraw.Draw(skel)
        for n, (parent, pv) in bones.items():
            if pv is None:
                continue
            d.ellipse([pv[0] - 9, pv[1] - 9, pv[0] + 9, pv[1] + 9], fill=(0, 90, 255, 255))
            if parent and parent in bones and bones[parent][1]:
                pp = bones[parent][1]
                d.line([pp, pv], fill=(0, 90, 255, 255), width=4)

        def on_white(im: Image.Image) -> Image.Image:
            bg = Image.new("RGBA", im.size, (255, 255, 255, 255))
            bg.alpha_composite(im)
            return bg.convert("RGB")

        th = 900
        tiles = [ref.convert("RGB")] + [on_white(im.crop(crop)) for im in (rest, skel, posed)]
        tiles = [im.resize((round(im.width * th / im.height), th), Image.LANCZOS) for im in tiles]
        sheet_cmp = Image.new("RGB", (sum(t.width for t in tiles) + 10 * 3, th), (40, 40, 40))
        x = 0
        for tile in tiles:
            sheet_cmp.paste(tile, (x, 0))
            x += tile.width + 10
        sheet_cmp.save(out / "compare.png")
        rest.crop(crop).save(out / "preview.png")
        pb = posed.getbbox() or crop
        posed.crop((max(0, pb[0] - 40), max(0, pb[1] - 40), min(CW, pb[2] + 40), min(CH, pb[3] + 40))).save(out / "pose.png")

        # .ora (rest pose) + rig.json (bones in .ora pixel coordinates).
        layers = []
        for n in draw:
            rgba = pieces[n]["rgba"]
            ox, oy = origin[n]
            im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
            pim = Image.fromarray(rgba, "RGBA")
            im.paste(pim, (int(round(ox - crop[0])), int(round(oy - crop[1]))), pim)
            layers.append((n, im, False))
        write_ora(out / "result.ora", W, H, layers)
        rig = {"type": kind, "width": W, "height": H, "draw_order": draw,
               "bones": [{"name": n, "parent": p, "pivot": [round(v[0] - crop[0], 1), round(v[1] - crop[1], 1)] if v else None}
                         for n, (p, v) in bones.items()]}
        (out / "rig.json").write_text(json.dumps(rig, indent=2), encoding="utf-8")

        report["missing"] = missing
        report["total_usd"] = round(sum(s.get("usd", 0) for k_, s in report["steps"].items() if k_ != "classify"), 4)
        report["total_seconds"] = round(time.time() - t0, 1)
        (out / "report.json").write_text(json.dumps(report, indent=2, ensure_ascii=False), encoding="utf-8")
        print(json.dumps({"out": str(out), "usd": report["total_usd"], "seconds": report["total_seconds"]}, indent=1))


    from concurrent.futures import ThreadPoolExecutor
    failed = []
    with ThreadPoolExecutor(max_workers=len(views)) as ex:
        futures = {v: ex.submit(build, v) for v in views}
        for v, f in futures.items():
            try:
                f.result()
            except Exception as e:  # one view failing must not lose the other
                failed.append(v)
                print(f"[{v}] failed: {e!r}", file=sys.stderr)
    # Both choices side by side.
    tiles = []
    for v in VIEWS:
        c = root_out / v / "compare.png"
        if c.exists():
            im = Image.open(c)
            tiles.append(im.resize((round(im.width * 700 / im.height), 700)))
    if tiles:
        both = Image.new("RGB", (max(t.width for t in tiles), sum(t.height for t in tiles) + 20), (40, 40, 40))
        y = 0
        for t in tiles:
            both.paste(t, (0, y))
            y += t.height + 20
        both.save(root_out / "choices.png")
    total = sum(json.loads((root_out / v / "report.json").read_text(encoding="utf-8"))["total_usd"]
                for v in VIEWS if (root_out / v / "report.json").exists()) + base_report["steps"]["classify"].get("usd", 0)
    summary = {"out": str(root_out), "views": [v for v in views if (root_out / v / "result.ora").exists()],
               "failed": failed, "usd": round(total, 4), "seconds": round(time.time() - t0, 1)}
    (root_out / "summary.json").write_text(json.dumps(summary, indent=2), encoding="utf-8")
    print(json.dumps(summary))
    if not summary["views"]:
        sys.exit(2)

if __name__ == "__main__":
    main()
