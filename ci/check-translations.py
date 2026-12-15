#!/usr/bin/env python3
"""Kiểm tra String Catalog (Localizable.xcstrings): mọi chuỗi đều có bản dịch tiếng Anh.

Chạy trên Linux trong lint.yml (vài giây), để biết thiếu bản dịch ngay, không phải đợi ảnh tiếng
Anh trên máy macOS. Trên Windows: python ci/check-translations.py
Test của chính script này: python ci/test-check-translations.py

Mỗi chuỗi phải:
- có bản tiếng Anh ở trạng thái "translated" và không rỗng, ở MỌI nhánh: chuỗi chính, từng dạng
  số nhiều (variations "plural"), từng loại thiết bị ("device"), từng substitution;
- giữ đúng các chỗ điền giá trị (%@, %lld, %1$@…) ở mọi nhánh: thiếu hay thừa thì app hiện sai chữ
  hoặc crash khi định dạng;
- nếu có dạng số nhiều: đủ các dạng mà tiếng Anh cần ("one", "other"), tên dạng đúng theo CLDR.
Chuỗi đánh dấu "shouldTranslate": false (ví dụ tên riêng) thì bỏ qua.

Hai cách viết số nhiều trong catalog (xem docs/bai-28-ban-dia-hoa.md):
- một số: "variations": {"plural": {"one": …, "other": …}}, mỗi dạng là cả câu, giữ nguyên %lld;
- nhiều số trong một câu: chuỗi chính "%#@running@ and %#@queued@." và "substitutions": mỗi tên
  (running, queued) có argNum (thứ tự tham số), formatSpecifier ("lld") và các dạng số nhiều viết
  bằng "%arg" ("%arg job is running").
"""

import json
import re
import sys

DEFAULT_PATH = "CIApp/Resources/Localizable.xcstrings"
LANGUAGE = "en"

# Chỗ điền giá trị kiểu printf: %@, %d, %lld, %.1f, %1$@… ("%%" là dấu % thật, không tính)
PLACEHOLDER = re.compile(r"%(?:\d+\$)?[-+ #0]*\d*(?:\.\d+)?(?:hh|h|ll|l|q|z|t|j|L)?[@dDuUxXoOfeEgGcCsSpaA]")

# Chỗ gọi substitution trong chuỗi chính: "%#@running@" hoặc có số thứ tự "%1$#@running@"
SUBSTITUTION = re.compile(r"%(?:\d+\$)?#@([A-Za-z0-9_.]+)@")

# Trong một dạng của substitution, số được viết là "%arg"
ARG = "%arg"

# Tên các dạng số nhiều theo CLDR (Unicode). Ngôn ngữ nào dùng dạng nào: xem bảng REQUIRED_PLURALS.
PLURAL_CATEGORIES = {"zero", "one", "two", "few", "many", "other"}

# Các dạng BẮT BUỘC của từng ngôn ngữ (CLDR, số nguyên). Tiếng Việt chỉ có "other"; tiếng Anh có
# "one" (1) và "other"; tiếng Nga có "one", "few", "many", "other"; tiếng Ả Rập có đủ sáu dạng.
REQUIRED_PLURALS = {
    "vi": {"other"},
    "en": {"one", "other"},
}


def placeholders(text):
    """Các chỗ điền giá trị, bỏ số thứ tự ("%1$@" và "%@" là cùng một loại), đã sắp xếp."""
    found = PLACEHOLDER.findall(text.replace("%%", ""))
    return sorted(re.sub(r"^%\d+\$", "%", p) for p in found)


def ordered_placeholders(text):
    """Chỗ điền giá trị theo THỨ TỰ THAM SỐ: "%2$@ %1$lld" → ["%lld", "%@"]."""
    by_position = {}
    for index, found in enumerate(PLACEHOLDER.findall(text.replace("%%", "")), start=1):
        position = re.match(r"^%(\d+)\$", found)
        by_position[int(position.group(1)) if position else index] = re.sub(r"^%\d+\$", "%", found)
    return [by_position[number] for number in sorted(by_position)]


def units(localization, path=""):
    """Mọi stringUnit của một nhánh: (tên nhánh, stringUnit, tên dạng số nhiều hoặc None).

    Một nhánh có `stringUnit` (một câu), hoặc `variations` (mỗi dạng một nhánh con, có thể lồng nhau:
    theo thiết bị rồi theo số nhiều).
    """
    if "stringUnit" in localization:
        yield path, localization["stringUnit"]
    for kind, cases in localization.get("variations", {}).items():
        for case, value in cases.items():
            yield from units(value, f"{path} [{kind}.{case}]")


def plural_sets(localization, path=""):
    """Mọi nhóm "plural" trong cây variations: (tên nhánh, tập các dạng có mặt)."""
    for kind, cases in localization.get("variations", {}).items():
        if kind == "plural":
            yield path, set(cases)
        for case, value in cases.items():
            yield from plural_sets(value, f"{path} [{kind}.{case}]")


def check_plurals(key, localization, language, path, errors):
    """Tên dạng số nhiều hợp lệ và đủ các dạng ngôn ngữ cần."""
    required = REQUIRED_PLURALS.get(language, {"other"})
    for where, cases in plural_sets(localization):
        unknown = cases - PLURAL_CATEGORIES
        if unknown:
            errors.append(f"Dạng số nhiều không có trong CLDR{path}{where}: {key!r} {sorted(unknown)}")
        missing = required - cases
        if missing:
            errors.append(f"Thiếu dạng số nhiều{path}{where}: {key!r} cần {sorted(missing)}")


def check_unit(key, unit, where, errors):
    """Một stringUnit đã dịch xong và không rỗng: trả về chữ của nó, chưa xong thì None."""
    value = unit.get("value", "")
    if unit.get("state") != "translated" or not value.strip():
        errors.append(f"Chưa dịch xong{where}: {key!r} (state={unit.get('state')!r})")
        return None
    return value


def expand_substitutions(value, substitutions):
    """Thay "%#@running@" bằng chỗ điền giá trị thật ("%lld") để so với chuỗi gốc."""
    def replace(match):
        substitution = substitutions.get(match.group(1))
        return "%" + substitution.get("formatSpecifier", "@") if substitution else match.group(0)
    return SUBSTITUTION.sub(replace, value)


def check_entry(key, entry, source_language, errors):
    localization = entry.get("localizations", {}).get(LANGUAGE)
    if localization is None:
        errors.append(f"Thiếu bản dịch: {key!r}")
        return
    # Chuỗi nguồn là chính khoá (tiếng Việt), trừ khi catalog ghi bản tiếng Việt riêng
    source = entry.get("localizations", {}).get(source_language, {})
    source_text = source.get("stringUnit", {}).get("value", key)
    expected = placeholders(source_text)
    arguments = ordered_placeholders(source_text)
    substitutions = localization.get("substitutions", {})

    found = False
    used = set()
    for where, unit in units(localization):
        found = True
        value = check_unit(key, unit, where, errors)
        if value is None:
            continue
        for name in SUBSTITUTION.findall(value):
            used.add(name)
            if name not in substitutions:
                errors.append(f"Không có substitution {name!r}{where}: {key!r}")
        actual = placeholders(expand_substitutions(value, substitutions))
        if actual != expected:
            errors.append(f"Chỗ điền giá trị không khớp{where}: {key!r} {expected} → {value!r} {actual}")
    if not found:
        errors.append(f"Bản dịch rỗng: {key!r}")
    check_plurals(key, localization, LANGUAGE, "", errors)

    for name, substitution in substitutions.items():
        where = f" [substitution {name}]"
        if name not in used:
            errors.append(f"Substitution không được dùng{where}: {key!r}")
        # argNum: substitution này thay cho tham số thứ mấy của chuỗi gốc; loại phải khớp ("lld" ↔ %lld)
        arg_num = substitution.get("argNum")
        if not isinstance(arg_num, int) or not 1 <= arg_num <= len(arguments):
            errors.append(f"argNum phải từ 1 đến {len(arguments)}{where}: {key!r} (argNum={arg_num!r})")
        elif arguments[arg_num - 1] != "%" + substitution.get("formatSpecifier", ""):
            errors.append(f"formatSpecifier không khớp tham số thứ {arg_num} của chuỗi gốc{where}: {key!r} "
                          f"({substitution.get('formatSpecifier')!r}, chuỗi gốc {arguments})")
        check_plurals(key, substitution, LANGUAGE, where, errors)
        has_unit = False
        for case, unit in units(substitution, where):
            has_unit = True
            value = check_unit(key, unit, case, errors)
            if value is None:
                continue
            # Trong substitution, số là "%arg"; ngoài nó ra không được có chỗ điền giá trị nào khác
            if ARG not in value:
                errors.append(f"Thiếu {ARG}{case}: {key!r} → {value!r}")
            others = placeholders(value.replace(ARG, ""))
            if others:
                errors.append(f"Chỗ điền giá trị thừa{case}: {key!r} → {value!r} {others}")
        if not has_unit:
            errors.append(f"Substitution rỗng{where}: {key!r}")


def check(catalog):
    """Danh sách lỗi của cả catalog (rỗng là đạt)."""
    errors = []
    source_language = catalog.get("sourceLanguage", "")
    for key, entry in catalog["strings"].items():
        if entry.get("shouldTranslate") is False:
            continue
        check_entry(key, entry, source_language, errors)
    return errors


def main(argv):
    path = argv[1] if len(argv) > 1 else DEFAULT_PATH
    with open(path, encoding="utf-8") as file:
        catalog = json.load(file)

    errors = check(catalog)
    total = len(catalog["strings"])
    if errors:
        for error in errors:
            # Dạng ::error:: hiện thành chú thích đỏ trên trang PR
            print(f"::error file={path}::{error}")
        print(f"{len(errors)} lỗi trong {total} chuỗi.")
        return 1
    plurals = sum(1 for entry in catalog["strings"].values()
                  if "plural" in json.dumps(entry.get("localizations", {}).get(LANGUAGE, {})))
    print(f"Đủ bản dịch tiếng Anh cho {total} chuỗi ({plurals} chuỗi có dạng số nhiều).")
    return 0


if __name__ == "__main__":
    # Windows: in được chữ tiếng Việt ra console dù console không dùng UTF-8
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    sys.exit(main(sys.argv))
