from datetime import datetime, timezone
import copy
import json
from pathlib import Path
import sys
import tempfile
import unittest

from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import verify_fitted_capture as capture

rect = capture.rect
ASPECT = 721 / 1058


def snapshot(posture="duo-folded", z=1, bottom=False, page=4, centered_book=False):
    mode = capture.MODES[posture]
    folded = posture == "duo-folded"
    ipad = posture.startswith("ipad-mini")
    w, h = (
        (744, 1133) if mode == "single" else (1133, 744)
    ) if ipad else (466, 678) if folded else (669, 951) if mode == "single" else (951, 669)
    pad = dict(left=0, right=84 if folded else 0, top=0, bottom=34)
    native = dict(
        viewport=dict(width=w, height=h), divisions=[], closed=folded, isIPad=ipad
    )
    safe = [rect(0, 0, w - pad["right"], h - 34)]
    band = safe[0]
    if mode == "dualScreenBook":
        hinge_left, hinge_width = (455.5, 40) if centered_book else (400, 24)
        right_left = hinge_left + hinge_width
        native["divisions"] = [dict(rect(hinge_left, 0, hinge_width, h), active=True)]
        safe = [rect(0, 0, hinge_left, h - 34), rect(right_left, 0, w - right_left, h - 34)]
    reading = band
    scroll = None
    if mode == "single":
        sizing = "portraitHeight"
        reading = rect(0, 0, band["width"], h)
        regions = [reading]
        pages = {str(page): rect(0, h * (1 - z) / 2, band["width"], h * z)}
    elif mode == "spread":
        sizing = "spreadWidth"
        reading = dict(band, height=h - band["top"])
        half = (w - 1) / 2
        width, height = half * z, half * z / ASPECT
        maximum = max(0, height - reading["height"])
        offset = maximum if bottom else 0
        regions = [dict(band, width=half), dict(band, left=half + 1, width=half)]
        scroll = dict(viewport=reading, min=0, max=maximum, offset=offset, settled=True)
        top = (max(0, (h - height) / 2) if not ipad else 0) - offset
        pages = {
            str(page): rect(half + 1, top, width, height),
            str(page + 1): rect(half - width, top, width, height),
        }
    else:
        sizing = "regionFit"
        regions = [dict(panel, height=h) for panel in safe]
        reading = rect(0, 0, w, h)
        width = min(min(r["width"], r["height"] * ASPECT) for r in regions) * z
        height = width / ASPECT
        pages = {
            str(p): rect(r["left"] + (r["width"] - width) / 2, (r["height"] - height) / 2, width, height)
            for p, r in zip([page + 1, page], regions)
        }
    tab = (
        rect(band["width"] - 26, band["height"] / 2 - 36, 22, 72) if folded else
        rect((band["width"] - 72) / 2, h - 40, 72, 24)
        if mode == "single"
        else rect(w - 26, h / 2 - 36, 22, 72)
    )
    if folded:
        native.update(coverStrip=rect(w-pad["right"],0,pad["right"],h-34),
                      coverObstructions=[rect(w-75, 0, 65, 120)])
    dock = rect(w-68,210,52,270) if folded else tab
    controls = {"Zoom in": rect(w-58,380,32,32), "Zoom out": rect(w-58,435,32,32)} if folded else {"Open navigation": tab}
    return dict(
        viewport=dict(width=w, height=h),
        pixelRatio=1,
        mode=mode,
        fit=not native["isIPad"],
        zoom=z,
        focusedPage=page,
        edition="indopak_tajweed",
        safeRegions=safe,
        scroll=scroll,
        timestamp="2026-11-19T11:00:02Z" if bottom else "2026-11-19T11:00:01Z",
        navigation=dock,
        navigationExpanded=folded,
        controls=controls,
        readingBounds=reading,
        regions=regions,
        pages=pages,
        sizing=sizing,
        padding=pad,
        viewPadding=pad.copy(),
        frameworkFeatures=[],
        native=native,
    )


class CaptureTests(unittest.TestCase):
    def test_left_focus_keeps_printed_pair(self):
        frame = snapshot("duo-half-open-book")
        frame["focusedPage"] = 5
        capture.assert_capture_state(frame, expected_page=5)
        capture.check_geometry(frame, "duo-half-open-book")
        frame["pages"] = {"6": frame["pages"]["5"], "5": frame["pages"]["4"]}
        with self.assertRaisesRegex(AssertionError, "wrong printed spread"):
            capture.check_geometry(frame, "duo-half-open-book")

    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.png = Path(directory.name) / "reader.png"
        self.metadata = self.png.with_suffix(".layout.json")

    def save(self, frame, blank=False):
        image = Image.new("RGB", tuple(frame["viewport"].values()), "black")
        paper = Image.new("RGB", image.size, "black")
        draw = ImageDraw.Draw(paper)
        if not blank:
            for page in frame["pages"].values():
                l, t, r, b = map(round, capture.bounds(page))
                draw.rectangle((l, t, r - 1, b - 1), fill="white")
                if frame["native"]["isIPad"]:
                    for y in range(t + 12, b - 12, 32):
                        draw.rectangle((l + 12, y, r - 13, y + 5), fill="#252525")
                else:
                    draw.rectangle((l + 12, t + 12, r - 13, b - 13), fill="#252525")
        clip = tuple(map(round, capture.bounds(frame["readingBounds"])))
        image.paste(paper.crop(clip), clip)
        draw = ImageDraw.Draw(image)
        draw.rectangle(capture.bounds(frame["navigation"]), fill="#303030")
        tab = frame["controls"].get("Open navigation")
        if frame["native"]["closed"]:
            for label in ("Zoom in", "Zoom out"):
                draw.ellipse(capture.bounds(frame["controls"][label]), outline="white", width=2)
        if tab:
            x, y = tab["left"] + tab["width"] / 2, tab["top"] + tab["height"] / 2
            draw.line([(x - 4, y + 2), (x, y - 2), (x + 4, y + 2)], fill="white", width=2)
        image.save(self.png)
        self.metadata.write_text(json.dumps(frame))

    def test_all_endpoints(self):
        for posture, mode in capture.MODES.items():
            for zoom in [1] if posture.startswith("ipad-mini") else [0.7 if mode == "single" else 0.6, 1]:
                with self.subTest(posture=posture, zoom=zoom):
                    frame = snapshot(posture, zoom)
                    self.save(frame)
                    self.assertTrue(
                        capture.verify(self.png, self.metadata, 100 * zoom, mode, posture=posture)[
                            "verified"
                        ]
                    )

    def test_shamarly_duo_requires_requested_edition_and_unequal_scan_widths(self):
        posture = "duo-unfolded-wide"
        frame = snapshot(posture, page=8)
        with self.assertRaisesRegex(AssertionError, "wrong requested Mushaf"):
            capture.assert_capture_state(frame, 100, "spread", expected_page=8,
                                         expected_edition="madani_shamarly_15")
        frame["edition"] = "madani_shamarly_15"
        height = 950 / (.6023541 + .6923077)
        width = height * .6023541
        frame["scroll"]["max"] = height - 669
        frame["pages"] = {"9": rect(0, 0, width, height), "8": rect(width + 1, 0, 950 - width, height)}
        self.save(frame)
        result = capture.verify(self.png, self.metadata, 100, posture=posture, expected_page=8)
        self.assertEqual(result["edition"], "madani_shamarly_15")
        frame["pages"] = {"9": rect(0, 0, 475, height), "8": rect(476, 0, 475, height)}
        with self.assertRaisesRegex(AssertionError, "page 9 bounds"):
            capture.check_geometry(frame, posture)

    def test_shamarly_book_checks_narrow_paper_edge_on_both_spreads(self):
        posture = "duo-half-open-book"
        for page, ratio in [(8, .6923077), (10, .6908905)]:
            with self.subTest(page=page):
                frame = snapshot(posture, page=page, centered_book=True)
                frame["edition"] = "madani_shamarly_15"
                height = 455.5 / ratio
                top = (669 - height) / 2
                frame["pages"] = {str(page + 1): rect(0, top, 455.5, height),
                                  str(page): rect(495.5, top, 455.5, height)}
                paper = copy.deepcopy(frame)
                left = paper["pages"][str(page + 1)]
                left.update(left=455.5 - height * .6023541, width=height * .6023541)
                self.save(paper)
                self.metadata.write_text(json.dumps(frame))
                capture.verify(self.png, self.metadata, 100, posture=posture, expected_page=page)
                with Image.open(self.png) as image:
                    ImageDraw.Draw(image).rectangle((0, 0, left["left"] + 6, 669), fill="black")
                    image.save(self.png)
                with self.assertRaisesRegex(AssertionError, "missing paper edge"):
                    capture.verify(self.png, self.metadata, 100, posture=posture, expected_page=page)

    def test_duo_centres_only_fitting_spreads(self):
        for zoom, phase in [(.6, "initial"), (1, "initial"), (1, "bottom")]:
            frame = snapshot("duo-unfolded-wide", zoom, bottom=phase == "bottom")
            capture.check_geometry(frame, "duo-unfolded-wide", phase)
            for page in frame["pages"].values():
                page["top"] = 0 if zoom < 1 else page["top"] + 8
            with self.subTest(zoom=zoom, phase=phase), self.assertRaisesRegex(AssertionError, "bounds"):
                capture.check_geometry(frame, "duo-unfolded-wide", phase)

        ipad = snapshot("ipad-mini-landscape", .6)
        capture.check_geometry(ipad, "ipad-mini-landscape")
        for page in ipad["pages"].values():
            page["top"] = (ipad["readingBounds"]["height"] - page["height"]) / 2
        with self.assertRaisesRegex(AssertionError, "bounds"):
            capture.check_geometry(ipad, "ipad-mini-landscape")

    def test_requested_pages_are_not_the_previous_spread(self):
        for posture in capture.MODES:
            with self.subTest(posture=posture):
                frame = snapshot(posture, page=6)
                self.save(frame)
                capture.verify(self.png, self.metadata, 100, posture=posture, expected_page=6)
                with self.assertRaisesRegex(AssertionError, "wrong requested Quran pages"):
                    capture.assert_capture_state(snapshot(posture), expected_page=6)
                wrong_neighbor = copy.deepcopy(frame)
                if len(frame["pages"]) == 2:
                    wrong_neighbor["pages"]["5"] = wrong_neighbor["pages"].pop("7")
                    with self.assertRaisesRegex(AssertionError, "wrong requested Quran pages"):
                        capture.assert_capture_state(wrong_neighbor, expected_page=6)

    def test_ipad_landscape_keeps_legacy_full_viewport_at_100(self):
        frame = snapshot("ipad-mini-landscape", page=6)
        self.save(frame)
        capture.verify(self.png, self.metadata, 100, posture="ipad-mini-landscape", expected_page=6)
        self.assertFalse(frame["fit"])
        self.assertEqual(frame["readingBounds"], rect(0, 0, 1133, 744))
        self.assertEqual(frame["pages"]["6"]["width"], 566)
        self.assertGreater(frame["scroll"]["max"], 0)
        frame["zoom"] = .8
        with self.assertRaisesRegex(AssertionError, "wrong actual rendered zoom"):
            capture.assert_capture_state(frame, expected_zoom=100)

    def test_ipad_final_png_rejects_dimmed_overlay_despite_valid_geometry(self):
        for posture in ("ipad-mini", "ipad-mini-landscape"):
            with self.subTest(posture=posture):
                frame = snapshot(posture, page=6)
                self.save(frame)
                result = capture.verify(self.png, self.metadata, 100, posture=posture, expected_page=6)
                self.assertGreaterEqual(result["near_white_fraction"], 0.20)
                with Image.open(self.png) as image:
                    image.point(lambda channel: round(channel * 0.8)).save(self.png)
                # A dimmed permission overlay leaves the page's geometry,
                # texture and bright edges intact enough for the older checks.
                capture.check_geometry(frame, posture)
                with self.assertRaisesRegex(AssertionError, "possible obscuring overlay"):
                    capture.verify(self.png, self.metadata, 100, posture=posture, expected_page=6)

    def test_duo_touches_require_clear_paper_even_when_geometry_passes(self):
        import capture_reader_endpoint
        frame = snapshot("duo-folded", page=6)
        self.save(frame)
        # Reuse the printed-paper pattern from the iPad overlay regression.
        with Image.open(self.png) as image:
            draw = ImageDraw.Draw(image)
            for y in range(24, 500, 32):
                draw.rectangle((12, y, 355, y + 16), fill="white")
            image.save(self.png)
        capture_reader_endpoint.assert_clear_duo_page(self.png, frame)
        with Image.open(self.png) as image:
            image.point(lambda channel: round(channel * 0.8)).save(self.png)
        capture.check_geometry(frame, "duo-folded")
        with self.assertRaisesRegex(AssertionError, "possible obscuring overlay"):
            capture_reader_endpoint.assert_clear_duo_page(self.png, frame)

    def test_duo_book_uses_bottom_strip_without_crossing_hinge(self):
        frame = snapshot("duo-half-open-book", page=6, centered_book=True)
        self.save(frame)
        capture.verify(self.png, self.metadata, 100, posture="duo-half-open-book", expected_page=6)
        self.assertEqual(frame["safeRegions"][0]["height"], 635)
        self.assertTrue(all(r["height"] == 669 for r in frame["regions"]))
        for page in frame["pages"].values():
            self.assertLess(669 - capture.bounds(page)[3], 1 / 3)
            self.assertAlmostEqual(page["width"] / page["height"], ASPECT)
        old_gutter = copy.deepcopy(frame)
        old_gutter["readingBounds"]["height"] -= 34
        for r in old_gutter["regions"]:
            r["height"] -= 34
        with self.assertRaisesRegex(AssertionError, "reading bounds"):
            capture.check_geometry(old_gutter, "duo-half-open-book")

    def test_duo_book_extension_does_not_cover_a_real_footer_cutout(self):
        frame = snapshot("duo-half-open-book", centered_book=True)
        frame["frameworkFeatures"] = [dict(
            bounds=rect(0, 650, 455.5, 19), type="cutout", state="unknown"
        )]
        frame["regions"] = copy.deepcopy(frame["safeRegions"])
        frame["readingBounds"] = rect(0, 0, 951, 635)
        width = 635 * ASPECT
        for page, panel in zip(["5", "4"], frame["regions"]):
            frame["pages"][page] = rect(panel["left"] + (panel["width"] - width) / 2, 0, width, 635)
        self.save(frame)
        capture.verify(self.png, self.metadata, 100, posture="duo-half-open-book")

    def test_fresh_scrolled_capture_uses_visible_edges(self):
        before = snapshot("duo-unfolded-wide")
        after = snapshot("duo-unfolded-wide", bottom=True)
        self.assertEqual(after["readingBounds"]["height"], after["viewport"]["height"])
        for page in after["pages"].values():
            self.assertAlmostEqual(page["top"] + page["height"], after["viewport"]["height"])
        self.save(after)
        capture.verify(
            self.png,
            self.metadata,
            100,
            "spread",
            posture="duo-unfolded-wide",
            phase="bottom",
            before=before,
        )
        for error in (
            "timestamp",
            "page turn",
            "one stationary leaf",
            "no movement",
            "short extent",
            "unsettled",
        ):
            with self.subTest(error=error), self.assertRaises(AssertionError):
                bad = copy.deepcopy(after)
                if error == "timestamp":
                    bad["timestamp"] = before["timestamp"]
                if error == "page turn":
                    bad["pages"] = {str(int(p) + 2): v for p, v in bad["pages"].items()}
                if error == "one stationary leaf":
                    bad["pages"]["5"]["top"] = 0
                if error == "no movement":
                    bad["scroll"]["offset"] = 0
                if error == "short extent":
                    bad["scroll"]["max"] /= 2
                if error == "unsettled":
                    bad["scroll"]["settled"] = False
                capture.check_geometry(bad, "duo-unfolded-wide", "bottom")
                capture.check_pair(before, bad, "bottom")

    def test_wrong_sizing_or_raw_geometry(self):
        for error in (
            "proportional",
            "narrow at minimum",
            "safe height",
            "dock trim",
            "double right inset",
            "stale native",
            "unexpected tab",
            "wrong zoom",
            "missing page",
            "blank",
            "wrong display",
        ):
            with self.subTest(error=error), self.assertRaises(AssertionError):
                data = snapshot(z=0.7 if error == "narrow at minimum" else 1)
                page = data["pages"]["4"]
                if error == "proportional":
                    page["height"] = page["width"] / ASPECT
                if error == "narrow at minimum":
                    page["width"] *= 0.7
                if error == "safe height":
                    page["height"] -= 34
                if error == "dock trim":
                    data["readingBounds"]["height"] -= 100
                    page["height"] -= 100
                if error == "double right inset":
                    for r in [data["safeRegions"][0], data["readingBounds"], page]:
                        r["width"] -= 84
                if error == "stale native":
                    data["native"]["viewport"]["width"] -= 50
                if error == "unexpected tab":
                    data["controls"]["Open navigation"] = copy.copy(data["navigation"])
                if error == "missing page":
                    data["pages"].clear()
                self.save(data, blank=error == "blank")
                if error == "wrong display":
                    Image.new("RGB", (100, 100)).save(self.png)
                capture.verify(
                    self.png,
                    self.metadata,
                    70 if error in ("wrong zoom", "narrow at minimum") else 100,
                    "single",
                    posture="duo-folded",
                    phase="idle",
                )

    def test_landscape_fit_cap_and_missing_scroll(self):
        for error in ("height cap", "no scroll", "dock trim", "bottom gesture gutter"):
            with self.subTest(error=error), self.assertRaises(AssertionError):
                data = snapshot("duo-unfolded-wide")
                if error == "height cap":
                    for p in data["pages"].values():
                        p.update(width=635 * ASPECT, height=635)
                if error == "no scroll":
                    data["scroll"] = None
                if error == "dock trim":
                    data["readingBounds"] = dict(data["readingBounds"], width=820)
                if error == "bottom gesture gutter":
                    data["readingBounds"]["height"] -= 34
                    data["scroll"]["viewport"]["height"] -= 34
                    data["scroll"]["max"] += 34
                capture.check_geometry(data, "duo-unfolded-wide")

    def test_hinge_and_raw_divisions(self):
        for error in ("cross hinge", "overflow panel", "missing division"):
            with self.subTest(error=error), self.assertRaises(AssertionError):
                data = snapshot("duo-half-open-book")
                if error == "cross hinge":
                    data["pages"]["4"]["left"] = 410
                if error == "overflow panel":
                    data["pages"]["5"]["top"] = -10
                if error == "missing division":
                    data["native"]["divisions"].clear()
                capture.check_geometry(data, "duo-half-open-book")

    def test_nav_mask_is_limited_to_measured_footprint(self):
        data = snapshot("duo-unfolded-portrait")
        data.update(
            navigation=rect(0, 550, 382, 94),
            navigationExpanded=True,
            controls={"Collapse navigation": rect(155, 550, 72, 24)},
        )
        self.save(data)
        capture.verify(self.png, self.metadata, 100)
        image = Image.open(self.png)
        ImageDraw.Draw(image).rectangle((0, 0, data["viewport"]["width"] - 1, 5), fill="black")
        image.save(self.png)
        with self.assertRaisesRegex(AssertionError, "missing paper edge"):
            capture.verify(self.png, self.metadata, 100)

    def test_state_and_freshness(self):
        data = snapshot()
        after = datetime(2026, 11, 19, 11, 0, 2, tzinfo=timezone.utc).timestamp()
        with self.assertRaisesRegex(AssertionError, "stale rendered"):
            capture.assert_capture_state(data, 100, "single", after)
        with self.assertRaises(AssertionError):
            capture.check_posture(data, "duo-unfolded-portrait", None)
        with self.assertRaises(AssertionError):
            capture.check_posture(
                data, "duo-folded", dict(activeScreen="main", hingeAngle=180, orientation="portrait")
            )
        with self.assertRaisesRegex(AssertionError, "reading mode"):
            capture.assert_capture_state(data, 100, "spread")
