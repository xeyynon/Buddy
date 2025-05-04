// Route C helpers (DEC-011, DEC-015): pure Dart, no WebView, so every rule here
// is unit-tested against the real VTOP captures in test/fixtures/vtop/.
import 'dart:convert';

import '../import/course_list.dart';
import '../import/grid_cell.dart';
import '../import/grid_text_parser.dart';

/// The only host the in-app browser may show (measured 2026-12-09).
const vtopHost = 'vtop.vitap.ac.in';

/// Where the in-app browser starts. Redirects to `/vtop/login` when logged out.
final vtopStartUrl = Uri.parse('https://$vtopHost/vtop/content');

/// `data-url` of VTOP's Academics > Time Table menu item.
const timetableMenuDataUrl = 'academics/common/StudentTimeTable';

/// True only for `https://vtop.vitap.ac.in` on the default port, without
/// user info. Look-alike hosts (`vtop.vitap.ac.in.example.com`), `http:`,
/// `data:`, `blob:`, `intent:` and `about:` all fail.
bool isVtopUrl(String url) {
  final u = Uri.tryParse(url.trim());
  return u != null && u.scheme == 'https' && u.host == vtopHost && u.port == 443 && u.userInfo.isEmpty;
}

// ---------------------------------------------------------------------------
// JavaScript run in the page. Read-only: none of it reads or writes form fields,
// cookies or storage (test/features/vtop/vtop_page_test.dart scans for that).

/// How the Time Table page's text starts: a "Time Table" heading line directly
/// followed by "Semester" (all 10 captures, 2026-12-09). Used as a JavaScript
/// regex in [probeJs] and as a Dart RegExp in tests, so keep it to syntax both
/// share and free of `/`.
const timetableHeadingPattern = r'(^|\n)[ \t]*Time Table[ \t\r]*\n[ \t]*Semester[ \t\r]*\n';

/// Small, frequent check. Returns a JSON object: host, path, whether the grid
/// table, the semester list and the Time Table menu item exist, and the page
/// text only when the Time Table page is showing: the grid table
/// (`table#timeTableStyle`) is there, or the semester list is there AND the
/// text starts like the Time Table page ([timetableHeadingPattern]). The text
/// of any other page never leaves the WebView.
const probeJs = '''
(function () {
  var r = {host: location.host, path: location.pathname,
           secure: location.protocol === 'https:',
           grid: false, semester: false, menu: false, text: null};
  if (!r.secure || location.host !== '$vtopHost') {
    return JSON.stringify(r);
  }
  r.grid = !!document.querySelector('table#timeTableStyle');
  r.semester = !!document.getElementById('semesterSubId');
  r.menu = !!document.querySelector('[data-url="$timetableMenuDataUrl"]');
  if ((r.grid || r.semester) && document.body) {
    var t = document.body.innerText;
    if (r.grid || /$timetableHeadingPattern/.test(t)) {
      r.text = t;
    }
  }
  return JSON.stringify(r);
})()
''';

/// Clicks the Time Table menu item, only on VTOP and only if the item exists
/// (it is in the page only after login). Returns 'clicked', 'missing' or
/// 'offsite'.
const goToTimetableJs = '''
(function () {
  if (location.protocol !== 'https:' || location.host !== '$vtopHost') {
    return 'offsite';
  }
  var item = document.querySelector('[data-url="$timetableMenuDataUrl"]');
  if (!item) { return 'missing'; }
  item.click();
  return 'clicked';
})()
''';

/// Every script this feature runs in the page (for the safety test).
const allPageScripts = [probeJs, goToTimetableJs];

// ---------------------------------------------------------------------------
// Decoding what runJavaScriptReturningResult gives back.

/// The string a script returned, whatever shape the platform delivered it in.
///
/// webview_flutter_android 4.14.1 hands back Android's `evaluateJavascript`
/// result as-is: a JS string arrives JSON-quoted (`"a\nb"`), JS null/undefined
/// as `null`, and `true`/`false`/numbers already converted. iOS gives the raw
/// string. Never throws.
String decodeJsString(Object? raw) {
  if (raw == null) return '';
  if (raw is! String) return raw is Map || raw is List ? jsonEncode(raw) : raw.toString();
  if (raw == 'null' || raw == 'undefined') return '';
  if (raw.length >= 2 && raw.startsWith('"') && raw.endsWith('"')) {
    try {
      final v = jsonDecode(raw);
      if (v is String) return v;
    } on FormatException {
      // Not JSON after all: a raw string that happens to be quoted.
    }
  }
  return raw;
}

/// A JSON object returned by a script (as `JSON.stringify(obj)`), or null if
/// the result is not one. Handles a raw object string, a JSON-quoted one
/// (Android) and an already-decoded map. Never throws.
Map<String, Object?>? decodeJsObject(Object? raw) {
  if (raw is Map) return raw.map((k, v) => MapEntry('$k', v));
  final s = decodeJsString(raw);
  try {
    final v = jsonDecode(s);
    if (v is Map) return v.map((k, v) => MapEntry('$k', v));
  } on FormatException {
    return null;
  }
  return null;
}

/// What [probeJs] reported about the page.
class PageProbe {
  const PageProbe({
    required this.host,
    required this.path,
    this.secure = true,
    this.hasGridTable = false,
    this.hasSemesterList = false,
    this.hasTimetableMenu = false,
    this.text,
  });

  final String host;
  final String path;

  /// Page loaded over https.
  final bool secure;
  final bool hasGridTable;
  final bool hasSemesterList;
  final bool hasTimetableMenu;

  /// `document.body.innerText`, present only on the Time Table page.
  final String? text;

  /// Reads [probeJs]'s result; null if it is not the expected shape.
  static PageProbe? fromJs(Object? raw) {
    final m = decodeJsObject(raw);
    if (m == null || m['host'] is! String || m['path'] is! String) return null;
    final text = m['text'];
    return PageProbe(
      host: m['host'] as String,
      path: m['path'] as String,
      secure: m['secure'] == true,
      hasGridTable: m['grid'] == true,
      hasSemesterList: m['semester'] == true,
      hasTimetableMenu: m['menu'] == true,
      text: text is String ? text : null,
    );
  }
}

// ---------------------------------------------------------------------------
// What the page is, and what to tell the student.

enum VtopPageKind {
  /// Nothing read yet (first load).
  loading,

  /// The WebView is on another host (should not happen: navigation is blocked).
  offSite,

  /// VTOP's login page (`/vtop/login`).
  loggedOut,

  /// Not the Time Table page, and the Time Table menu item was not found:
  /// logged out, still loading, or a page we do not know.
  notReady,

  /// Logged in (the Time Table menu item exists), on another page.
  otherPage,

  /// Time Table page, no semester chosen yet.
  chooseSemester,

  /// Time Table page, semester chosen, but VTOP shows no grid for it.
  noGrid,

  /// The grid table is on the page but its text could not be read.
  gridUnreadable,

  /// The grid is showing and reads cleanly: ready to import.
  gridFound,
}

class VtopPageStatus {
  const VtopPageStatus(this.kind, this.message, {this.canGoToTimetable = false, this.classCount});

  final VtopPageKind kind;

  /// Plain words for the student: what the screen sees and what to do next.
  final String message;

  /// Whether "Go to Time Table" may run (logged in, not on the Time Table page).
  final bool canGoToTimetable;

  /// Registered class cells in the grid (only for [VtopPageKind.gridFound]).
  final int? classCount;

  bool get canImport => kind == VtopPageKind.gridFound;

  /// The Import button's label: the action when it can run, otherwise what is
  /// missing (UI-148: a disabled button says why). Short enough for one line
  /// at 390 px.
  String get importLabel => switch (kind) {
        VtopPageKind.gridFound => 'Import this timetable',
        VtopPageKind.chooseSemester => 'Choose a semester to import',
        VtopPageKind.noGrid => 'No classes to import',
        VtopPageKind.gridUnreadable => 'Timetable not readable yet',
        VtopPageKind.loading ||
        VtopPageKind.offSite ||
        VtopPageKind.loggedOut ||
        VtopPageKind.notReady ||
        VtopPageKind.otherPage =>
          'Open your Time Table to import',
      };
}

const loadingStatus = VtopPageStatus(VtopPageKind.loading, 'Opening VTOP…');

const offSiteStatus = VtopPageStatus(
    VtopPageKind.offSite, 'This page is not VTOP, so nothing can be imported from it. Tap Back to VTOP.');

/// Decides what the page is from [probe]. The grid check runs the same
/// [parseGridText] the importer uses, so Import is only enabled for text that
/// the importer can read.
VtopPageStatus classifyVtopPage(PageProbe probe) {
  if (probe.host != vtopHost || !probe.secure) return offSiteStatus;
  if (probe.path.startsWith('/vtop/login')) {
    // The promise about the password is said once, above the page (U-16).
    return const VtopPageStatus(
        VtopPageKind.loggedOut, 'Log in with your own VTOP account, then open Time Table under Academics.');
  }

  final text = probe.text;
  if (text == null) {
    return probe.hasTimetableMenu
        ? const VtopPageStatus(VtopPageKind.otherPage, 'Open Time Table under Academics, or tap Go to Time Table.',
            canGoToTimetable: true)
        : const VtopPageStatus(VtopPageKind.notReady, 'Log in to VTOP, then open Time Table under Academics.');
  }

  final parsed = parseGridText(text);
  if (parsed is GridParsed) {
    final count = _registeredCells(parsed);
    if (count == 0) {
      return const VtopPageStatus(
          VtopPageKind.noGrid,
          'The timetable grid shows no classes registered for you in this semester. '
          'Choose another semester.');
    }
    final days = parsed.grid.days;
    final span = days.length == 1 ? days.first.label : '${days.first.label} to ${days.last.label}';
    return VtopPageStatus(
        VtopPageKind.gridFound,
        'Timetable found: $count class periods, $span. '
        'Import it to check everything before it is saved.',
        classCount: count);
  }

  final failure = parsed as GridParseFailure;
  if (probe.hasGridTable || failure.error != GridParseError.noGrid) {
    return VtopPageStatus(VtopPageKind.gridUnreadable, _unreadableMessage(failure.error));
  }

  final courses = parseCourseList(text).entries;
  if (courses.isEmpty) {
    return const VtopPageStatus(VtopPageKind.chooseSemester, 'Choose your semester in the Semester list on this page.');
  }
  if (courses.every((c) => c.hasNoClasses)) {
    final kinds = courses.map((c) => c.courseType.toLowerCase()).toSet().join(', ');
    return VtopPageStatus(
        VtopPageKind.noGrid,
        'VTOP shows no class timetable for this semester (only $kinds), '
        'so there is nothing to remind you about. Choose another semester.');
  }
  return const VtopPageStatus(
      VtopPageKind.noGrid,
      'This semester lists courses, but VTOP shows no timetable grid for it yet. '
      'Choose another semester or try again later.');
}

int _registeredCells(GridParsed parsed) =>
    parsed.grid.days.expand((d) => [...d.theory, ...d.lab]).where((c) => classifyCell(c) is RegisteredCell).length;

String _unreadableMessage(GridParseError error) => switch (error) {
      GridParseError.noGrid => 'The timetable grid is on the screen but its text could not be read yet. '
          'Wait for the page to finish loading, or import by copying the page instead.',
      GridParseError.missingHeader ||
      GridParseError.badHeader =>
        'The class-time rows at the top of the grid could not be read. '
            'Reload the page and try again, or import by copying the page instead.',
      GridParseError.noDays ||
      GridParseError.rowLength ||
      GridParseError.truncated =>
        'The grid on this page looks incomplete. Wait for it to finish loading or '
            'reload the page, then try again.',
    };

/// Message for a blocked link to another site.
String blockedLinkMessage(String url) {
  final host = Uri.tryParse(url)?.host;
  if (host == vtopHost) return 'That link is not a secure (https) VTOP page, so it was not opened here.';
  return host == null || host.isEmpty
      ? 'That link leaves VTOP, so it was not opened here.'
      : 'That link goes to $host, outside VTOP, so it was not opened here.';
}
