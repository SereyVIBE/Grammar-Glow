enum IssueKind { grammar, spelling, style, punctuation }

class GrammarIssue {
  const GrammarIssue({
    required this.start,
    required this.end,
    required this.message,
    required this.replacement,
    required this.kind,
  });

  final int start;
  final int end;
  final String message;
  final String replacement;
  final IssueKind kind;

  String matchedText(String source) => source.substring(start, end);
}

class _Rule {
  const _Rule(this.pattern, this.message, this.kind, this.replacement);

  final RegExp pattern;
  final String message;
  final IssueKind kind;
  final String Function(Match match) replacement;
}

class GrammarEngine {
  GrammarEngine()
    : _rules = [
        _Rule(
          RegExp(r'\b(i)\b'),
          'The pronoun “I” should be capitalized.',
          IssueKind.grammar,
          (_) => 'I',
        ),
        _Rule(
          RegExp(r'\b(dont)\b', caseSensitive: false),
          'Use an apostrophe in this contraction.',
          IssueKind.spelling,
          (m) => _matchCase(m.group(0)!, "don't"),
        ),
        _Rule(
          RegExp(r'\b(cant)\b', caseSensitive: false),
          'Use an apostrophe in this contraction.',
          IssueKind.spelling,
          (m) => _matchCase(m.group(0)!, "can't"),
        ),
        _Rule(
          RegExp(r'\b(wont)\b', caseSensitive: false),
          'Use an apostrophe in this contraction.',
          IssueKind.spelling,
          (m) => _matchCase(m.group(0)!, "won't"),
        ),
        _Rule(
          RegExp(r'\b(im)\b', caseSensitive: false),
          'Use an apostrophe and capitalize this contraction.',
          IssueKind.grammar,
          (_) => "I'm",
        ),
        _Rule(
          RegExp(r'\b(alot)\b', caseSensitive: false),
          '“A lot” is written as two words.',
          IssueKind.spelling,
          (_) => 'a lot',
        ),
        _Rule(
          RegExp(r'\b(teh)\b', caseSensitive: false),
          'Possible spelling mistake.',
          IssueKind.spelling,
          (m) => _matchCase(m.group(0)!, 'the'),
        ),
        _Rule(
          RegExp(r'\b(recieve)\b', caseSensitive: false),
          '“Receive” follows the i-before-e exception.',
          IssueKind.spelling,
          (m) => _matchCase(m.group(0)!, 'receive'),
        ),
        _Rule(
          RegExp(r'\b([A-Za-z]+)\s+\1\b', caseSensitive: false),
          'This word appears twice.',
          IssueKind.style,
          (m) => m.group(1)!,
        ),
        _Rule(
          RegExp(r' {2,}'),
          'Use a single space between words.',
          IssueKind.style,
          (_) => ' ',
        ),
        _Rule(
          RegExp(r'\s+([,.;!?])'),
          'Remove the space before punctuation.',
          IssueKind.punctuation,
          (m) => m.group(1)!,
        ),
        _Rule(
          RegExp(r'([,;:!?])(?=[A-Za-z])'),
          'Add a space after punctuation.',
          IssueKind.punctuation,
          (m) => '${m.group(1)} ',
        ),
        _Rule(
          RegExp(r'\b(could|should|would) of\b', caseSensitive: false),
          'Use “have” after could, should, or would.',
          IssueKind.grammar,
          (m) => '${m.group(1)} have',
        ),
      ];

  final List<_Rule> _rules;

  List<GrammarIssue> check(String text) {
    final issues = <GrammarIssue>[];
    for (final rule in _rules) {
      for (final match in rule.pattern.allMatches(text)) {
        issues.add(
          GrammarIssue(
            start: match.start,
            end: match.end,
            message: rule.message,
            replacement: rule.replacement(match),
            kind: rule.kind,
          ),
        );
      }
    }

    for (final match in RegExp(r'(^|[.!?]\s+)([a-z])').allMatches(text)) {
      final letter = match.group(2)!;
      final start = match.end - 1;
      issues.add(
        GrammarIssue(
          start: start,
          end: start + 1,
          message: 'Start this sentence with a capital letter.',
          replacement: letter.toUpperCase(),
          kind: IssueKind.grammar,
        ),
      );
    }

    issues.sort((a, b) {
      final position = a.start.compareTo(b.start);
      if (position != 0) return position;
      return (b.end - b.start).compareTo(a.end - a.start);
    });
    final filtered = <GrammarIssue>[];
    for (final issue in issues) {
      if (filtered.isEmpty || issue.start >= filtered.last.end) {
        filtered.add(issue);
      }
    }
    return filtered;
  }

  String applyIssue(String text, GrammarIssue issue) =>
      text.replaceRange(issue.start, issue.end, issue.replacement);

  String applyAll(String text, List<GrammarIssue> issues) {
    var result = text;
    var currentIssues = issues;
    // A correction can expose a second safe correction, such as removing a
    // duplicated misspelled word before fixing its spelling.
    for (var pass = 0; pass < 5 && currentIssues.isNotEmpty; pass++) {
      for (final issue in currentIssues.reversed) {
        result = applyIssue(result, issue);
      }
      currentIssues = check(result);
    }
    return result;
  }

  static String _matchCase(String source, String replacement) {
    if (source == source.toUpperCase()) return replacement.toUpperCase();
    if (source[0] == source[0].toUpperCase()) {
      return replacement[0].toUpperCase() + replacement.substring(1);
    }
    return replacement;
  }
}
