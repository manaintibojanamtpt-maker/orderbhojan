import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:orderbhojan/core/config/environment_config.dart';

void main() {
  test('GOOGLE_MAPS_FLUTTER_ENABLED defaults to false', () {
    expect(EnvironmentConfig.googleMapsFlutterEnabled, isFalse);
  });

  test('AndroidManifest configures MAPS_API_KEY placeholder without hardcoded secret', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(manifest.contains('com.google.android.geo.API_KEY'), isTrue);
    expect(manifest.contains(r'${MAPS_API_KEY}'), isTrue);
    expect(manifest.contains('AIza'), isFalse);
  });

  test('map_pin_picker_sheet uses GoogleMap when enabled and has no hardcoded city coords', () {
    final src = File('lib/features/home/presentation/widgets/map_pin_picker_sheet.dart').readAsStringSync();
    expect(src.contains('GoogleMap('), isTrue);
    expect(src.contains('12.9716'), isFalse);
    expect(src.contains('77.5946'), isFalse);
  });
}
