#!/usr/bin/env python3
"""Kiểm tra String Catalog (Localizable.xcstrings): mọi chuỗi đều có bản dịch tiếng Anh.

Chạy trên Linux trong lint.yml (vài giây), để biết thiếu bản dịch ngay, không phải đợi ảnh tiếng
Anh trên máy macOS. Trên Windows: python ci/check-translations.py

Mỗi chuỗi phải:
- có bản tiếng Anh ở trạng thái "translated" và không rỗng (kể cả từng dạng số nhiều);
- giữ đúng các chỗ điền giá trị (%@, %lld, %1$@…): thiếu hay thừa thì app hiện sai chữ hoặc
  crash khi định dạng.
Chuỗi đánh dấu "shouldTranslate": false (ví dụ tên riêng) thì bỏ qua.
"""

import json
import re
import sys

PATH = sys.argv[1] if len(sys.argv) > 1 else "CIApp/Resources/Localizable.xcstrings"
LANGUAGE = "en"

# Chỗ điền giá trị kiểu printf: %@, %d, %lld, %.1f, %1$@… ("%%" là dấu % thật, không tính)
PLACEHOLDER = re.compile(r"%(?:\d+\$)?[-+ #0]*\d*(?:\.\d+)?(?:hh|h|ll|l|q|z|t|j|L)?[@dDuUxXoOfeEgGcCsSpaA]")


def placeholders(text):
    """Các chỗ điền giá trị, bỏ số thứ tự ("%1$@" và "%@" là cùng một loại)."""
    found = PLACEHOLDER.findall(text.replace("%%", ""))
    return sorted(re.sub(r"^%\d+\$", "%", p) for p in found)


def units(localization):
    """Mọi stringUnit của một ngôn ngữ: một cái, hoặc mỗi dạng (số nhiều, thiết bị) một cái."""
    if "stringUnit" in localization:
        yield "", localization["stringUnit"]
    for kind, cases in localization.get("variations", {}).items():
        for case, value in cases.items():
            yield from ((f" [{kind}.{case}{name}]", unit) for name, unit in units(value))


def main():
    with open(PATH, encoding="utf-8") as file:
        catalog = json.load(file)

    errors = []
    for key, entry in catalog["strings"].items():
        if entry.get("shouldTranslate") is False:
            continue
        localization = entry.get("localizations", {}).get(LANGUAGE)
        if localization is None:
            errors.append(f"Thiếu bản dịch: {key!r}")
            continue
        # Chuỗi nguồn là chính khoá (tiếng Việt), trừ khi catalog ghi bản tiếng Việt riêng
        source = entry.get("localizations", {}).get(catalog.get("sourceLanguage", ""), {})
        source_text = source.get("stringUnit", {}).get("value", key)
        found = False
        for suffix, unit in units(localization):
            found = True
            value = unit.get("value", "")
            if unit.get("state") != "translated" or not value.strip():
                errors.append(f"Chưa dịch xong{suffix}: {key!r} (state={unit.get('state')!r})")
            # Dạng số nhiều được phép bỏ số (ví dụ "one" → "1 job" viết thẳng), nên chỉ so chuỗi chính
            elif not suffix and placeholders(value) != placeholders(source_text):
                errors.append(
                    f"Chỗ điền giá trị không khớp: {key!r} {placeholders(source_text)} → {value!r} {placeholders(value)}")
        if not found:
            errors.append(f"Bản dịch rỗng: {key!r}")

    total = len(catalog["strings"])
    if errors:
        for error in errors:
            # Dạng ::error:: hiện thành chú thích đỏ trên trang PR
            print(f"::error file={PATH}::{error}")
        print(f"{len(errors)} lỗi trong {total} chuỗi.")
        return 1
    print(f"Đủ bản dịch tiếng Anh cho {total} chuỗi.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
