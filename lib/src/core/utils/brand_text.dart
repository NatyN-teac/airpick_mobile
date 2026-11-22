/// The product is GuzoMy, but some server-generated text (notification titles
/// and bodies) still carries the old working names. Swap them before anything
/// reaches the screen so no user-facing text says "Airpick" or "Air-dash".
final RegExp _legacyBrand = RegExp(r'\bair[\s-]?(pick|dash)\b', caseSensitive: false);

String rebrandText(String text) => text.replaceAll(_legacyBrand, 'GuzoMy');
