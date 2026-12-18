"""Build per-line ayah regions from the original WebP packs and measured landmarks.

Run with Python 3.10+, numpy and opencv-python:
    python tool/cv_work/build_variant_geometry.py PATH_TO_PACKS

variant_markers.json records the inner frame and verse endings measured in
each scan, in WebP file order. Regular rows are [page, width, height, left,
right, [x1,y1,...]] at analysis resolution. The centres are in reading order,
including in inverted juz panels. The decorated first spreads have custom
line edges and [left,right,cut1,...] per line. Cuts are the left side of
the ending medallion, so the numeral belongs to the verse it concludes.
These measurements are specific to the packs pinned in MushafEdition.
"""
import argparse
import json
import zipfile
from pathlib import Path

import cv2
import numpy as np

HERE = Path(__file__).resolve().parent
ASSETS = HERE.parents[1] / "assets" / "arabic-text"
LANDMARKS = HERE / "variant_markers.json"

# Some surah titles are printed at the foot of the preceding page. In
# several 16-line scans a single panel combines the title and Bismillah.
DOUBLE_16 = {21, 22, 28, 30, 31, 34, 36, 37, 43, 46, 49, 50, 51, 56, 58,
             59, 60, 61, 62, 63, 64, 67, 70, 78, 79, 80, 104, 110, 111, 113, 114}
TITLE_BEFORE = {
    "indopak_classic_11": {16, 39, 53, 63, 66, 70, 79, 94},
    "madani_tajweed_15": {4, 10, 22, 23, 24, 26, 27, 32, 33, 37, 38,
                          45, 47, 53, 60, 64, 65, 80, 82, 86, 91},
    "madani_shamarly_15": {8, 13, 31, 33, 46, 63, 76, 77, 79, 94, 98, 106, 109},
}


def header_height(edition, surah):
    if edition.endswith("_16"):
        return 2 if surah in DOUBLE_16 else 1
    if edition.endswith("_11"):
        return int(surah not in TITLE_BEFORE[edition])
    if surah in TITLE_BEFORE.get(edition, ()):
        return 1
    title = 2 if edition == "madani_shamarly_15" else 1
    return title + int(surah != 9)


def verses(page_map):
    return {int(p): [(s, a) for s, first, last in ranges
                     for a in range(first, last + 1)]
            for p, ranges in page_map.items()}


def row_bounds(img, spec, left, right, markers, edition):
    """Find the thin printed rules or the clear space between baselines."""
    pitch = spec["pitch"]
    n = spec["lines"]
    ref = spec["top"] + pitch * np.arange(n + 1)
    profile = img[:, left+6:right-6].mean(axis=1)
    yy = np.arange(len(profile))
    ruled = edition.startswith("indopak")
    if ruled:
        # Rule darkness relative to the paper just above and below. Fit a
        # shared pitch first so a panel edge cannot move a neighbouring row.
        strength = (np.roll(profile, 3) + np.roll(profile, -3)) / 2 - profile
        # The colour 15-line print has very faint rules, but a strong double
        # frame. Its top edge varies by over 20 pixels between some scans.
        framed = edition == "indopak_tajweed_15"
        if framed:
            top = np.flatnonzero(profile[30:69] < 135) + 30
            bottom = np.flatnonzero(profile[784:807] < 135) + 784
            if top.size and bottom.size:
                ref = np.linspace(top[-1], bottom[0], n+1)
        candidates = []
        for k, y in enumerate(ref[1:-1], 1):
            j = int(np.argmax(strength - 0.16 * (yy-y)**2))
            if strength[j] > 22 and abs(j-y) <= 21:
                candidates.append((k, j-y))
        if not framed and len(candidates) >= 4:
            for _ in range(2):
                xs, ys = np.asarray(candidates).T
                fit = np.polyfit(xs, ys, 1)
                delta = np.polyval(fit, np.arange(n + 1))
                kept = [(k, d) for k, d in candidates if abs(d-delta[k]) <= 4]
                if len(kept) < 4:
                    break
                candidates = kept
            if abs(fit[0]) < 2.1:
                ref += delta
        edges = []
        for y in ref:
            j = int(np.argmax(strength - 1.1 * (yy-y)**2))
            edges.append(j if strength[j] > 14 and abs(j-y) <= 6 else round(y))
    else:
        # Track small vertical scan shifts using the printed numbers, then
        # refine each boundary independently between the two text rows.
        if markers:
            shift = np.median([y-spec["marker_y"]-k*pitch for k, x, y in markers])
            ref += np.clip(shift, -8, 8)
        smooth = np.convolve(profile, [0.25, 0.5, 0.25], mode="same")
        edges = [int(np.argmax(smooth - 0.065*(yy-y)**2)) for y in ref]
    bounds = []
    for y, z in zip(edges, edges[1:]):
        pad = 2 if ruled else 1
        a, b = y+pad, z-pad
        # Keep the vowel marks and leave a small buffer at the line edges.
        ink = np.flatnonzero(profile[a:b] < 251)
        if ink.size:
            a, b = a+max(0, int(ink[0])-2), min(b, a+int(ink[-1])+3)
        bounds.append((a, b))
    return bounds


def opening_rows(page, keys):
    p, w, h, edges, rows = page
    rects = [[] for _ in keys]
    idx = 0
    for k, row in enumerate(rows):
        if not row:
            continue
        left, right, *cuts = row
        for cut in cuts:
            rects[idx].append((cut, edges[k]+1, right, edges[k+1]-1))
            idx += 1
            right = cut
        if right > left:
            rects[idx].append((left, edges[k]+1, right, edges[k+1]-1))
    assert idx == len(keys), p
    return encode(keys, rects, w, h)


def encode(keys, rects, w, h):
    result = []
    for (s, a), boxes in zip(keys, rects, strict=True):
        assert boxes, (s, a)
        row = [s, a]
        for l, t, r, b in boxes:
            assert 0 <= l < r <= w and 0 <= t < b <= h, (s, a, l, t, r, b)
            row.extend([round(l*1000/w), round(t*1000/h),
                        round(r*1000/w), round(b*1000/h)])
        result.append(row)
    return result


def regular_rows(edition, spec, page, img, index):
    p, w, h, left, right, xy = page
    keys = index[p]
    markers = [(round((y-spec["marker_y"])/spec["pitch"]), x, y)
               for x, y in zip(xy[::2], xy[1::2], strict=True)]
    continues = p+1 in index and index[p+1][0] == keys[-1]
    assert len(markers) == len(keys)-int(continues), (edition, p)
    bounds = row_bounds(img, spec, left, right, markers, edition)
    extents = []
    for a, b in bounds:
        # Exclude vertical frame lines. Short closing lines are often centred.
        band = img[a+3:b-3, left+3:right-3]
        ink = np.flatnonzero((band < 205).sum(axis=0) >= 2)
        if ink.size:
            extents.append((left+int(ink[0]), min(right, left+int(ink[-1])+7)))
        else:
            extents.append((left, right))

    rects = []
    start, edge = 0, right
    for j, (s, a) in enumerate(keys):
        if a == 1 and (j or index[p-1][-1] != (s, a)):
            start = (markers[j-1][0]+1 if j else 0) + header_height(edition, s)
            edge = right
        if j < len(markers):
            last, x, y = markers[j]
            # Small isolated words (often a single waw) can occupy the
            # remaining space after an ayah number at the far left.
            wraps = x-left <= spec["left_limit"]
            if edition == "indopak_classic_13" and x-left == 35:
                wraps = p not in (520, 814, 818)
            if edition == "indopak_classic_13" and p == 106 and x-left == 38:
                wraps = True
            # In these two prints the final two verses have their own
            # centred lines, with white space to the left of both numbers.
            if (s, a) == (114, 5) and edition in ("madani_1441h_15", "madani_tajweed_15"):
                wraps = True
            # The mark after 57:13 is absent in the Classic 15-line scan.
            # Its landmark is the word break before ينادونهم on file 540.
            cut = left if wraps else x-spec["radius"]
        else:
            last, cut = spec["lines"]-1, left
        assert start <= last, (edition, p, s, a, start, last)
        boxes = []
        for k in range(start, last+1):
            t, b = bounds[k]
            l, r = extents[k]
            if k == start:
                r = min(edge, r)
            if k == last and cut > left:
                l = cut
            boxes.append((l, t, r, b))
        rects.append(boxes)
        start, edge = (last+1, right) if cut == left else (last, cut)
    return encode(keys, rects, w, h)


def build(edition, spec, index, archive):
    result = {}
    ratios = {}

    def read(p):
        data = np.frombuffer(archive.read(f"{p}.webp"), np.uint8)
        grey = cv2.imdecode(data, cv2.IMREAD_GRAYSCALE)
        ratios[p] = round(grey.shape[1] / grey.shape[0], 7)
        return grey

    for page in spec["opening"]:
        p = page[0]
        read(p)
        result[p] = opening_rows(page, index[p])
    for page in spec["pages"]:
        p, w, h = page[:3]
        img = cv2.resize(read(p), (w, h), interpolation=cv2.INTER_AREA)
        result[p] = regular_rows(edition, spec, page, img, index)
        for j, (x, y) in enumerate(zip(page[-1][::2], page[-1][1::2])):
            left, top, right, bottom = result[p][j][-4:]
            assert left <= x*1000/w < right and top <= y*1000/h < bottom, (edition, p, j)
    assert list(result) == list(index)
    assert len(set(key for keys in index.values() for key in keys)) == 6236
    result["_ratios"] = ratios
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("packs", type=Path)
    args = parser.parse_args()
    for edition, spec in json.loads(LANDMARKS.read_text()).items():
        index = verses(json.loads((ASSETS / f"{edition}_page_map.json").read_text()))
        with zipfile.ZipFile(args.packs / f"quran_{edition}.zip") as archive:
            result = build(edition, spec, index, archive)
        path = ASSETS / f"{edition}_ayah_rects.json"
        path.write_text(json.dumps(result, separators=(",", ":")), encoding="utf-8")
        print(edition, len(index), "pages")


if __name__ == "__main__":
    main()
