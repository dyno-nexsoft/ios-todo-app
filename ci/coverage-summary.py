#!/usr/bin/env python3
"""In độ phủ code (coverage) của app theo từng thư mục, dạng bảng Markdown cho tóm tắt CI.

Dùng trong ci.yml, máy chạy unit test:
    xcrun xccov view --report --json TestResults.xcresult > coverage.json
    python3 ci/coverage-summary.py coverage.json >> "$GITHUB_STEP_SUMMARY"

Chỉ để xem phần nào còn ít test, không làm đỏ CI. Độ phủ = số dòng code đã chạy qua khi test
chia cho số dòng code chạy được (không tính comment, dòng trống).
"""

import json
import sys
from collections import defaultdict

APP_TARGET = "CIApp.app"
SOURCE_ROOT = "/CIApp/"
# Module của package nội bộ (Bài 21): Packages/CIKit/Sources/<Module>/…
PACKAGE_ROOT = "/Packages/CIKit/Sources/"


def folder(path):
    """"…/CIApp/Features/Jobs/JobsView.swift" → "Features/Jobs"; file nằm thẳng trong CIApp/ → "(gốc)";
    file của package nội bộ → "CIKit/<Module>"."""
    if PACKAGE_ROOT in path:
        return "CIKit/" + path.split(PACKAGE_ROOT, 1)[1].split("/", 1)[0]
    relative = path.split(SOURCE_ROOT, 1)[-1]
    parts = relative.split("/")[:-1]
    if not parts:
        return "(gốc)"
    # Features/ có nhiều màn hình: tách đến cấp màn hình; thư mục khác gộp ở cấp đầu
    return "/".join(parts[:2]) if parts[0] == "Features" else parts[0]


def bar(ratio, width=10):
    filled = round(ratio * width)
    return "█" * filled + "░" * (width - filled)


def main():
    with open(sys.argv[1], encoding="utf-8") as file:
        report = json.load(file)

    targets = report.get("targets", [])
    # Code của app (CIApp.app) và của package nội bộ (Bài 21: có thể nằm trong CIApp.app hoặc thành target
    # riêng tuỳ cách Xcode liên kết). Bỏ target test (.xctest); mỗi file chỉ tính một lần.
    files = {}
    for target in targets:
        name = target.get("name", "")
        if name.endswith(".xctest"):
            continue
        for item in target.get("files", []):
            path = item.get("path", item.get("name", ""))
            if name == APP_TARGET or PACKAGE_ROOT in path:
                files.setdefault(path, item)
    if not files:
        names = ", ".join(t.get("name", "?") for t in targets)
        print(f"_Không thấy code của {APP_TARGET} trong báo cáo coverage (có: {names or 'không có'})._")
        return 0

    covered = defaultdict(int)
    executable = defaultdict(int)
    for path, item in files.items():
        key = folder(path)
        covered[key] += item.get("coveredLines", 0)
        executable[key] += item.get("executableLines", 0)

    total_covered = sum(covered.values())
    total_executable = sum(executable.values())
    total = total_covered / total_executable if total_executable else 0

    print(f"### Độ phủ code: {total:.0%} ({total_covered}/{total_executable} dòng)")
    print()
    print("| Thư mục | Độ phủ | | Dòng |")
    print("| --- | ---: | --- | ---: |")
    # Thư mục ít test nhất lên đầu: đó là chỗ nên viết thêm test
    rows = sorted(executable, key=lambda k: (covered[k] / executable[k] if executable[k] else 1, k))
    for key in rows:
        if not executable[key]:
            continue
        ratio = covered[key] / executable[key]
        print(f"| `{key}` | {ratio:.0%} | {bar(ratio)} | {covered[key]}/{executable[key]} |")
    print()
    print("_Tính cả unit test lẫn UI test trên máy này. Code SwiftUI chỉ được tính khi màn hình đó thật sự hiện ra._")
    return 0


if __name__ == "__main__":
    sys.exit(main())
