// TEST-ONLY: a fake webview_flutter platform, so VtopImportScreen runs in widget
// tests without Android. It records what the screen asks the WebView to do and
// answers scripts the way webview_flutter_android 4.14.1 does (strings come back
// JSON-quoted; see AndroidWebViewController.runJavaScriptReturningResult).
import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

class FakeWebViewPlatform extends WebViewPlatform {
  final controllers = <FakeController>[];
  final delegates = <FakeNavigationDelegate>[];
  final cookieManagers = <FakeCookieManager>[];

  /// Everything the screen did, in order, across controller and cookie manager.
  final log = <String>[];

  /// What the page "is": returned for every script. Set by the test.
  Object? Function(String script) onScript = (_) => null;

  /// When set, scripts wait for it before answering (a slow page).
  Completer<void>? hold;

  FakeController get controller => controllers.single;
  FakeNavigationDelegate get delegate => delegates.last;

  @override
  PlatformWebViewController createPlatformWebViewController(PlatformWebViewControllerCreationParams params) {
    final c = FakeController(params, this);
    controllers.add(c);
    return c;
  }

  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(PlatformNavigationDelegateCreationParams params) {
    final d = FakeNavigationDelegate(params);
    delegates.add(d);
    return d;
  }

  @override
  PlatformWebViewCookieManager createPlatformCookieManager(PlatformWebViewCookieManagerCreationParams params) {
    final m = FakeCookieManager(params, this);
    cookieManagers.add(m);
    return m;
  }

  @override
  PlatformWebViewWidget createPlatformWebViewWidget(PlatformWebViewWidgetCreationParams params) =>
      FakeWebViewWidget(params);
}

class FakeController extends PlatformWebViewController {
  FakeController(super.params, this.platform) : super.implementation();

  final FakeWebViewPlatform platform;
  bool canGoBackValue = false;
  String? url;
  final scripts = <String>[];

  @override
  Future<void> setJavaScriptMode(JavaScriptMode javaScriptMode) async =>
      platform.log.add('setJavaScriptMode ${javaScriptMode.name}');

  @override
  Future<void> setPlatformNavigationDelegate(PlatformNavigationDelegate handler) async =>
      platform.log.add('setNavigationDelegate');

  @override
  Future<void> loadRequest(LoadRequestParams params) async {
    url = params.uri.toString();
    platform.log.add('loadRequest $url');
  }

  @override
  Future<String?> currentUrl() async => url;

  @override
  Future<void> reload() async => platform.log.add('reload');

  @override
  Future<bool> canGoBack() async => canGoBackValue;

  @override
  Future<void> goBack() async => platform.log.add('goBack');

  @override
  Future<void> clearCache() async => platform.log.add('clearCache');

  @override
  Future<void> clearLocalStorage() async => platform.log.add('clearLocalStorage');

  @override
  Future<Object> runJavaScriptReturningResult(String javaScript) async {
    scripts.add(javaScript);
    final hold = platform.hold;
    if (hold != null) await hold.future;
    final r = platform.onScript(javaScript);
    // Android: null → '' ; a JS string → JSON-quoted.
    if (r == null) return '';
    if (r is String) return jsonEncode(r);
    return r;
  }
}

class FakeNavigationDelegate extends PlatformNavigationDelegate {
  FakeNavigationDelegate(super.params) : super.implementation();

  NavigationRequestCallback? onNavigationRequest;
  PageEventCallback? onPageStarted;
  PageEventCallback? onPageFinished;
  ProgressCallback? onProgress;
  WebResourceErrorCallback? onWebResourceError;
  UrlChangeCallback? onUrlChange;

  @override
  Future<void> setOnNavigationRequest(NavigationRequestCallback onNavigationRequest) async =>
      this.onNavigationRequest = onNavigationRequest;

  @override
  Future<void> setOnPageStarted(PageEventCallback onPageStarted) async => this.onPageStarted = onPageStarted;

  @override
  Future<void> setOnPageFinished(PageEventCallback onPageFinished) async => this.onPageFinished = onPageFinished;

  @override
  Future<void> setOnProgress(ProgressCallback onProgress) async => this.onProgress = onProgress;

  @override
  Future<void> setOnWebResourceError(WebResourceErrorCallback onWebResourceError) async =>
      this.onWebResourceError = onWebResourceError;

  @override
  Future<void> setOnUrlChange(UrlChangeCallback onUrlChange) async => this.onUrlChange = onUrlChange;
}

class FakeCookieManager extends PlatformWebViewCookieManager {
  FakeCookieManager(super.params, this.platform) : super.implementation();

  final FakeWebViewPlatform platform;

  @override
  Future<bool> clearCookies() async {
    platform.log.add('clearCookies');
    return true;
  }
}

class FakeWebViewWidget extends PlatformWebViewWidget {
  FakeWebViewWidget(super.params) : super.implementation();

  @override
  Widget build(BuildContext context) => const SizedBox.expand(key: ValueKey('fake-webview'));
}
