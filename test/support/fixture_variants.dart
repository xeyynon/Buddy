// Real VTOP fixtures with one deliberate change, for tests of doubtful data.
import 'package:flutter_test/flutter_test.dart';

import 'grid_from_copy.dart';

const winter2425 = 'AP2024254_winter_2024-25';

/// The Winter 2024-25 copy with one header time changed: LAB End of column 15
/// reads 16:45 instead of VTOP's 16:50, so it no longer agrees with the shipped
/// layout. Two registered classes sit in that column: L45 (MAT1011, THU) and
/// L51 (CSE1005, FRI); the importer flags both.
String copyWithWrongLabEnd() {
  final original = text(winter2425);
  const from = '\t15:40\t16:50\t16:50\t';
  const to = '\t15:40\t16:45\t16:50\t';
  expect(from.allMatches(original).length, 1, reason: 'pattern must hit the LAB End row only');
  return original.replaceFirst(from, to);
}

