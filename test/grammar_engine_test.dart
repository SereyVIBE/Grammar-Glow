import 'package:flutter_test/flutter_test.dart';
import 'package:grammar_glow/grammar_engine.dart';

void main() {
  group('GrammarEngine', () {
    final engine = GrammarEngine();

    test('finds common grammar, spelling, and spacing issues', () {
      final issues = engine.check('hello! i dont recieve  teh letter .');

      expect(issues.length, 7);
      expect(
        issues.map((issue) => issue.replacement),
        containsAll(['H', 'I', "don't", 'receive', ' ', 'the']),
      );
    });

    test('applies all fixes without shifting later ranges', () {
      const source = 'i dont like teh teh result .';
      final corrected = engine.applyAll(source, engine.check(source));

      expect(corrected, "I don't like the result.");
      expect(engine.check(corrected), isEmpty);
    });

    test('does not flag clean text', () {
      expect(engine.check('This sentence looks good.'), isEmpty);
    });
  });
}
