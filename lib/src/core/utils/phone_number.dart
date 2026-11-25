/// Strips spaces, dashes, dots and parentheses: "+251 91-123 4567" →
/// "+251911234567".
String normalizePhoneNumber(String raw) =>
    raw.trim().replaceAll(RegExp(r'[\s\-().]'), '');

/// 7–15 digits with an optional leading "+", checked after
/// [normalizePhoneNumber].
bool isValidPhoneNumber(String normalized) =>
    RegExp(r'^\+?[0-9]{7,15}$').hasMatch(normalized);

bool hasPhoneNumber(String? value) => value != null && value.trim().isNotEmpty;
