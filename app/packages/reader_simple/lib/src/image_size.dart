import 'dart:typed_data';
import 'dart:ui';

/// The pixel size of a PNG, GIF, JPEG, WebP or BMP image read from its
/// header; `null` for another format or a broken header.
///
/// Paging needs the height of an image before it is drawn (B-016), and a full
/// decode is slow and does not run in widget tests.
Size? imageSizeOf(Uint8List bytes) {
  // Every header read below fits in the first 30 bytes, except JPEG, whose
  // reader checks the length itself.
  if (bytes.length < 30) return null;
  final data = ByteData.sublistView(bytes);
  bool starts(List<int> magic) {
    for (var i = 0; i < magic.length; i++) {
      if (bytes[i] != magic[i]) return false;
    }
    return true;
  }

  Size? size(num w, num h) =>
      w > 0 && h > 0 ? Size(w.toDouble(), h.toDouble()) : null;

  if (starts(const [0x89, 0x50, 0x4E, 0x47])) {
    return size(data.getUint32(16), data.getUint32(20));
  }
  if (starts(const [0x47, 0x49, 0x46])) {
    return size(
      data.getUint16(6, Endian.little),
      data.getUint16(8, Endian.little),
    );
  }
  if (starts(const [0x42, 0x4D])) {
    return size(
      data.getInt32(18, Endian.little),
      data.getInt32(22, Endian.little).abs(),
    );
  }
  if (starts(const [0xFF, 0xD8])) return _jpeg(data, size);
  if (starts(const [0x52, 0x49, 0x46, 0x46]) &&
      String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP') {
    return _webp(bytes, data, size);
  }
  return null;
}

Size? _jpeg(ByteData data, Size? Function(num, num) size) {
  var at = 2;
  while (at + 9 < data.lengthInBytes) {
    if (data.getUint8(at) != 0xFF) return null;
    final marker = data.getUint8(at + 1);
    if (marker == 0xFF) {
      at++;
      continue;
    }
    // Start-of-frame markers, except the DHT, JPG and DAC ones.
    if (marker >= 0xC0 &&
        marker <= 0xCF &&
        marker != 0xC4 &&
        marker != 0xC8 &&
        marker != 0xCC) {
      return size(data.getUint16(at + 7), data.getUint16(at + 5));
    }
    at += 2 + data.getUint16(at + 2);
    if (at + 9 >= data.lengthInBytes) return null;
  }
  return null;
}

Size? _webp(Uint8List bytes, ByteData data, Size? Function(num, num) size) {
  final chunk = String.fromCharCodes(bytes.sublist(12, 16));
  switch (chunk) {
    case 'VP8 ':
      return size(
        data.getUint16(26, Endian.little) & 0x3FFF,
        data.getUint16(28, Endian.little) & 0x3FFF,
      );
    case 'VP8L':
      final bits = data.getUint32(21, Endian.little);
      return size((bits & 0x3FFF) + 1, ((bits >> 14) & 0x3FFF) + 1);
    case 'VP8X':
      int u24(int at) => bytes[at] | bytes[at + 1] << 8 | bytes[at + 2] << 16;
      return size(u24(24) + 1, u24(27) + 1);
  }
  return null;
}
