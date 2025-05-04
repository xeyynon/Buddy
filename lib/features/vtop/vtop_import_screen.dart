// CONTRACT (MD/decisions.md DEC-021): class name, const constructor and
// `open` stay as they are; the import UI pushes this screen and receives the
// Time Table page text.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'vtop_page.dart';

/// Route C: VTOP opened inside the app. The student logs in themselves; when
/// the Time Table page with a grid is showing, the app reads the page text.
///
/// Pop result: the page text (`String`) for `importFromText`, or null if the
/// student backed out.
///
/// Safety (DEC-011, pain.md): the app never reads, fills or stores the login
/// form; scripts only check which page is showing and read the Time Table
/// page's text ([probeJs]). Navigation is locked to [vtopHost]. Cookies, cache
/// and local storage are cleared when the screen opens and when it closes, so
/// the student is never left logged in to VTOP inside the app.
class VtopImportScreen extends StatefulWidget {
  const VtopImportScreen({super.key});

  /// Navigator helper used by the import screen.
  static Future<String?> open(BuildContext context) =>
      Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => const VtopImportScreen()));

  @override
  State<VtopImportScreen> createState() => _VtopImportScreenState();
}

/// How often the page is checked. VTOP loads the grid with AJAX after the
/// semester is chosen, so page-finished events alone would miss it.
const _probeEvery = Duration(seconds: 1);

/// Primary action height on phones (UI-73: 52–56 dp); other targets ≥ 48 dp.
const _primaryHeight = 52.0;

class _VtopImportScreenState extends State<VtopImportScreen> {
  late final WebViewController _web;
  final WebViewCookieManager _cookies = WebViewCookieManager();

  Timer? _probeTimer;
  bool _probing = false;
  bool _leaving = false;
  bool _reading = false;

  /// 0–100 while a page loads, null when idle.
  int? _progress = 0;
  VtopPageStatus _status = loadingStatus;

  /// Set when the main page failed to load (no connection, DNS, TLS).
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _web = WebViewController();
    unawaited(_start());
  }

  Future<void> _start() async {
    // A previous visit may have been cut short (app killed): start logged out.
    await _clearSession();
    if (!mounted) return;
    await _web.setJavaScriptMode(JavaScriptMode.unrestricted); // VTOP needs JS.
    await _web.setNavigationDelegate(NavigationDelegate(
      onNavigationRequest: _onNavigationRequest,
      onPageStarted: _onPageStarted,
      onProgress: (p) {
        if (mounted) setState(() => _progress = p >= 100 ? null : p);
      },
      onPageFinished: (_) {
        if (!mounted) return;
        setState(() => _progress = null);
        _scheduleProbe(Duration.zero);
      },
      onUrlChange: (change) {
        final url = change.url;
        if (url != null && !isVtopUrl(url)) _onPageStarted(url);
      },
      onWebResourceError: (e) {
        if (!mounted || e.isForMainFrame == false) return;
        setState(() {
          _progress = null;
          // Cause in plain words, no raw net:: code (UI-150, UI-180).
          _loadError = 'VTOP did not load. Your connection may be off, or VTOP may be down. '
              'Check your connection, then load it again.';
        });
      },
    ));
    if (!mounted) return;
    await _web.loadRequest(vtopStartUrl);
    _scheduleProbe();
  }

  NavigationDecision _onNavigationRequest(NavigationRequest request) {
    if (isVtopUrl(request.url)) return NavigationDecision.navigate;
    if (request.isMainFrame) _notice(blockedLinkMessage(request.url));
    return NavigationDecision.prevent;
  }

  void _onPageStarted(String url) {
    if (!mounted) return;
    setState(() {
      _loadError = null;
      _status = isVtopUrl(url) ? loadingStatus : offSiteStatus;
    });
  }

  @override
  void dispose() {
    _probeTimer?.cancel();
    // Normal exits clear the session before popping (_leave); this covers a
    // route removed some other way.
    if (!_leaving) unawaited(_cookies.clearCookies().catchError((_) => false));
    super.dispose();
  }

  // --- page checks --------------------------------------------------------

  void _scheduleProbe([Duration after = _probeEvery]) {
    _probeTimer?.cancel();
    if (!mounted || _leaving) return;
    _probeTimer = Timer(after, _probe);
  }

  Future<void> _probe() async {
    if (_leaving || !mounted) return;
    if (_probing || _reading) {
      // Busy right now; check again later rather than stopping for good.
      _scheduleProbe();
      return;
    }
    _probing = true;
    try {
      final probe = PageProbe.fromJs(await _web.runJavaScriptReturningResult(probeJs));
      if (probe != null && mounted && !_reading && !_leaving) {
        final next = classifyVtopPage(probe);
        if (next.kind != _status.kind || next.message != _status.message) {
          setState(() => _status = next);
        }
      }
    } catch (_) {
      // The page is between loads; the next check will see it.
    } finally {
      _probing = false;
      _scheduleProbe();
    }
  }

  // --- actions ------------------------------------------------------------

  Future<void> _import() async {
    if (_reading || _leaving) return;
    setState(() => _reading = true);
    PageProbe? probe;
    try {
      // Read again: the semester may have changed since the last check.
      probe = PageProbe.fromJs(await _web.runJavaScriptReturningResult(probeJs));
    } catch (_) {
      probe = null;
    }
    if (!mounted) return;
    final status = probe == null
        ? const VtopPageStatus(
            VtopPageKind.gridUnreadable, 'The page could not be read. Wait for it to finish loading, then try again.')
        : classifyVtopPage(probe);
    final pageText = probe?.text;
    if (!status.canImport || pageText == null) {
      setState(() {
        _status = status;
        _reading = false;
      });
      _scheduleProbe();
      return;
    }
    await _leave(pageText);
  }

  Future<void> _goToTimetable() async {
    String result;
    try {
      result = decodeJsString(await _web.runJavaScriptReturningResult(goToTimetableJs));
    } catch (_) {
      result = 'error';
    }
    if (!mounted) return;
    if (result == 'clicked') {
      _scheduleProbe(const Duration(milliseconds: 300));
    } else {
      _notice('The Time Table menu item was not found. Open Time Table under Academics yourself.');
    }
  }

  Future<void> _reload() async {
    setState(() {
      _loadError = null;
      _progress = 0;
      _status = loadingStatus;
    });
    try {
      final url = await _web.currentUrl();
      if (url != null && isVtopUrl(url)) {
        await _web.reload();
      } else {
        await _web.loadRequest(vtopStartUrl);
      }
    } catch (_) {
      // Nothing more to do: the error view or the next check reports the state.
    }
  }

  /// System back: go back inside VTOP first, leave when there is no history.
  Future<void> _back() async {
    if (_leaving) return;
    var canGoBack = false;
    try {
      canGoBack = await _web.canGoBack();
    } catch (_) {
      canGoBack = false;
    }
    if (canGoBack) {
      await _web.goBack();
    } else {
      await _leave(null);
    }
  }

  /// Every way out ends here: stop checking, log out of VTOP in this app, pop.
  Future<void> _leave(String? pageText) async {
    if (_leaving) return;
    _probeTimer?.cancel();
    _leaving = true;
    if (mounted) setState(() {});
    await _clearSession();
    if (mounted) Navigator.of(context).pop(pageText);
  }

  /// Ends the VTOP login inside the app: cookies (app-wide; this is the app's
  /// only WebView), HTTP cache and the site's local storage. Each step is best
  /// effort; one failing does not stop the others.
  Future<void> _clearSession() async {
    try {
      await _cookies.clearCookies();
    } catch (_) {}
    try {
      await _web.clearCache();
    } catch (_) {}
    try {
      await _web.clearLocalStorage();
    } catch (_) {}
  }

  void _notice(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      // Floating: sits above the bottom bar instead of covering Import (UI-106).
      ..showSnackBar(SnackBar(content: Text(message), behavior: SnackBarBehavior.floating));
  }

  // --- UI -----------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final keyboardUp = MediaQuery.viewInsetsOf(context).bottom > 0;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_back());
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.close),
            tooltip: 'Close and log out of VTOP here',
            onPressed: _leaving ? null : () => _leave(null),
          ),
          // One name for route C everywhere (U-16, MD/design_system.md Voice).
          title: const Text('Open VTOP in the app'),
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: 'Reload page',
              onPressed: _leaving ? null : _reload,
            ),
          ],
        ),
        // In bottomNavigationBar so floating snack bars sit above it (UI-106) and
        // the keyboard covers it while the student types the login. It scrolls
        // inside 40% of the height, so large text never squeezes VTOP out.
        bottomNavigationBar: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.4),
          child: _BottomBar(
            status: _status,
            reading: _reading,
            leaving: _leaving,
            onImport: _import,
            onGoToTimetable: _goToTimetable,
            onBackToVtop: () => _web.loadRequest(vtopStartUrl),
          ),
        ),
        // The explainer scrolls inside 15% of the body height.
        body: LayoutBuilder(
          builder: (context, box) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Hidden while typing so the login form keeps its room.
              if (!keyboardUp)
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: box.maxHeight * 0.15),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    child: Text(
                      'Log in yourself. The app reads only the Time Table page, never your password, '
                      'and logs you out of VTOP here when you leave.',
                      style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ),
                ),
              SizedBox(
                height: 3,
                child: _progress == null
                    ? null
                    : LinearProgressIndicator(
                        // Reduced motion (UI-70): never the looping indeterminate bar.
                        value: _progress == 0 && !reduceMotion ? null : _progress! / 100,
                        semanticsLabel: 'Loading VTOP',
                      ),
              ),
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    WebViewWidget(controller: _web),
                    if (_loadError != null) _LoadErrorView(message: _loadError!, onRetry: _reload),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LoadErrorView extends StatelessWidget {
  const _LoadErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ColoredBox(
      color: theme.colorScheme.surface,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                liveRegion: true,
                child: Text(message, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
              ),
              const SizedBox(height: 16),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(48, _primaryHeight)),
                onPressed: onRetry,
                child: const Text('Load VTOP again'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.status,
    required this.reading,
    required this.leaving,
    required this.onImport,
    required this.onGoToTimetable,
    required this.onBackToVtop,
  });

  final VtopPageStatus status;
  final bool reading;
  final bool leaving;
  final VoidCallback onImport;
  final VoidCallback onGoToTimetable;
  final VoidCallback onBackToVtop;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final busy = reading || leaving;
    final secondary = OutlinedButton.styleFrom(minimumSize: const Size(48, 48));
    return Material(
      color: theme.colorScheme.surfaceContainer,
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                liveRegion: true,
                child: Text(status.message, style: theme.textTheme.bodyMedium),
              ),
              const SizedBox(height: 12),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (status.kind == VtopPageKind.offSite)
                    OutlinedButton(
                      style: secondary,
                      onPressed: busy ? null : onBackToVtop,
                      child: const Text('Back to VTOP'),
                    ),
                  if (status.canGoToTimetable)
                    OutlinedButton(
                      style: secondary,
                      onPressed: busy ? null : onGoToTimetable,
                      child: const Text('Go to Time Table'),
                    ),
                  // The one primary action (UI-26, UI-54); its label says why
                  // when it is off (UI-148).
                  FilledButton(
                    key: const ValueKey('vtop-import'),
                    style: FilledButton.styleFrom(minimumSize: const Size(48, _primaryHeight)),
                    onPressed: status.canImport && !busy ? onImport : null,
                    child: Text(reading ? 'Reading the page…' : status.importLabel, textAlign: TextAlign.center),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
