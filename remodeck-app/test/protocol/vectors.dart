import 'dart:convert';
import 'dart:io';

/// Shared test vectors (../protocol/test-vectors.json), produced by the Swift
/// implementation. `flutter test` runs with CWD = the package root.
final Map<String, dynamic> vectors =
    jsonDecode(File('../protocol/test-vectors.json').readAsStringSync())
        as Map<String, dynamic>;

List<Map<String, dynamic>> get positiveCases =>
    (vectors['cases'] as List).cast<Map<String, dynamic>>();

List<Map<String, dynamic>> get negativeCases =>
    (vectors['negative_cases'] as List).cast<Map<String, dynamic>>();

List<int> b64(Object? s) => base64Decode(s as String);

List<int> hex(String s) => [
  for (var i = 0; i < s.length; i += 2)
    int.parse(s.substring(i, i + 2), radix: 16),
];
