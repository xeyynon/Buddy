import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:url_launcher/url_launcher.dart';

import '../vtop/vtop_import_screen.dart';

/// VTOP's address, as the student types it in a browser.
const vtopAddress = 'vtop.vitap.ac.in';

/// The phone features the import screens use, as plain functions so widget
/// tests can replace each one.
class ImportPlatform {
  const ImportPlatform({
    this.readClipboard = _readClipboard,
    this.pickImages = _pickImages,
    this.openVtopInBrowser = _openVtopInBrowser,
    this.openVtopInApp = VtopImportScreen.open,
  });

  /// Text on the clipboard, or null if there is none.
  final Future<String?> Function() readClipboard;

  /// Image files the student picked (paths, in picking order); empty if cancelled.
  final Future<List<String>> Function() pickImages;

  /// Opens VTOP in the phone's browser. False if no browser could open it.
  final Future<bool> Function() openVtopInBrowser;

  /// Route C: VTOP inside the app. The page text, or null if the student backed out.
  final Future<String?> Function(BuildContext context) openVtopInApp;
}

Future<String?> _readClipboard() async => (await Clipboard.getData(Clipboard.kTextPlain))?.text;

Future<List<String>> _pickImages() async {
  final files = await FilePicker.pickFiles(type: FileType.image);
  return [for (final f in files) if (f.path != null) f.path!];
}

Future<bool> _openVtopInBrowser() async {
  try {
    return await launchUrl(Uri.https(vtopAddress, '/'), mode: LaunchMode.externalApplication);
  } on PlatformException {
    return false;
  }
}
