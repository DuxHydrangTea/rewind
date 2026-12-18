#!/usr/bin/env python3
"""Read-only release notes, selected-build provenance, and local artifact sizes."""
import argparse
import json
import os
from pathlib import Path
import re
import stat
import sys

# Importing the catalogue must not create __pycache__ in the checked-out or
# extracted release. The commands have no destination paths or write modes.
sys.dont_write_bytecode = True

ROOT = Path(__file__).resolve().parent.parent
MAX_ARTIFACT_BYTES = 32 * 1024 * 1024  # Match the catalogue's per-file caps.
STATUSES = frozenset({
    "verified", "consistent", "missing-binary", "missing-archive", "mismatch",
    "invalid", "unsupported", "unknown",
})
EVIDENCE = frozenset({"release-pin", "manifest-only", "supplied-binary", "none"})
HEX_256 = re.compile(r"[0-9a-f]{64}")
HEX_TREE = re.compile(r"[0-9a-f]{40}|[0-9a-f]{64}")

# Factual deltas from the release sections in CHANGELOG.md and the packaged
# source. The maximum room schema does not imply all exported rooms use it.
RELEASES = (
    ("Điều khiển và Workshop",
     "Lưu phím Anh/Việt, tập ở checkpoint, sửa phòng và nhảy đến mốc chết trong replay.", 2),
    ("Luyện tập và replay",
     "Thêm ba bài luyện, dấu tập trong RAM, nhập/xuất phòng và đánh dấu replay.", 3),
    ("Ga Gió",
     "Bảy phòng dùng luồng gió, bục sập và băng tải chở bóng.", 4),
    ("Sổ Hành trình và Thử thách",
     "Tra phòng đã ghé và thử giới hạn bóng, nhảy hoặc thời gian; kỷ lục thử thách lưu riêng.", 5),
    ("Đo và giữ nhịp khung hình",
     "Thêm đo khung hình, giới hạn 30/60/120 FPS và xem replay dài theo từng phần.", 5),
    ("Hồ sơ tách riêng",
     "Thử bản cũ bằng hồ sơ mới, tạo và kiểm snapshot cục bộ trước khi khôi phục.", 5),
    ("Trạm Thủy Triều",
     "Bảy phòng có nước nông, dòng chảy, túi khí, van và bóng nổi.", 6),
    ("Xưởng Thử Máy",
     "Chơi năm phòng mẫu và đóng gói tối đa bảy phòng Workshop, có replay tùy chọn.", 6),
    ("Đài Nhịp",
     "Bảy phòng với cửa và sàn theo pha, công tắc đổi nhịp và phanh bằng bóng rắn.", 7),
    ("Tạm lưu chiến dịch",
     "Lưu rồi tiếp tục lượt Campaign xác minh theo đường chơi; Workshop có bản nháp riêng.", 7),
    ("Ga Cáp",
     "Bảy phòng với bám, nhả và đổi nhánh cáp; replay giữ đúng các sự kiện cáp.", 8),
    ("Chuyển lượt tạm lưu",
     "Xem trước chuyển Campaign từ LAN10/11 sang hồ sơ mới; thêm phông Việt có dấu.", 8),
    ("Tổ chức lại mã nguồn",
     "Tách các package Odin và cải thiện độ đọc; không đổi vật lý tua hay định dạng lưu.", 8),
    ("Liên Khu",
     "Bảy phòng ghép gió, nước, nhịp và cáp; E chỉ chọn một thiết bị trong tầm.", 8),
    ("Tỷ lệ dựng cảnh",
     "Cảnh có tỷ lệ 50/75/100%; HUD giữ độ phân giải gốc và vật lý không đổi.", 8),
    ("Dấu Vọng",
     "Bảy phòng dùng dấu vết phát lại không va chạm để kích cảm biến đúng kênh.", 9),
    ("Vệt & Máy",
     "Bảy phòng ghép dấu vọng với máy; gói RPK2 hỗ trợ phòng Workshop V9 có E phối hợp.", 9),
)
CURRENT = "rewind-lan-18"
KNOWN_BUILDS = tuple(f"rewind-lan-{n}" for n in range(1, len(RELEASES)+2))


def notes_rows():
    output = []
    for n, (title, summary, schema) in enumerate(RELEASES, 1):
        layouts = [] if n < 8 else ["RPK1"] if n < 17 else ["RPK1", "RPK2"]
        output.append({
            "build": KNOWN_BUILDS[n-1],
            "title": title,
            "summary": summary,
            "layout_capabilities": {"workshop_room_max_schema": schema, "pack_formats": layouts},
        })
    return output


def _edition(build):
    if build == CURRENT:
        # This catalogue change does not introduce a Workshop or Pack schema.
        return {
            "build": CURRENT,
            "title": "Danh mục phiên bản",
            "summary": "Xem bản cục bộ, báo cáo ngoại tuyến và tổng byte của bản phát hành.",
            "layout_capabilities": {"workshop_room_max_schema": 9, "pack_formats": ["RPK1", "RPK2"]},
        }
    return next((row for row in notes_rows() if row["build"] == build), None)


def _allowed_text(value, allowed, fallback):
    return value if isinstance(value, str) and value in allowed else fallback


def _match(value, pattern):
    return value if isinstance(value, str) and pattern.fullmatch(value) else None


def _bytesize(value):
    return value if type(value) is int and 0 <= value <= MAX_ARTIFACT_BYTES else None


def edition_report(build, catalogue):
    release = _edition(build)
    if release is None:
        raise ValueError("unrecognized build")
    source = catalogue.row(build)
    if not isinstance(source, dict) or source.get("build") != build:
        source = {}
    status = _allowed_text(source.get("status"), STATUSES, "unknown")
    evidence = _allowed_text(source.get("evidence"), EVIDENCE, "none")
    # A candidate can advertise any Git tree in its own manifest. Only the
    # built-in release pin plus a successful catalogue check is attestation.
    binary = _match(source.get("binary_sha256"), HEX_256)
    archive = _match(source.get("archive_sha256"), HEX_256)
    tree = _match(source.get("source_tree"), HEX_TREE) if (
        status == "verified" and evidence == "release-pin" and binary and archive
    ) else None
    # Intentionally do not serialize the full catalogue row, its diagnostic
    # text, filesystem paths, external metadata, or user profile fields.
    return {
        "schema": 1,
        **release,
        "status": status,
        "evidence": evidence,
        "binary_sha256": binary,
        "archive_sha256": archive,
        "source_tree": tree,
        "binary_bytes": _bytesize(source.get("binary_bytes")),
        "archive_bytes": _bytesize(source.get("archive_bytes")),
    }


def byte_usage(root):
    """Stat at most 36 fixed names, without traversing directories or links."""
    result = {
        "basis": "logical_bytes", "status": "unavailable",
        "binary_count": 0, "binary_bytes": 0, "archive_count": 0, "archive_bytes": 0,
        "total_count": 0, "total_bytes": 0, "excluded": 0,
    }
    flags = os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW | os.O_CLOEXEC
    try:
        fd = os.open(Path(root)/"dist", flags)
    except OSError:
        return result
    try:
        result["status"] = "available"
        for build in KNOWN_BUILDS:
            for kind, leaf in (("binary", build), ("archive", f"{build}-linux-x86_64.tar.gz")):
                try:
                    info = os.stat(leaf, dir_fd=fd, follow_symlinks=False)
                except FileNotFoundError:
                    continue
                except OSError:
                    result["excluded"] += 1
                    continue
                if not stat.S_ISREG(info.st_mode) or info.st_nlink != 1 or _bytesize(info.st_size) is None:
                    result["excluded"] += 1
                    continue
                result[f"{kind}_bytes"] += info.st_size
                result[f"{kind}_count"] += 1
        result["total_count"] = result["binary_count"] + result["archive_count"]
        result["total_bytes"] = result["binary_bytes"] + result["archive_bytes"]
        return result
    finally:
        os.close(fd)


class _Parser(argparse.ArgumentParser):
    def error(self, message):
        # argparse's default includes arbitrary argument strings; leave them
        # out, even on a failed call redirected to a report.
        raise ValueError("Lệnh hoặc mã bản không hợp lệ. Xem --help.")


def _parser():
    parser = _Parser(description=__doc__, allow_abbrev=False)
    actions = parser.add_subparsers(dest="action", required=True)
    notes = actions.add_parser("notes", help="Ghi chú ngắn của LAN1–17", allow_abbrev=False)
    notes.add_argument("build", nargs="?")
    report = actions.add_parser("report", help="Dữ liệu kiểm chứng của đúng một bản", allow_abbrev=False)
    report.add_argument("build")
    usage = actions.add_parser("usage", help="Tổng byte tệp phát hành đếm được", allow_abbrev=False)
    for command in (notes, report, usage):
        command.add_argument("--json", action="store_true", help="JSON UTF-8 thay cho văn bản")
    return parser


def run(argv=None, *, root=ROOT):
    try:
        args = _parser().parse_args(argv)
        if args.action == "notes":
            if args.build not in (None, *KNOWN_BUILDS[:-1]):
                raise ValueError("unknown notes build")
            payload = [row for row in notes_rows() if args.build in (None, row["build"])]
            text = "\n".join(f'{row["build"]} · {row["title"]}: {row["summary"]}' for row in payload)
        elif args.action == "report":
            if args.build not in KNOWN_BUILDS:
                raise ValueError("unknown report build")
            from rewind_versions import Catalogue
            payload = edition_report(args.build, Catalogue(root=root))
            caps = payload["layout_capabilities"]
            lines = [
                f'{payload["build"]} · {payload["title"]}',
                payload["summary"],
                f'Trạng thái: {payload["status"]} / {payload["evidence"]}',
                f'Workshop tối đa V{caps["workshop_room_max_schema"]}; Pack: {", ".join(caps["pack_formats"]) or "chưa có"}',
                f'SHA-256 bản chạy: {payload["binary_sha256"] or "không có"}',
                f'SHA-256 gói nén: {payload["archive_sha256"] or "không có"}',
                f'Cây nguồn Git đã đối chiếu: {payload["source_tree"] or "chưa xác nhận"}',
            ]
            text = "\n".join(lines)
        else:
            payload = byte_usage(root)
            text = "Không thấy thư mục phát hành hợp lệ." if payload["status"] == "unavailable" else (
                f'{payload["total_count"]} tệp / {payload["total_bytes"]} byte logic '
                f'({payload["binary_bytes"]} bản chạy + {payload["archive_bytes"]} gói nén); '
                f'{payload["excluded"]} tệp đúng tên bị loại. Không phải số block đĩa đã cấp.'
            )
    except ValueError:
        print("Lệnh hoặc mã bản không hợp lệ. Xem --help.", file=sys.stderr)
        return 2
    except (OSError, ImportError):
        print("Không thể đọc danh mục bản phát hành.", file=sys.stderr)
        return 2
    print(json.dumps(payload, sort_keys=True, ensure_ascii=False) if args.json else text)
    return 0


if __name__ == "__main__":
    raise SystemExit(run())
