import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:timetable/features/import/grid_text_parser.dart';
import 'package:timetable/features/import/slot_template.dart';
import 'package:timetable/features/import/text_importer.dart';
import 'package:timetable/features/vtop/vtop_page.dart';
import 'package:timetable/models/timetable.dart';

/// `document.body.innerText` of the Time Table page (test/fixtures/vtop/README.md).
String pageText(String folder) => File('test/fixtures/vtop/$folder/page_text.txt').readAsStringSync();

/// Hand-checked registered cells per grid semester (fixtures README, 2026-12-09)
/// and the first/last day row.
const gridSemesters = {
  'AP2023243_fall_2023-24': (27, 'TUE to SAT'),
  'AP2023247_winter_2023-24': (26, 'TUE to SAT'),
  'AP2024252_fall_2024-25': (23, 'TUE to SAT'),
  'AP2024254_winter_2024-25': (22, 'TUE to SAT'),
  'AP2024257_summer_2024-25': (40, 'MON to SAT'),
  'AP2025262_fall_2025-26': (26, 'TUE to SAT'),
  'AP2025264_winter_2025-26': (22, 'TUE to SAT'),
  'AP2025266_summer_2025-26': (40, 'MON to SAT'),
};

/// Semesters whose Time Table page has a course list but no grid.
const noGridSemesters = ['AP2026272_fall_2026-27', 'AP2026275_winter_2026-27'];

/// What [probeJs] returns on the Time Table page, as a Dart map.
Map<String, Object?> timetableProbe(String text, {bool grid = true}) => {
      'host': 'vtop.vitap.ac.in',
      'path': '/vtop/content',
      'secure': true,
      'grid': grid,
      'semester': true,
      'menu': true,
      'text': text,
    };

/// The same, the way webview_flutter_android 4.14.1 hands it back: the JS
/// string `JSON.stringify(r)` JSON-quoted by Android's evaluateJavascript.
String androidShaped(Map<String, Object?> m) => jsonEncode(jsonEncode(m));

/// The same, the way iOS hands it back: the raw JSON string.
String rawShaped(Map<String, Object?> m) => jsonEncode(m);

void main() {
  final layouts = [
    for (final f in gridSemesters.keys)
      SlotTemplate.fromJson(jsonDecode(File('assets/templates/vitap/$f.json').readAsStringSync())),
  ];

  group('every captured grid semester: grid found, Import enabled, text imports', () {
    gridSemesters.forEach((folder, want) {
      test(folder, () {
        final text = pageText(folder);
        final probe = PageProbe.fromJs(androidShaped(timetableProbe(text)))!;
        expect(probe.text, text, reason: 'Android-shaped result must decode to the exact page text');

        final status = classifyVtopPage(probe);
        expect(status.kind, VtopPageKind.gridFound);
        expect(status.canImport, isTrue);
        expect(status.canGoToTimetable, isFalse);
        expect(status.classCount, want.$1);
        expect(
            status.message,
            'Timetable found: ${want.$1} class periods, ${want.$2}. '
            'Import it to check everything before it is saved.');

        expect(parseGridText(probe.text!), isA<GridParsed>());
        final outcome = importFromText(probe.text!, layouts: layouts, source: ImportSource.vtopInApp);
        expect(outcome, isA<ImportReady>());
        expect((outcome as ImportReady).draft.sessions.length, want.$1);
      });
    });
  });

  group('semesters without a grid (project / internship only): Import stays off', () {
    for (final folder in noGridSemesters) {
      test(folder, () {
        final status =
            classifyVtopPage(PageProbe.fromJs(androidShaped(timetableProbe(pageText(folder), grid: false)))!);
        expect(status.kind, VtopPageKind.noGrid);
        expect(status.canImport, isFalse);
        expect(
            status.message,
            'VTOP shows no class timetable for this semester (only project), '
            'so there is nothing to remind you about. Choose another semester.');
      });
    }
  });

  test('Time Table page before a semester is chosen asks for the semester', () {
    // The top of a real capture, up to the semester list (no course list, no grid).
    final full = pageText('AP2026275_winter_2026-27');
    final top = full.substring(0, full.indexOf('Note:'));
    final status = classifyVtopPage(PageProbe.fromJs(rawShaped(timetableProbe(top, grid: false)))!);
    expect(status.kind, VtopPageKind.chooseSemester);
    expect(status.canImport, isFalse);
    expect(status.message, 'Choose your semester in the Semester list on this page.');
  });

  group('grid table present but text not readable: Import stays off', () {
    final text = pageText('AP2024254_winter_2024-25');
    test('text cut inside the grid (still loading)', () {
      final cut = text.substring(0, text.indexOf('FRI\tTHEORY') + 20);
      final s = classifyVtopPage(PageProbe.fromJs(rawShaped(timetableProbe(cut)))!);
      expect(s.kind, VtopPageKind.gridUnreadable);
      expect(s.canImport, isFalse);
      expect(s.message, contains('looks incomplete'));
    });
    test('table in the page but no grid text yet', () {
      final top = text.substring(0, text.indexOf('THEORY\tStart'));
      final s = classifyVtopPage(PageProbe.fromJs(rawShaped(timetableProbe(top)))!);
      expect(s.kind, VtopPageKind.gridUnreadable);
      expect(s.canImport, isFalse);
    });
    test('class-time rows damaged', () {
      final bad = text.replaceFirst('THEORY\tStart\t08:00', 'THEORY\tStart\tx8:00');
      final s = classifyVtopPage(PageProbe.fromJs(rawShaped(timetableProbe(bad)))!);
      expect(s.kind, VtopPageKind.gridUnreadable);
      expect(s.message, contains('class-time rows'));
    });
  });

  group('logged out and other pages', () {
    // SYNTHETIC: no capture of VTOP's login page exists. Detection uses only the
    // measured redirect path (/vtop/login), never words on the page.
    const loginLikeText = 'VTOP\nUsername\nPassword\nCaptcha\nSign In\nForgot Password';

    test('login page path → logged out, nothing enabled', () {
      final s = classifyVtopPage(PageProbe.fromJs(rawShaped({
        'host': 'vtop.vitap.ac.in',
        'path': '/vtop/login',
        'secure': true,
        'grid': false,
        'semester': false,
        'menu': false,
        'text': loginLikeText,
      }))!);
      expect(s.kind, VtopPageKind.loggedOut);
      expect(s.canImport, isFalse);
      expect(s.canGoToTimetable, isFalse);
      // A plain instruction; the password promise is said once, above the page (U-16).
      expect(s.message, 'Log in with your own VTOP account, then open Time Table under Academics.');
    });

    test('unknown page without the Time Table menu → log in first (true either way)', () {
      final s = classifyVtopPage(PageProbe.fromJs(rawShaped({
        'host': 'vtop.vitap.ac.in',
        'path': '/vtop/content',
        'secure': true,
        'grid': false,
        'semester': false,
        'menu': false,
        'text': null,
      }))!);
      expect(s.kind, VtopPageKind.notReady);
      expect(s.canImport, isFalse);
      expect(s.canGoToTimetable, isFalse);
      expect(s.message, 'Log in to VTOP, then open Time Table under Academics.');
    });

    test('logged in on another page → Go to Time Table offered', () {
      final s =
          classifyVtopPage(const PageProbe(host: 'vtop.vitap.ac.in', path: '/vtop/content', hasTimetableMenu: true));
      expect(s.kind, VtopPageKind.otherPage);
      expect(s.canGoToTimetable, isTrue);
      expect(s.canImport, isFalse);
    });

    test('grid text on another host or over http is never importable', () {
      final text = pageText('AP2024254_winter_2024-25');
      for (final p in [
        {...timetableProbe(text), 'host': 'vtop.vitap.ac.in.example.com'},
        {...timetableProbe(text), 'secure': false},
      ]) {
        final s = classifyVtopPage(PageProbe.fromJs(rawShaped(p))!);
        expect(s.kind, VtopPageKind.offSite);
        expect(s.canImport, isFalse);
      }
    });
  });

  group('decodeJsString / decodeJsObject', () {
    test('JSON-quoted (Android) and raw (iOS) page text decode the same, for every capture', () {
      for (final folder in [...gridSemesters.keys, ...noGridSemesters]) {
        final text = pageText(folder);
        expect(decodeJsString(jsonEncode(text)), text, reason: folder);
        expect(decodeJsString(text), text, reason: folder);
      }
    });

    test('probe object: Android-shaped, raw and already-decoded give the same probe', () {
      final m = timetableProbe('a\tb\n"quoted"\\ end');
      for (final raw in [androidShaped(m), rawShaped(m), m]) {
        final p = PageProbe.fromJs(raw)!;
        expect(p.text, 'a\tb\n"quoted"\\ end');
        expect((p.host, p.path, p.secure, p.hasGridTable, p.hasSemesterList, p.hasTimetableMenu),
            ('vtop.vitap.ac.in', '/vtop/content', true, true, true, true));
      }
    });

    test('odd results never throw', () {
      expect(decodeJsString(null), '');
      expect(decodeJsString('null'), '');
      expect(decodeJsString('undefined'), '');
      expect(decodeJsString(true), 'true');
      expect(decodeJsString(3), '3');
      expect(decodeJsString('"not json'), '"not json');
      expect(decodeJsString('"bad \\q escape"'), '"bad \\q escape"');
      expect(decodeJsString('clicked'), 'clicked');
      expect(decodeJsString('"clicked"'), 'clicked');
      expect(PageProbe.fromJs(null), isNull);
      expect(PageProbe.fromJs(''), isNull);
      expect(PageProbe.fromJs('"{broken'), isNull);
      expect(PageProbe.fromJs(jsonEncode({'path': '/x'})), isNull);
      expect(PageProbe.fromJs(42), isNull);
    });
  });

  group('isVtopUrl: only https://vtop.vitap.ac.in', () {
    const allowed = [
      'https://vtop.vitap.ac.in/vtop/content',
      'https://vtop.vitap.ac.in/vtop/login',
      'https://VTOP.vitap.ac.in/vtop/content',
      'https://vtop.vitap.ac.in:443/vtop/content',
    ];
    const blocked = [
      'http://vtop.vitap.ac.in/vtop/content',
      'http://vtop.vitap.ac.in:443/vtop/content', // only the scheme check stops this
      'wss://vtop.vitap.ac.in/socket', // default port 443 too
      'https://vtop.vitap.ac.in.example.com/vtop/content',
      'https://evil.example/vtop.vitap.ac.in',
      'https://vitap.ac.in/',
      'https://vtop.vitap.ac.in:8443/vtop/content',
      'https://user@vtop.vitap.ac.in/vtop/content',
      'data:text/html,hi',
      'blob:https://vtop.vitap.ac.in/1234',
      'intent://vtop.vitap.ac.in#Intent;end',
      'about:blank',
      'javascript:alert(1)',
      '',
    ];
    for (final u in allowed) {
      test('allows $u', () => expect(isVtopUrl(u), isTrue));
    }
    for (final u in blocked) {
      test('blocks "$u"', () => expect(isVtopUrl(u), isFalse));
    }
  });

  group('page scripts never touch login fields, cookies or storage', () {
    final banned = RegExp(
        r'input|form|password|passwd|\.value|cookie|storage|submit|focus|eval|fetch|XMLHttpRequest|'
        r'innerHTML|outerHTML|setAttribute|dispatchEvent|captcha|otp|username',
        caseSensitive: false);
    for (final (i, js) in allPageScripts.indexed) {
      test('script $i', () => expect(banned.allMatches(js).map((m) => m[0]).toList(), isEmpty));
    }

    test('the probe hands back page text only behind the Time Table checks and on VTOP over https', () {
      expect('innerText'.allMatches(probeJs).length, 1);
      expect('r.text ='.allMatches(probeJs).length, 1);
      final hostCheck = probeJs.indexOf("location.host !== 'vtop.vitap.ac.in'");
      final guard = probeJs.indexOf('if ((r.grid || r.semester)');
      final read = probeJs.indexOf('innerText');
      final heading = probeJs.indexOf('if (r.grid || /$timetableHeadingPattern/.test(t))');
      final send = probeJs.indexOf('r.text = t;');
      for (final i in [hostCheck, guard, read, heading, send]) {
        expect(i, isNonNegative);
      }
      expect(hostCheck < guard && guard < read && read < heading && heading < send, isTrue);
      expect(probeJs, contains("secure: location.protocol === 'https:'"));
    });

    test('the Time Table heading pattern matches every capture (CRLF or LF) and nothing else', () {
      final heading = RegExp(timetableHeadingPattern);
      for (final folder in [...gridSemesters.keys, ...noGridSemesters]) {
        final text = pageText(folder);
        expect(heading.hasMatch(text), isTrue, reason: folder);
        expect(heading.hasMatch(text.replaceAll('\r\n', '\n')), isTrue, reason: '$folder (LF)');
      }
      // SYNTHETIC other pages that also have a semester list.
      expect(heading.hasMatch('Quick Links\n Attendance\nSemester\n--Choose Semester--\n'), isFalse);
      expect(heading.hasMatch('Class Time Table Info\nSemester\n'), isFalse);
      expect(heading.hasMatch('Time Table\nWinter Semester 2025-26\n'), isFalse);
    });

    test('Go to Time Table clicks only the measured menu item, only on VTOP', () {
      expect(goToTimetableJs, contains('[data-url="academics/common/StudentTimeTable"]'));
      expect(goToTimetableJs, contains("location.host !== 'vtop.vitap.ac.in'"));
      expect('.click()'.allMatches(goToTimetableJs).length, 1);
    });
  });

  test('blocked-link message names the host', () {
    expect(blockedLinkMessage('https://example.com/x'),
        'That link goes to example.com, outside VTOP, so it was not opened here.');
    expect(blockedLinkMessage('about:blank'), 'That link leaves VTOP, so it was not opened here.');
    expect(blockedLinkMessage('http://vtop.vitap.ac.in/vtop/content'),
        'That link is not a secure (https) VTOP page, so it was not opened here.');
  });
}
