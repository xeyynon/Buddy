/// Phone makers known to stop apps in the background to save battery, and
/// their page on dontkillmyapp.com (each page checked to exist on 2026-12-09;
/// an unknown path there answers 404).
class PhoneMaker {
  const PhoneMaker(this.name, this.slug);

  /// As the maker writes its name.
  final String name;

  /// The page name on dontkillmyapp.com.
  final String slug;

  Uri get stepsPage => Uri.https(dontKillMyAppHost, '/$slug');

  @override
  bool operator ==(Object other) => other is PhoneMaker && other.slug == slug;

  @override
  int get hashCode => slug.hashCode;
}

const dontKillMyAppHost = 'dontkillmyapp.com';
final dontKillMyAppHome = Uri.https(dontKillMyAppHost, '/');

const _xiaomi = PhoneMaker('Xiaomi', 'xiaomi');

/// Keys are Android's Build.MANUFACTURER, lower-cased.
const _makers = {
  'xiaomi': _xiaomi,
  'redmi': _xiaomi,
  'poco': _xiaomi,
  'samsung': PhoneMaker('Samsung', 'samsung'),
  'oneplus': PhoneMaker('OnePlus', 'oneplus'),
  'oppo': PhoneMaker('Oppo', 'oppo'),
  'vivo': PhoneMaker('Vivo', 'vivo'),
  'realme': PhoneMaker('Realme', 'realme'),
  'huawei': PhoneMaker('Huawei', 'huawei'),
  'google': PhoneMaker('Google', 'google'),
  'motorola': PhoneMaker('Motorola', 'motorola'),
};

/// The maker for Android's Build.MANUFACTURER, or null when it is unknown or
/// could not be read (the screen then shows the general steps page).
PhoneMaker? phoneMakerOf(String? manufacturer) {
  if (manufacturer == null) return null;
  return _makers[manufacturer.trim().toLowerCase()];
}
