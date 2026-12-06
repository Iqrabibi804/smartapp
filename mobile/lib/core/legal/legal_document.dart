/// Tiny markup used by assets/legal/*.txt so the same text can be shown in the
/// app and on the website:
///   "# Title"  "## Heading"  "- bullet"  blank line = new paragraph.
/// The token {{SUPPORT_EMAIL}} is replaced with the real contact.
enum LegalBlockType { title, heading, paragraph, bullet }

class LegalBlock {
  const LegalBlock(this.type, this.text);
  final LegalBlockType type;
  final String text;

  @override
  bool operator ==(Object other) =>
      other is LegalBlock && other.type == type && other.text == text;
  @override
  int get hashCode => Object.hash(type, text);
  @override
  String toString() => 'LegalBlock($type, $text)';
}

class LegalDocument {
  LegalDocument._();

  /// Shown when no SUPPORT_EMAIL was configured at build time.
  static const fallbackContact =
      'the support contact listed on our Google Play page';

  static List<LegalBlock> parse(String raw, {String supportEmail = ''}) {
    final contact =
        supportEmail.trim().isEmpty ? fallbackContact : supportEmail.trim();
    final text = raw.replaceAll('\r\n', '\n').replaceAll('{{SUPPORT_EMAIL}}', contact);

    final blocks = <LegalBlock>[];
    final para = <String>[];
    void flush() {
      if (para.isNotEmpty) {
        blocks.add(LegalBlock(LegalBlockType.paragraph, para.join(' ')));
        para.clear();
      }
    }

    for (final line in text.split('\n')) {
      final t = line.trim();
      if (t.isEmpty) {
        flush();
      } else if (t.startsWith('## ')) {
        flush();
        blocks.add(LegalBlock(LegalBlockType.heading, t.substring(3).trim()));
      } else if (t.startsWith('# ')) {
        flush();
        blocks.add(LegalBlock(LegalBlockType.title, t.substring(2).trim()));
      } else if (t.startsWith('- ')) {
        flush();
        blocks.add(LegalBlock(LegalBlockType.bullet, t.substring(2).trim()));
      } else {
        para.add(t);
      }
    }
    flush();
    return blocks;
  }
}
