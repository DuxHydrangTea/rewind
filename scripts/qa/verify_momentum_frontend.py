#!/usr/bin/env python3
"""Native Momentum Works picker, material patterns, braking and traction at 800/960."""
import argparse
from pathlib import Path
import runpy
import sys
import time

from PIL import ImageOps

LIGHT = (246, 245, 220)
MOMENTUM_DECK = (12, 22, 34)


def point(x, y, w, h):
    q = min(w / 1280, h / 720)
    return round((w - 1280*q)/2 + x*q), round((h - 720*q)/2 + y*q)


def box(x, y, x2, y2, w, h):
    return (*point(x, y, w, h), *point(x2, y2, w, h))


def deck(h, im):
    w, hi = im.size
    return im.getpixel(point(17, 201, w, hi))[:3] == MOMENTUM_DECK and \
        h['count'](im, box(72, 62, 875, 117, w, hi), LIGHT) > 100


def held(h, frame, key, sym, predicate, label):
    key(sym, 1)
    try: return h['expect'](frame, predicate, label)[0]
    finally: key(sym, 0)


def png(im, folder, leaf, gray):
    if folder: (ImageOps.grayscale(im) if gray else im).save(folder / (leaf + '.png'))


def band_signature(im, x):
    # Sample one whole group at each authored band. Grayscale occupancy
    # distinguishes the morphology, not a chosen material RGB triplet.
    w, hi = im.size
    crop = ImageOps.grayscale(im).crop(box(x - 10, 587, x + 11, 601, w, hi))
    p = crop.load()
    rows = [sum(p[k, y] > 145 for k in range(crop.width)) for y in range(crop.height)]
    return max(rows), sum(n > 0 for n in rows)


def hero_x(im):
    w, hi = im.size
    x0, y0, x1, y1 = box(200, 532, 515, 553, w, hi)
    p = im.load()
    xs = sorted(x for y in range(y0, y1) for x in range(x0, x1) if p[x, y][:3] == LIGHT)
    if len(xs) > 7: return (xs[len(xs)//2] - point(0, 0, w, hi)[0]) / min(w/1280, hi/720)
    return 0


def ink_points(im):
    fetch = getattr(im, 'get_flattened_data', im.getdata)
    return fetch()


def cue_ink(im, bounds):
    """Binary native text/glyph mask, insensitive to the moving backdrop."""
    return bytes(min(p[:3]) > 149 for p in ink_points(im.crop(box(*bounds, *im.size))))


def arrow(im):
    # The center stroke is symmetrical. Above/below it, only the arrow tip
    # strokes vote; a stationary dot is not counted as a reversed direction.
    left = sum(cue_ink(im, (709, 104, 718, 109))) + sum(cue_ink(im, (709, 113, 718, 119)))
    right = sum(cue_ink(im, (721, 104, 729, 109))) + sum(cue_ink(im, (721, 113, 729, 119)))
    return 1 if right-left > 1 else -1 if left-right > 1 else 0


def case(g, h, window, fx, game, env, scratch, lang, out):
    en = lang == 'en'
    profile = scratch / f'momentum-{lang}'
    if en: fx['profile'](profile, fx['fnv'])  # 50%, EN, large, no flash, high contrast
    before = {p.relative_to(profile): p.read_bytes() for p in profile.rglob('*') if p.is_file()}
    with window(g, game, env, scratch, profile, allow_profile=en) as (_, key, _, resize, grab):
        w, hi = (800, 600) if en else (960, 680)
        resize(w, hi)
        frame = lambda: grab((0, 0, w, hi))
        click = lambda x, y: h['click_at'](g, env, *point(x, y, w, hi))
        h['expect'](frame, lambda im: im.getpixel((w//2, 13))[:3] == (0, 0, 0), 'real resize and letterbox')
        click(251, 551)
        result, _ = h['expect'](frame, lambda im: deck(h, im), 'Momentum Works opens through its independent Hub card')
        png(result, out, f'momentum-{lang}-{w}-deck', en)
        row1 = cue_ink(result, (501, 167, 525, 217))
        click(808, 263)  # locked Room 2 can be inspected, not launched
        h['expect'](frame, lambda im: deck(h, im) and cue_ink(im, (501, 167, 525, 217)) != row1,
                    'pointer moves focus onto the still-locked room without starting it')
        click(1100, 657)
        h['expect'](frame, lambda im: not deck(h, im), 'Back returns from the deck')
        click(1094, 568)  # stays old Profile Help, not a new Momentum click
        h['expect'](frame, lambda im: not deck(h, im) and
                    h['count'](im, box(164, 71, 483, 104, w, hi), (255, 199, 103)) > 60,
                    'untouched native Profile Help stays reachable with its old click')
        click(1000, 306)
        key(0xffe3, 1); key(0xffe1, 1)  # physically held Ctrl and Shift
        try: held(h, frame, key, 0xffc2, lambda im: deck(h, im), 'Ctrl+Shift+F5 opens Momentum, not Tide')
        finally: key(0xffe1, 0); key(0xffe3, 0)
        click(825, 187)  # actual first room
        room, _ = h['expect'](frame, lambda im: not deck(h, im) and
                             sum(cue_ink(im, (737, 80, 855, 103))) > 20,
                             'room starts on a visible and labeled Grip strip')
        original_material = cue_ink(room, (737, 80, 879, 101))
        grip, slick, rough = [band_signature(room, x) for x in (121, 339, 633)]
        assert slick[0] > max(grip[0], rough[0]) and rough[1] > grip[1] and rough[1] > slick[1], (grip, slick, rough)
        png(room, out, f'momentum-{lang}-{w}-three-bands', en)
        # Huge wheel rim and floor crest are deliberately different in grayscale.
        wheel = ImageOps.grayscale(room).getpixel(point(719 + 149, 277, w, hi))
        crest = max(ink_points(ImageOps.grayscale(room).crop(box(740, 579, 877, 584, w, hi))))
        assert crest > wheel + 95, (wheel, crest)
        time.sleep(.11)
        d, reverse = ord('d'), ord('a')
        moving = held(h, frame, key, d,
                      lambda im: 327 < hero_x(im) < 455 and cue_ink(im, (737, 80, 879, 101)) != original_material,
                      'walk from Grip to Slick using actual held input')
        mtext = cue_ink(moving, (737, 103, 879, 123))
        assert arrow(moving) == 1, "the moving arrow must point right"
        mx = hero_x(moving)
        key(reverse, 1)
        try:
            brake, _ = h['expect'](frame, lambda im: mx-3 < hero_x(im) < 520 and
                                    cue_ink(im, (737, 103, 879, 123)) != mtext and
                                    arrow(im) == 1,
                                    'opposite key enters braking while the actual arrow still points right')
            png(brake, out, f'momentum-{lang}-{w}-braking', en)
            h['expect'](frame, lambda im: 205 < hero_x(im) < 520 and
                        arrow(im) == -1,
                        'continue the opposite input until actual direction changes')
        finally: key(reverse, 0)
        hint = held(h, frame, key, ord('h'), lambda im: sum(cue_ink(im, (209, 637, 911, 666))) > 230,
                    'the actual H hint opens the correct localized room tip')
        png(hint, out, f'momentum-{lang}-{w}-hint', en)
    after = {p.relative_to(profile): p.read_bytes() for p in profile.rglob('*') if p.is_file()}
    assert after == before, 'playing Momentum Works wrote any profile bytes'
    print(f'PASS LAN20 {lang} {w}px: distinct Hub targets, real picker/locked room, grayscale material profiles and rail contrast, live traction and opposite steer; no writes.', flush=True)


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--game', type=Path, required=True)
    p.add_argument('--xvfb', default='Xvfb')
    p.add_argument('--artifacts', type=Path)
    a = p.parse_args()
    game = a.game.resolve(strict=True)
    if a.artifacts: a.artifacts.mkdir(parents=True, exist_ok=True)
    here = Path(__file__).resolve().parent
    front = here / 'verify_frontend.py'
    run = runpy.run_path(str(front))['main']
    g = run.__globals__
    h = runpy.run_path(str(here / 'verify_cable_frontend.py'))
    window = runpy.run_path(str(here / 'verify_perf_round_five.py'))['game_window']
    fx = dict(profile=runpy.run_path(str(here / 'verify_echo_links_frontend.py'))['v4_profile'],
              fnv=runpy.run_path(str(here / 'verify_lien_khu_frontend.py'))['fnv32'])
    def suite(_game, env, scratch, _unused, *flags):
        d, x, _ = g['connect'](env['DISPLAY'])
        try:
            for lang in ('vi', 'en'): case(g, h, window, fx, game, env, scratch, lang, a.artifacts)
        finally: x.XCloseDisplay(d)
    g['run_input'] = suite
    sys.argv = [str(front), '--game', str(game), '--xvfb', a.xvfb]
    run()


if __name__ == '__main__': main()
