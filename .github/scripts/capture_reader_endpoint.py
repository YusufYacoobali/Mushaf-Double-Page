#!/usr/bin/env python3
"""Pair a real simulator screenshot with stable, settled reader geometry."""

import argparse
import json
import os
from pathlib import Path
import subprocess
import time

from PIL import Image, ImageOps

from verify_fitted_capture import MODES, assert_capture_state, bounds, check_geometry, check_pair, verify


def read(path):
    return json.loads(path.read_text())


def assert_clear_duo_page(png, frame):
    # The failed native zoom and swipe had valid geometry and textured pages
    # behind a SpringBoard dialog. Sample the visible, printed page itself.
    with Image.open(png) as image:
        screen = ImageOps.exif_transpose(image).convert("RGB")
        dpr = frame["pixelRatio"]
        for page in frame["pages"].values():
            l, t, r, b = (round(v * dpr) for v in bounds(page))
            crop = screen.crop((max(0, l), max(0, t), min(screen.width, r), min(screen.height, b)))
            samples = crop.resize((192, 256), Image.Resampling.BILINEAR)
            ratio = sum(min(pixel) >= 245 for pixel in samples.getdata()) / (192 * 256)
            assert ratio >= .08, f"possible obscuring overlay: near-white paper fraction {ratio:.3f}"


def screenshot_command(udid, state, ipad):
    if ipad:
        return ["xcrun", "simctl", "io", udid, "screenshot"]
    if udid:
        assert state["udid"] == udid, "display belongs to another simulator"
        return ["xcrun", "simctl", "io", udid, "screenshot", f"--display={state['displayId']}"]
    return ["duoctl", "screenshot"]


def capture(source, png, posture, percent, after, phase, before, state, udid, expected_page=None):
    layout = png.with_suffix(".layout.json")
    previous = read(before) if before else None
    mode = MODES[posture]
    deadline = time.monotonic() + 35
    ipad = posture.startswith("ipad-mini")
    screenshot_timeout_retry_used = False
    error = "No geometry available"
    while time.monotonic() < deadline:
        try:
            frame = read(source)
            assert_capture_state(frame, percent, mode, after, expected_page,
                                 expected_edition=os.getenv("READER_QA_EDITION"))
            check_geometry(frame, posture, phase, state)
            if posture.startswith("duo-unfolded") or posture == "duo-half-open-book":
                # These reference frames were captured after the ordinary dock hid.
                assert not frame["navigationExpanded"], "waiting for the reference dock state"
            if previous:
                check_pair(previous, frame, phase)
            command = screenshot_command(udid, state, ipad)
            if ipad:
                png.unlink(missing_ok=True)
            try:
                if not ipad and os.getenv('DUO_XC_DIR'):
                    from duo_screen import capture as screen
                    assert state['sizePoints'] == [frame['viewport'][k] for k in ('width', 'height')], 'wrong live panel'
                    screen(png, state)
                else:
                    subprocess.run(command + [str(png)], check=True, timeout=30)
            except subprocess.TimeoutExpired as exc:
                if not ipad:
                    raise
                png.unlink(missing_ok=True)
                if screenshot_timeout_retry_used:
                    raise
                screenshot_timeout_retry_used = True
                deadline += 30
                error = repr(exc)
                print(f"{png}: iPad screenshot timed out after 30s; retrying once with fresh geometry", flush=True)
                continue
            immediately_after = read(source)
            # Allow an in-progress hide/scroll to publish its settled state.
            time.sleep(0.5)
            assert immediately_after == frame == read(source), "reader changed during screenshot"
            if not ipad:
                assert_clear_duo_page(png, frame)
                if png.name == "duo-half-open-book-after-swipe.png":
                    initial = png.with_name("duo-half-open-book-max-100.png")
                    with Image.open(initial) as prior, Image.open(png) as current:
                        assert prior.tobytes() != current.tobytes(), "stale book pixels after swipe"
            layout.write_text(json.dumps(frame, indent=2) + "\n")
            verify(
                png,
                layout,
                percent,
                mode,
                after,
                posture=posture,
                phase=phase,
                before=previous,
                state=state,
                expected_page=expected_page,
            )
            print(
                json.dumps(
                    {
                        k: frame[k]
                        for k in (
                            "edition", "focusedPage", "mode", "zoom", "timestamp",
                            "viewport",
                            "padding",
                            "viewPadding",
                            "frameworkFeatures",
                            "native",
                            "sizing",
                            "navigationExpanded",
                            "controls",
                            "pages",
                            "scroll",
                        )
                    },
                    sort_keys=True,
                )
            )
            return
        except (OSError, ValueError, KeyError, TypeError, AssertionError) as exc:
            error = repr(exc)
            time.sleep(0.3)
    if source.exists():
        diagnostic = source.read_text()
        layout.with_suffix(".failed.json").write_text(diagnostic)
        print(f"Last observed reader geometry: {diagnostic}", flush=True)
    if ipad:
        window = 65 if screenshot_timeout_retry_used else 35
        raise RuntimeError(f"{png}: stable capture retry window exhausted ({window}s): {error}")
    raise RuntimeError(f"{png}: no matching stable capture within 35s: {error}")


def swipe_to_bottom(source):
    from duo_native_input import NativeInput

    frame = read(source)
    # Touch the currently focused leaf. Both leaves share this viewport.
    page = frame["pages"][str(frame["focusedPage"])]
    l, t, r, b = bounds(frame["scroll"]["viewport"])
    x = round(page["left"] + page["width"] * 0.45)
    y = round(t + (b - t) * 0.7)
    target = round(t + (b - t) * 0.25)
    assert l < x < r
    nl, nt, nr, nb = bounds(frame["navigation"])
    assert not (nl <= x <= nr and target <= nb and y >= nt), "gesture intersects dock"
    device = NativeInput(source)
    try:
        device.gesture('Scroll focused spread to bottom', [x, y], [x, target])
    finally:
        device.close()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("png", type=Path)
    parser.add_argument("posture", choices=MODES)
    parser.add_argument("percent", type=int)
    parser.add_argument("after", type=float)
    parser.add_argument("--phase", choices=["initial", "idle", "bottom"], default="initial")
    parser.add_argument("--before", type=Path)
    parser.add_argument("--state", type=Path)
    parser.add_argument("--udid")
    parser.add_argument("--page", type=int)
    args = parser.parse_args()
    assert args.state or args.posture.startswith("ipad-mini"), "Duo capture requires external native state"
    if args.phase != "initial":
        assert args.before and args.state
        if args.phase == "bottom":
            args.after = time.time()
            swipe_to_bottom(args.source)
        elif args.phase == "idle":
            assert args.posture == "duo-folded"
            # Take another real screenshot after the ordinary ten-second hide timer.
            time.sleep(11)
    capture(
        args.source,
        args.png,
        args.posture,
        args.percent,
        args.after,
        args.phase,
        args.before,
        read(args.state) if args.state else None,
        args.udid,
        args.page,
    )
