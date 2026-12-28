"""release.yml.tmpl calls this in 导出效果样本 after the simulator unit tests."""
import argparse
import hashlib
import json
from pathlib import Path
import platform
import struct
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parent.parent
PHOTOS = {
    "cat": "742c6037b21e24ff309ebd3c8564b3c8b87dcd8ffc7076a777b8f9d4757a655f",
    "dog": "f6c36a994d03608eebc3dddd0ba6216cc40933ed760f68fa49a23bc18063e32a",
    "rabbit": "7b480519cf09467d965dd5dc15eab8a0e879778bc449584ad8af90fc942fcc64",
    "bird": "80bf115dbb55dc41cacc301f5ee7e8c1f1adb6c521032a5125a51e027e1aed0a",
    "toy": "f803e2cd434e09cf7232d99ca60ae60778af937b7504d1dbaf44bb2b89bbe85d",
}


def check_inputs():
    folder = ROOT / "samples/input"
    if {p.name for p in folder.iterdir()} != {name + ".jpg" for name in PHOTOS}:
        raise ValueError("Unexpected contents in samples/input")
    for name, digest in PHOTOS.items():
        photo = folder / (name + ".jpg")
        if photo.is_symlink() or hashlib.sha256(photo.read_bytes()).hexdigest() != digest:
            raise ValueError(f"Unexpected sample file: {name}")


def validate(record, name, target):
    if record["sample"] != name or record["foreground"] not in ("vision", "wholeImage", "visionUnavailable"):
        raise ValueError(f"Unexpected source: {name}")
    expected_boards = [(framing, n) for framing in ("full", "head") for n in (29, 52)]
    if [(b["framing"], b["side"]) for b in record["boards"]] != expected_boards:
        raise ValueError(f"Unexpected framing or board: {name}")
    for board in record["boards"]:
        n = board["side"]
        prefix = f"{name}-{n}" if board["framing"] == "full" else f"{name}-head-{n}"
        if type(board["landmarksUsed"]) is not bool:
            raise ValueError(f"Invalid landmark flag: {prefix}")
        counts = board["counts"]
        if not (1 <= len(counts) <= 14 and all(type(v) is int and v > 0 for v in counts.values())
                and sum(counts.values()) == board["total"] <= (n - 2) ** 2):
            raise ValueError(f"Invalid bead count: {prefix}")
        grid = n * (68 if n == 29 else 52)
        chart = (grid + 224, grid + 440 + 96 * ((len(counts) + 6) // 7))
        for kind, size in (("chart", chart), ("charm", (1800, 1800))):
            expected = f"{prefix}-{kind}.png"
            if board[kind] != expected:
                raise ValueError(f"Expected {expected}")
            with (target / expected).open("rb") as stream:
                header = stream.read(24)
                stream.seek(-12, 2)
                tail = stream.read()
            if (header[:16] != b"\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR"
                    or struct.unpack(">II", header[16:]) != size
                    or tail != b"\0\0\0\0IEND\xaeB\x60\x82"):
                raise ValueError(f"Invalid PNG or dimensions: {expected}")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("xcresult", type=Path)
    parser.add_argument("destination", type=Path)
    parser.add_argument("--effects", action="store_true", required=True)
    args = parser.parse_args()
    if not args.xcresult.is_dir():
        parser.error("Missing unit test result bundle")
    check_inputs()
    target = args.destination.resolve() / "effect"
    target.mkdir(parents=True, exist_ok=False)
    engine = ROOT / "BeadKit"
    report = {"samples": [], "errors": [], "paletteLicense": (engine / "BeadColors-LICENSE.txt").read_text(encoding="utf-8")}
    with tempfile.TemporaryDirectory() as temp:
        program = Path(temp) / "export-beads"
        subprocess.run(["xcrun", "--sdk", "macosx", "swiftc", "-swift-version", "5",
                        "-target", f"{platform.machine()}-apple-macosx14.0", "-parse-as-library", "-O",
                        *sorted(engine.glob("*.swift")), ROOT / "ci/cutout.swift", "-o", program],
                       check=True, cwd=ROOT, timeout=360)
        for name, digest in PHOTOS.items():
            photo = ROOT / "samples/input" / (name + ".jpg")
            receipt = Path(temp) / f"{name}.json"
            try:
                subprocess.run([program, photo, target, receipt], cwd=ROOT, check=True, timeout=180)
                record = json.loads(receipt.read_text(encoding="utf-8"))
                validate(record, name, target)
                record["sha256"] = digest
                report["samples"].append(record)
                print(f"{name}: {record['foreground']}, 2 framings x 2 boards, 8 PNGs", flush=True)
                if record["foreground"] == "visionUnavailable":
                    report["errors"].append(f"{name}: Vision failed, exported whole-image fallback")
            except (subprocess.SubprocessError, OSError, ValueError, KeyError, TypeError) as error:
                report["errors"].append(f"{name}: {error}")
    # This exact path enables the template's flow_shots upload even when flow=false.
    (target / "effect.json").write_text(json.dumps(report, indent=2, sort_keys=True), encoding="utf-8")
    if report["errors"]:
        raise SystemExit("\n".join(report["errors"]))


if __name__ == "__main__":
    main()
