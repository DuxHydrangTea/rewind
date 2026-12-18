"""Drive a normal game launch and assert that two lethal jumps really rewind.

Requires Linux, Pillow with XCB, libX11/libXtst, xwininfo, and Xvfb.
Starts only a private X server; defaults to no profile and no audible device.
"""
import argparse
import ctypes as C
import os
from pathlib import Path
import re
import signal
import subprocess as S
import tempfile
import time as T

from PIL import ImageGrab

GOLD = (255, 199, 103)
TEAL = (113, 238, 220)
LIGHT = (246, 245, 220)


def connect(display):
    x = C.CDLL("libX11.so.6")
    xt = C.CDLL("libXtst.so.6")
    x.XOpenDisplay.restype = C.c_void_p
    x.XOpenDisplay.argtypes = [C.c_char_p]
    x.XSetInputFocus.argtypes = [C.c_void_p, C.c_ulong, C.c_int, C.c_ulong]
    x.XKeysymToKeycode.restype = C.c_ubyte
    x.XKeysymToKeycode.argtypes = [C.c_void_p, C.c_ulong]
    x.XFlush.argtypes = [C.c_void_p]
    x.XCloseDisplay.argtypes = [C.c_void_p]
    xt.XTestFakeKeyEvent.argtypes = [C.c_void_p, C.c_uint, C.c_int, C.c_ulong]
    d = x.XOpenDisplay(display.encode())
    if not d:
        raise RuntimeError("Could not connect to our private display.")

    def key(symbol, down):
        if not xt.XTestFakeKeyEvent(d, x.XKeysymToKeycode(d, symbol), down, 0):
            raise RuntimeError("XTest extension did not accept input.")
        x.XFlush(d)

    return d, x, key


def sample(im):
    crop = im.crop((0, 280, 491, 562))
    raw = crop.get_flattened_data() if hasattr(crop, "get_flattened_data") else crop.getdata()
    # The bright actor has a golden belt adjacent to ivory suit pixels.
    pts = [
        (i % 491, 280 + i // 491)
        for i, c in enumerate(raw)
        if c[:3] == GOLD
    ]
    pts = [(x, y) for x, y in pts if y < 552 and im.getpixel((x, min(559, y + 6)))[:3] == LIGHT]
    actor = tuple(sorted(p[c] for p in pts)[len(pts) // 2] for c in (0, 1)) if len(pts) > 20 else (None, None)
    bar = im.getpixel((412, 667))[:3] in (GOLD, TEAL)
    hearts = sum(im.getpixel((1093 + k * 30, 39))[:3] == GOLD for k in range(5))
    echo1 = sum(im.getpixel((x, 513))[:3] == TEAL for x in range(360, 399))
    echo2 = max(sum(im.getpixel((x, y))[:3] == TEAL for x in range(430, 489)) for y in range(490, 520))
    return (*actor, bar, hearts, echo1, echo2)


def exercise_keys(env, key, artifacts):
    # Menu right selects Practice. The exercises are available with a fresh
    # account, using the same input/render loop as a normal installed game.
    def tap(code):
        key(code, 1)
        T.sleep(0.065)
        key(code, 0)
        T.sleep(0.13)

    def frame():
        return ImageGrab.grab(xdisplay=env["DISPLAY"])

    def actor_x():
        x, *_ = sample(frame())
        assert x is not None, "Expected the actual avatar in the training view."
        return x

    def walk(seconds):
        key(ord("d"), 1)
        T.sleep(seconds)
        key(ord("d"), 0)
        T.sleep(0.10)

    tap(0xFF53)  # right: Practice from default Campaign focus
    tap(0xFF0D)
    tap(0xFFC0)  # F3 opens three exercises, default Turn
    tap(0xFF0D)
    initial = frame()
    assert all(initial.getpixel((x, 552))[:3] == GOLD for x in range(93, 200, 15))
    if artifacts is not None:
        initial.save(artifacts / "training-turn.png")
    x0 = actor_x()
    tap(0xFFC6)  # F9: mark exact standing pose
    walk(0.24)
    full = actor_x() - x0
    tap(0xFFC7)  # F10: restore all simulated state
    assert abs(actor_x() - x0) <= 2, "Bookmark did not restore the initial standing pose."
    tap(0xFFC5)  # F8: half-speed only here
    walk(0.24)
    half = actor_x() - x0
    assert full >= 50 and 0.36 <= half / full <= 0.64, (full, half)
    print(f"PASS: real Training menu, exact F9/F10, and F8 speed {full}px → {half}px for identical hold.")
    x1 = actor_x()
    tap(ord("r"))  # restart confirmation deliberately defaults to cancel
    walk(0.16)
    tap(0xFF08)
    assert abs(actor_x() - x1) <= 2, "Cancel changed the live training state."
    print("PASS: real R modal freezes training; Backspace restores the same state.")
    tap(0xFF08)  # training -> exercise list
    tap(0xFF08)  # exercise list -> practice
    tap(0xFF08)  # practice -> hub
    tap(0xFF51)  # left to Campaign


def station_keys(env, key, artifacts):
    def tap(code):
        key(code, 1)
        T.sleep(0.07)
        key(code, 0)
        T.sleep(0.14)

    def frame():
        return ImageGrab.grab(xdisplay=env["DISPLAY"])

    def echo_center(im):
        for y in range(511, 516):
            run = 0
            for x in range(300, 645):
                r, g, b = im.getpixel((x, y))[:3]
                run = run + 1 if r <= 132 and g >= 140 and b >= 130 else 0
                if run == 24:
                    return x - 10
        return None

    tap(0xFF51)  # left of first Hub card is the newly visible Ga Gió card
    tap(0xFF0D)
    pane = frame()
    card = pane.crop((69, 245, 337, 373))
    pixels = card.get_flattened_data() if hasattr(card, "get_flattened_data") else card.getdata()
    assert sum(p[:3] == GOLD for p in pixels) > 120
    if artifacts is not None:
        pane.save(artifacts / "station-chapter.png")
    tap(0xFF54)  # lower row: room 5
    tap(0xFF53)  # room 6: marked carrying belt
    tap(0xFF0D)
    key(ord("d"), 1)
    try:
        for _ in range(43):
            x, *_ = sample(frame())
            if x is not None and 345 <= x <= 408:
                break
            T.sleep(0.038)
        else:
            raise AssertionError("Normal Station controls did not reach the marked conveyor.")
    finally:
        key(ord("d"), 0)
    T.sleep(0.06)
    x, *_ = sample(frame())
    assert x is not None
    key(ord("e"), 1)
    T.sleep(0.075)
    key(ord("e"), 0)
    T.sleep(0.11)
    death = frame()
    if artifacts is not None:
        death.save(artifacts / "station-rewind.png")
    first = echo_center(death)
    assert first is not None and abs(first - x) < 23, (first, x)
    _, _, showing, hearts, _, _ = sample(death)
    assert showing and hearts == 0
    T.sleep(1.03)
    later = frame()
    moved = echo_center(later)
    assert moved is not None and moved - first >= 28, (first, moved)
    if artifacts is not None:
        later.save(artifacts / "station-carry-echo.png")
    print(f"PASS: hub Ga Gió → room 6 → mapped E → visible rewind; belt transports solid echo x={first} to {moved}.")
    tap(0xFFC9)  # F12 reopen the seven-room selector
    tap(0xFF08)  # Back to Hub with Ga Gió focused
    tap(0xFF53)  # wrap to Campaign for the old default test


def challenge_keys(env, key, artifacts, game):
    def tap(code):
        key(code, 1)
        T.sleep(0.06)
        key(code, 0)
        T.sleep(0.13)

    def frame():
        return ImageGrab.grab(xdisplay=env["DISPLAY"])

    def avatar(im):
        crop = im.crop((0, 420, 458, 580))
        pixels = crop.get_flattened_data() if hasattr(crop, "get_flattened_data") else crop.getdata()
        xs = [
            i % 458 for i, c in enumerate(pixels)
            if i // 458 < 152 and (
                (c[:3] == GOLD and im.getpixel((i % 458, 426 + i // 458))[:3] == LIGHT)
                or (c[:3] == (94, 79, 50) and im.getpixel((i % 458, 426 + i // 458))[:3] == (91, 94, 92))
            )
        ]
        return sorted(xs)[len(xs) // 2] if len(xs) >= 18 else None

    def gold_in(im, box):
        crop = im.crop(box)
        pixels = crop.get_flattened_data() if hasattr(crop, "get_flattened_data") else crop.getdata()
        return sum(c[:3] == GOLD for c in pixels)

    profile = Path(env["REWIND_SAVE_DIR"])

    def outside_challenges():
        return {
            p: p.read_bytes() for p in profile.rglob("*")
            if p.is_file() and p.relative_to(profile).parts[0] != "challenges"
        }

    original_profile = outside_challenges()
    tap(0xFFC2)  # F5 opens Challenges from the real Hub
    tap(0xFF53)  # Wind Sprint
    tap(0xFF0D)
    before = frame()
    root_x = avatar(before)
    if artifacts is not None:
        before.save(artifacts / "challenge-initial.png")
    assert root_x is not None and gold_in(before, (604, 292, 674, 372)) > 400
    try:
        key(ord("d"), 1)
        T.sleep(0.52)
    finally:
        key(ord("d"), 0)
    still = frame()
    assert avatar(still) == root_x, "The countdown must not advance the character."
    if artifacts is not None:
        still.save(artifacts / "challenge-countdown.png")
    # Finish the timed route with actual controls. We don't press Start
    # during countdown or move before Go, since the engine ignores inputs.
    T.sleep(2.46)
    key(ord("d"), 1)
    try:
        for _ in range(45):
            ax = avatar(frame())
            if ax is not None and 345 <= ax <= 386:
                break
            T.sleep(0.025)
        else:
            raise AssertionError("Did not reach the takeoff for Wind Sprint.")
        key(0x20, 1)
        T.sleep(0.76)
        key(0x20, 0)
        for _ in range(105):
            im = frame()
            if gold_in(im, (230, 123, 812, 172)) > 1500:
                if artifacts is not None:
                    im.save(artifacts / "challenge-wind-sprint.png")
                break
            T.sleep(0.025)
        else:
            if artifacts is not None:
                im.save(artifacts / "challenge-no-clear.png")
            raise AssertionError("Did not see the certified Wind Sprint result.")
    finally:
        key(0x20, 0)
        key(ord("d"), 0)
    print("PASS: Hub F5, frozen real three-second countdown, cleared Wind Sprint under the active-tick cap.")
    tap(0xFFC4)  # F7 anonymized local card, no tape
    cards = sorted(profile.glob("challenges/**/exports/*.txt"))
    assert len(cards) == 1 and "proof_file=none" in cards[0].read_text()
    assert not list(profile.glob("challenges/**/exports/*.rewind"))
    try:
        key(0xFFE1, 1)  # Shift: explicit input attachment
        tap(0xFFC4)
    finally:
        key(0xFFE1, 0)
    cards = sorted(profile.glob("challenges/**/exports/*.txt"))
    proofs = list(profile.glob("challenges/**/exports/*.rewind"))
    assert len(cards) == 2 and len(proofs) == 1 and proofs[0].name in cards[1].read_text()
    for p in cards:
        assert "\npassed=true\n" in p.read_text() and "input=" not in p.read_text()
    files = {p: p.read_bytes() for p in profile.rglob("*") if p.is_file()}
    assert outside_challenges() == original_profile, "Challenge modified an unrelated profile."
    out = S.check_output([str(game), "--verify-replay", str(proofs[0])], cwd=profile, env=env, text=True)
    assert "Reconstructed local challenge 202" in out and "passed true" in out
    assert {p: p.read_bytes() for p in profile.rglob("*") if p.is_file()} == files
    print("PASS: actual F7 exports summary only; Shift+F7 adds a passing input tape, verified with zero profile writes.")
    tap(0xFF08)  # result -> challenges
    tap(0xFF08)  # challenges -> preserved hub


def journey_keys(env, key, artifacts, paused=False):
    def tap(code):
        key(code, 1)
        T.sleep(0.06)
        key(code, 0)
        T.sleep(0.13)

    def frame():
        return ImageGrab.grab(xdisplay=env["DISPLAY"])

    if paused:
        before = sample(frame())
        tap(ord("p"))
    tap(ord("j"))
    board = frame()
    crop = board.crop((41, 33, 493, 75))
    data = crop.get_flattened_data() if hasattr(crop, "get_flattened_data") else crop.getdata()
    assert sum(p[:3] == LIGHT for p in data) >= 900, "Expected the actual Journey board."
    if artifacts is not None:
        board.save(artifacts / ("journey-paused.png" if paused else "journey-hub.png"))
    if paused:
        tap(0xFF0D)  # launching from this ongoing run is forbidden
        tap(0xFF53)  # focus/filter still respond inside a browsable map
    tap(0xFF08)
    if paused:
        tap(ord("p"))
        after = sample(frame())
        assert before[:2] == after[:2] and before[3] == after[3] == 5
        print("PASS: real J map from pause is browse-only; original actor and five lives resume unchanged.")
    else:
        print("PASS: real J Journey map opens from Hub and closes back to it.")


def run_input(game, env, scratch, artifacts, check_drill, check_training, check_station, check_challenge, check_journey):
    d, x, key = connect(env["DISPLAY"])
    with (scratch / "game.log").open("w") as log:
        child = S.Popen([str(game)], cwd=scratch, env=env, stdout=log, stderr=S.STDOUT)
        try:
            for _ in range(75):
                result = S.check_output(["xwininfo", "-root", "-tree"], text=True, env=env)
                match = re.search(r'\s(0x[0-9a-f]+) "REWIND', result)
                if match:
                    break
                if child.poll() is not None:
                    raise RuntimeError("Game exited before creating its test window.")
                T.sleep(0.07)
            else:
                raise RuntimeError("Game did not create its test window.")
            T.sleep(0.5)
            x.XSetInputFocus(d, int(match[1], 16), 1, 0)
            x.XFlush(d)
            if check_training:
                exercise_keys(env, key, artifacts)
            if check_station:
                station_keys(env, key, artifacts)
            if check_challenge:
                challenge_keys(env, key, artifacts, game)
            if check_journey:
                journey_keys(env, key, artifacts)
            key(0xFF0D, 1)
            T.sleep(0.08)
            key(0xFF0D, 0)
            T.sleep(0.28)
            if check_journey:
                journey_keys(env, key, artifacts, paused=True)
            if check_drill:
                key(ord("p"), 1)
                T.sleep(0.08)
                key(ord("p"), 0)
                T.sleep(0.15)
                key(0xFF0D, 1)
                T.sleep(0.08)
                key(0xFF0D, 0)
                T.sleep(0.17)
                drill = ImageGrab.grab(xdisplay=env["DISPLAY"])
                assert sample(drill)[3] == 0, "Expected unlimited checkpoint drill HUD."
                key(0xFF08, 1)
                T.sleep(0.08)
                key(0xFF08, 0)
                T.sleep(0.16)
                key(ord("p"), 1)
                T.sleep(0.08)
                key(ord("p"), 0)
                T.sleep(0.17)
                restored = ImageGrab.grab(xdisplay=env["DISPLAY"])
                assert sample(restored)[3] == 5, "Expected paused campaign and its 5 lives restored."
                print("PASS: actual pause menu enters unlimited checkpoint drill, then resumes campaign.")
            key(ord("d"), 1)
            start = T.monotonic()
            nearby = 0
            jumped = released = False
            frames = {4: [], 3: []}
            for i in range(180):
                tm = T.monotonic() - start
                im = ImageGrab.grab(xdisplay=env["DISPLAY"])
                ax, ay, bar, lives, e1, e2 = sample(im)
                if bar and lives in frames and ax is not None:
                    frames[lives].append((tm, ax, ay, e1, e2))
                    if artifacts is not None and i % 3 == 0:
                        im.save(artifacts / f"rewind-{lives}-{i:03}.png")
                if not jumped and lives == 4 and not bar and ax is not None and 331 <= ax <= 347:
                    nearby += 1
                    if nearby >= 5:
                        print(f"First echo stops forward walk at x={ax}.")
                        key(0x20, 1)
                        jumped = True
                else:
                    nearby = 0
                if jumped and lives == 3 and not released:
                    key(ord("d"), 0)
                    key(0x20, 0)
                    released = True
                if released and lives == 3 and not bar and ax is not None and len(frames[3]) >= 7:
                    break
                T.sleep(max(0, start + (i + 1) * 0.04 - T.monotonic()))

            for lives, fs in frames.items():
                if len(fs) < 7:
                    raise AssertionError(f"Only {len(fs)} visible rewind frames at {lives} lives.")
                elapsed = fs[-1][0] - fs[0][0]
                print(f"{lives} lives: {len(fs)} frames, x={fs[0][1]} → {fs[-1][1]}, {elapsed:.3f}s sampled.")
                assert fs[0][1] - fs[-1][1] > 200, fs
                assert 0.48 <= elapsed <= 0.96, fs
            assert jumped and released
            assert min(v[2] for v in frames[3]) < 450
            assert all(v[3] >= 28 for v in frames[3][-4:] + frames[4][-4:])
            assert all(v[4] >= 28 for v in frames[3][-4:])
            print("PASS: normal menu, two solid echoes, two automatic rewinds and one life per death.")
        finally:
            child.terminate()
            child.wait(timeout=8)
            x.XCloseDisplay(d)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--game", type=Path, default=Path("./ghost_ledger"))
    parser.add_argument("--xvfb", default="Xvfb")
    parser.add_argument("--check-drill", action="store_true")
    parser.add_argument("--check-training", action="store_true")
    parser.add_argument("--check-station", action="store_true")
    parser.add_argument("--check-challenge", action="store_true")
    parser.add_argument("--check-journey", action="store_true")
    parser.add_argument("--artifacts", type=Path, help="Optional destination for our own game frames")
    args = parser.parse_args()
    game = args.game.resolve(strict=True)
    with tempfile.TemporaryDirectory(prefix="rewind-front-") as tmp:
        scratch = Path(tmp)
        if args.artifacts is not None:
            args.artifacts = args.artifacts.resolve()
            args.artifacts.mkdir(parents=True, exist_ok=True)
        alsa = scratch / "asound.conf"
        alsa.write_text("pcm.!default { type null }\nctl.!default { type hw card 99 }\n")
        env = os.environ.copy()
        env.pop("WAYLAND_DISPLAY", None)
        env.update(
            REWIND_SAVE_DIR=str(scratch / "record-profile") if args.check_challenge else "",
            XDG_CONFIG_HOME=str(scratch / "profile"),
            ALSA_CONFIG_PATH=str(alsa),
            PULSE_SERVER=f"unix:{scratch / 'no-pulse-socket'}",
            PIPEWIRE_REMOTE="rewind-test-no-pipewire",
        )
        read_fd, write_fd = os.pipe()
        with (scratch / "x.log").open("w") as log:
            xvfb = S.Popen(
                [args.xvfb, "-displayfd", str(write_fd), "-screen", "0", "1280x720x24", "-nolisten", "tcp"],
                pass_fds=(write_fd,), stdout=log, stderr=S.STDOUT,
            )
            os.close(write_fd)
            try:
                # Xvfb writes only after its private screen is ready.
                import select
                if not select.select([read_fd], [], [], 7)[0]:
                    raise RuntimeError("Private Xvfb screen did not start in time.")
                n = os.read(read_fd, 32).decode().strip()
                if not n.isdecimal():
                    raise RuntimeError("Xvfb did not return a valid display number.")
                env["DISPLAY"] = f":{n}"
                run_input(game, env, scratch, args.artifacts, args.check_drill, args.check_training, args.check_station, args.check_challenge, args.check_journey)
            finally:
                os.close(read_fd)
                xvfb.send_signal(signal.SIGTERM)
                xvfb.wait(timeout=8)


if __name__ == "__main__":
    main()
