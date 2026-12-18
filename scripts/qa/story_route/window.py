#!/usr/bin/env python3
"""Drive the shipped Story from Hub through the first real portal using X11 keys."""
import argparse
from pathlib import Path
import re
import runpy
import sys
import time

CTRL, F3, ENTER, SPACE = 0xffe3, 0xffc0, 0xff0d, 0x20
D, E, P, BACK = ord("d"), ord("e"), ord("p"), 0xff08
GOLD = b"\xff\xc7\x67"
IVORY = b"\xf6\xf5\xdc"
PAPER = (17, 27, 43)


def poll(get, description, timeout=4):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        if (value := get()) is not None:
            return value
        time.sleep(.005)
    raise AssertionError(description)


def actor(grab, region):
    # The native ivory tunic directly beneath Linh's gold belt excludes
    # the radio, lock, portal glow, echo and golden HUD decorations.
    left, top, right, _bottom = region
    pic = grab(region).convert("RGB")
    w, h = pic.size
    data = pic.tobytes()
    xs, ys = [], []
    for match in re.finditer(GOLD, data):
        at = match.start()
        if at % 3 != 0:
            continue
        y, x = divmod(at // 3, w)
        if y + 6 < h and data[at+18*w:at+18*w+3] == IVORY:
            xs.append(left + x)
            ys.append(top + y)
    if len(xs) >= 12:
        return sorted(xs)[len(xs)//2], sorted(ys)[len(ys)//2]
    return None


def journey(key, tap, grab, output, *, stop_at_portal=False, check=None):
    def current():
        return grab((0, 0, 1280, 720))

    def panel():
        return grab((113, 158, 114, 159)).getpixel((0, 0))[:3] == PAPER

    def lines(n, hold_final=False):
        for j in range(n):
            assert panel(), f"story closed before line {j+1}/{n}"
            if hold_final and j == n-1:
                key(D, 1)
            tap(ENTER)
        poll(lambda: True if not panel() else None, "story dialogue did not close")

    def pose(region=(42, 390, 280, 556)):
        return poll(lambda: actor(grab, region), "native avatar not found", timeout=1)

    def advance(region, at, accept=lambda xy: True):
        return poll(lambda: xy if (xy := actor(grab, region)) is not None and xy[0] >= at
                    and accept(xy) else None, f"did not reach requested actor column {at}")

    def hearts():
        block = grab((1088, 36, 1247, 45))
        return sum(block.getpixel((1093-1088+k*30, 3))[:3] == tuple(GOLD) for k in range(5))

    def checkpoint(name):
        if output is not None:
            current().save(output / (name + ".png"))
        if check is not None:
            check(name, current())

    key(CTRL, 1)
    try:
        tap(F3)
    finally:
        key(CTRL, 0)
    poll(lambda: True if panel() else None, "normal Ctrl+F3 did not open story")
    lines(4)
    tap(E)
    assert not panel(), "E far from the physical radio opened a caption."
    key(D, 1)
    try:
        advance((130, 490, 267, 554), 194)
    finally:
        key(D, 0)
    # A fixed prop and native proximity must both exist; no synthetic
    # scene open from the QA driver. A held direction may not bleed
    # through the dismissal of the third radio line.
    tap(E)
    poll(lambda: True if panel() else None, "real E at the first radio did not open its caption")
    frozen = pose()
    checkpoint("physical-radio")
    try:
        lines(3, hold_final=True)
        time.sleep(.21)
        ended = pose()
        assert abs(ended[0]-frozen[0]) <= 2, (frozen, ended)
    finally:
        key(D, 0)
    time.sleep(.10)
    assert hearts() == 5, "Conversation changed normal lifecount."
    key(D, 1)
    try:
        poll(lambda: True if hearts() == 4 else None, "real thorn death did not consume one life")
        checkpoint("native-thorn-rewind")
    finally:
        key(D, 0)
    time.sleep(1.13)
    assert not panel() and hearts() == 4, "Death repeated a dialogue or changed lifecount twice."

    # Actual visible geometry in room 1: jump onto the new corpse,
    # release while airborne, then jump off the settled corpse to the
    # ledge; jump again at the right edge of the second ledge.
    on = set()

    def press(k):
        key(k, 1)
        on.add(k)

    def release(k):
        key(k, 0)
        on.discard(k)

    try:
        press(D)
        advance((140, 485, 229, 554), 200)
        press(SPACE)
        arc = advance((240, 407, 355, 528), 292)
        # Once beyond x~326 the apex is behind us; releasing Space
        # readies the next real jump without shortening the ascent.
        advance((280, 417, 364, 510), 326)
        release(SPACE)
        footing = advance((347, 466, 432, 513), 388, lambda xy: xy[1] >= 478)
        press(SPACE)
        ledge = advance((476, 345, 677, 449), 547)
        release(SPACE)
        advance((690, 377, 781, 436), 760)
        press(SPACE)
        far = advance((894, 323, 1041, 437), 936)
        release(SPACE)
        assert hearts() == 4, "Crossing required an unmodeled extra death."
        poll(lambda: True if panel() else None, "normal X11 keys did not reach the story portal")
    finally:
        for held in on:
            key(held, 0)
    checkpoint("first-real-portal")
    if stop_at_portal:
        return
    first_chapter = current().crop((77, 34, 334, 62)).tobytes()
    lines(4)
    resumed = current().crop((77, 34, 334, 62)).tobytes()
    assert first_chapter != resumed and hearts() == 5, "Portal review did not lead to the next real room."
    checkpoint("next-room-live")
    tap(P)
    tap(BACK)
    assert not panel(), "Exit to Hub unexpectedly reopened the narrative."
    print("PASS OS-level Story: voiced radio, frozen held input, real thorn death/rewind, echo double-jump and actual portal → room 2",
          f"camera positions {arc} {footing} {ledge} {far}", flush=True)


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--game", type=Path, required=True)
    p.add_argument("--xvfb", default="Xvfb")
    p.add_argument("--artifacts", type=Path)
    args = p.parse_args()
    game = args.game.resolve(strict=True)
    if args.artifacts is not None:
        args.artifacts.mkdir(parents=True, exist_ok=True)
    qa = Path(__file__).resolve().parents[1]
    front = qa / "verify_frontend.py"
    runner = runpy.run_path(str(front))["main"]
    q = runner.__globals__
    window = runpy.run_path(str(qa / "verify_perf_round_five.py"))["game_window"]

    def suite(_game, env, scratch, _unused, *_flags):
        profile = scratch / "private-story-profile"
        profile.mkdir(mode=0o700)
        opaque = profile / "unrelated-save-sentinel"
        opaque.write_bytes(b"unchanged")
        prior = (opaque.stat().st_mtime_ns, profile.stat().st_mtime_ns)
        with window(q, game, env, scratch, profile, allow_profile=False) as (_process, key, tap, _resize, grab):
            try:
                journey(key, tap, grab, args.artifacts)
            except AssertionError:
                if args.artifacts is not None:
                    grab((0, 0, 1280, 720)).save(args.artifacts / "failed-frame.png")
                raise
        assert list(profile.iterdir()) == [opaque] and opaque.read_bytes() == b"unchanged"
        assert (opaque.stat().st_mtime_ns, profile.stat().st_mtime_ns) == prior

    q["run_input"] = suite
    sys.argv = [str(front), "--game", str(game), "--xvfb", args.xvfb]
    runner()


if __name__ == "__main__":
    main()
