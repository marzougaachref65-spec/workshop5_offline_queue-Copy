import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:workshop5_offline_queue/config/supabase_config.dart';

String buildJwt(String payload) {
  String encode(String value) =>
      base64Url.encode(utf8.encode(value)).replaceAll('=', '');

  return '${encode('{"alg":"HS256","typ":"JWT"}')}.'
      '${encode(payload)}.'
      'signature';
}

void main() {
  test('accepts publishable and anon keys', () {
    expect(SupabaseConfig.isPublishableKey('sb_publishable_example'), isTrue);
    expect(
      SupabaseConfig.isPublishableKey(buildJwt('{"role":"anon"}')),
      isTrue,
    );
  });

  test('rejects secret and service_role keys', () {
    expect(SupabaseConfig.isPublishableKey('sb_secret_example'), isFalse);
    expect(
      SupabaseConfig.isPublishableKey(buildJwt('{"role":"service_role"}')),
      isFalse,
    );
  });

  test('rejects an empty key', () {
    expect(SupabaseConfig.isPublishableKey('   '), isFalse);
  });
}
