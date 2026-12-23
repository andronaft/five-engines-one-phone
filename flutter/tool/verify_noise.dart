// dart run tool/verify_noise.dart  (from flutter/): checks lib/noise.dart against common/vectors.txt.
import 'dart:io';
import '../lib/noise.dart';

void main() {
  final want = <String, double>{};
  for (final line in File('../common/vectors.txt').readAsLinesSync()) {
    final parts = line.split(' = ');
    if (parts.length == 2) want[parts[0].trim()] = double.parse(parts[1]);
  }
  final got = <String, double>{
    'hash(0,0,0,1)': hash3(0, 0, 0, 1),
    'hash(1,2,3,1)': hash3(1, 2, 3, 1),
    'hash(-5,7,-11,7)': hash3(-5, 7, -11, 7),
    'fbm(10.5,20.25,-3.75)': fbm(10.5, 20.25, -3.75),
    'density(0,50,0)': density(0, 50, 0),
    'density(12,-30,25)': density(12, -30, 25),
  };
  var ok = true;
  for (final k in want.keys) {
    final g = got[k]!, w = want[k]!;
    final pass = (g - w).abs() <= 1e-6;
    ok &= pass;
    print('${pass ? 'OK  ' : 'FAIL'} $k = ${g.toStringAsFixed(9)} (want ${w.toStringAsFixed(9)})');
  }
  exit(ok ? 0 : 1);
}
