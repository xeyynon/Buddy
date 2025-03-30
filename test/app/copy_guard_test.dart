// Copy rules found by the UX review, as source guards (TS-02):
// U-06 no raw exception text in messages; U-12 "your browser", not "Chrome".
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The screens and app state this guard covers. The import engine, VTOP and
/// reminders are other lanes' files; their hits are listed by the manager.
const _screenDirs = [
  'lib/app',
  'lib/features/settings',
  'lib/features/today',
  'lib/features/review',
  'lib/features/import_flow',
  'lib/features/timetable_view',
];

Iterable<File> _dartFiles(String dir) =>
    Directory(dir).listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'));

String _rel(File f) => f.path.replaceAll('\\', '/');

final _catch = RegExp(r'catch \((\w+)');

/// Lines where a caught exception is put into a string ("Couldn't save ($e).").
/// Looks at the 20 lines after each `catch (x)` for `$x` or `${x` in a literal.
List<String> rawExceptionText(String path, List<String> lines) {
  final hits = <String>[];
  for (final (i, line) in lines.indexed) {
    final m = _catch.firstMatch(line);
    if (m == null) continue;
    final name = RegExp.escape(m.group(1)!);
    final use = RegExp('''['"][^'"]*\\\$\\{?$name\\b''');
    for (var j = i; j < lines.length && j < i + 20; j++) {
      if (use.hasMatch(lines[j])) hits.add('$path:${j + 1}: ${lines[j].trim()}');
    }
  }
  return hits;
}

void main() {
  test('U-06: no caught exception is shown in a message (plain cause + next step instead)', () {
    final hits = [
      for (final dir in _screenDirs)
        for (final f in _dartFiles(dir)) ...rawExceptionText(_rel(f), f.readAsLinesSync()),
    ];
    expect(hits, isEmpty, reason: hits.join('\n'));
  });

  test('the U-06 guard catches the old patterns and leaves plain messages alone', () {
    List<String> scan(String code) => rawExceptionText('x.dart', code.split('\n'));
    expect(scan("} on Object catch (e) {\n  _problem = 'Reminders could not start (\$e).';\n}"), hasLength(1));
    expect(scan("} catch (error) {\n  setState(() => _msg = \"Failed: \${error.toString()}\");\n}"), hasLength(1));
    expect(scan("} on Object {\n  _problem = 'Reminders could not start. Open the app again.';\n}"), isEmpty);
    // A different variable that happens to start with "e" is not the exception.
    expect(scan("} catch (e) {\n  return 'Ends at \$end';\n}"), isEmpty);
  });

  test('U-12: route copy says "your browser", never a browser brand', () {
    final hits = [
      for (final dir in _screenDirs)
        for (final f in _dartFiles(dir))
          for (final (i, line) in f.readAsLinesSync().indexed)
            if (RegExp(r'''['"][^'"]*\bChrome\b''').hasMatch(line)) '${_rel(f)}:${i + 1}: ${line.trim()}',
    ];
    expect(hits, isEmpty, reason: hits.join('\n'));
  });
}
