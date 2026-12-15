#!/usr/bin/env python3
"""Xoá cờ xoay ảnh (EXIF/XMP "Orientation") khỏi file PNG, giữ nguyên pixel.

Ảnh XCUIScreen chụp iPad nằm ngang có pixel theo chiều dọc gốc của máy, kèm cờ Orientation = 8 trong
chunk eXIf và XMP (iTXt). Trình xem hiểu cờ (Chrome, VS Code, GitHub) tự xoay cho đúng; trình xem bỏ qua
cờ thì thấy ảnh nghiêng. CI xoay hẳn pixel bằng `sips` rồi gọi script này bỏ cờ, để mọi trình xem thấy
giống nhau. Xem bước "Ảnh iPad" trong .github/workflows/ci.yml và docs/bai-18-ipad.md.

Cách dùng: python3 ci/png-bo-co-xoay.py anh1.png [anh2.png ...]
"""

import struct
import sys

PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"
# eXIf: EXIF (có Orientation). iTXt với khoá "XML:com.adobe.xmp": XMP (có tiff:Orientation).
DROP_XMP_KEY = b"XML:com.adobe.xmp"


def strip(path: str) -> int:
    data = open(path, "rb").read()
    if not data.startswith(PNG_SIGNATURE):
        raise SystemExit(f"{path}: không phải PNG")
    out = bytearray(PNG_SIGNATURE)
    dropped = 0
    i = len(PNG_SIGNATURE)
    while i < len(data):
        length = struct.unpack(">I", data[i:i + 4])[0]
        kind = data[i + 4:i + 8]
        chunk = data[i:i + 12 + length]  # độ dài, loại, dữ liệu, CRC: chép nguyên, không phải tính lại CRC
        body = data[i + 8:i + 8 + length]
        if kind == b"eXIf" or (kind == b"iTXt" and body.startswith(DROP_XMP_KEY + b"\x00")):
            dropped += 1
        else:
            out += chunk
        i += 12 + length
    open(path, "wb").write(bytes(out))
    return dropped


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")  # Windows: console cp1252 không in được chữ có dấu
    for name in sys.argv[1:]:
        print(f"{name}: bỏ {strip(name)} chunk siêu dữ liệu")
