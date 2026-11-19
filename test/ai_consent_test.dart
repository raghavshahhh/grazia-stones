import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grazia_stones/core/services/ai_consent.dart';
import 'package:grazia_stones/core/services/ai_endpoint_client.dart';

/// Guideline 5.1.2(i): without consent, no AI request may leave the phone.
class _CountingAdapter implements HttpClientAdapter {
  int calls = 0;
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<List<int>>? body, Future<void>? cancel) async {
    calls++;
    return ResponseBody.fromString('{"ok":true}', 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _CountingAdapter adapter;
  late HttpClientAdapter original;
  setUp(() {
    adapter = _CountingAdapter();
    original = AIEndpointClient.dio.httpClientAdapter;
    AIEndpointClient.dio.httpClientAdapter = adapter;
  });
  tearDown(() {
    AIEndpointClient.dio.httpClientAdapter = original;
    AiConsent.debugGranted = null;
  });

  test('declined consent: nothing is sent', () async {
    AiConsent.debugGranted = false;
    await expectLater(AIEndpointClient.post('/api/aarna', {'message': 'hi'}), throwsA(isA<AiConsentDeclined>()));
    expect(adapter.calls, 0);
  });

  test('no consent and no screen to ask on: nothing is sent', () async {
    // No app running, so no dialog can be shown: must fail closed.
    await expectLater(AIEndpointClient.post('/api/wall-detect', {'image': 'x'}), throwsA(isA<AiConsentDeclined>()));
    expect(adapter.calls, 0);
  });

  test('quota check sends no user data: no dialog, request goes out', () async {
    AiConsent.debugGranted = false;
    expect(await AIEndpointClient.post('/api/ai-quota', const {}, sendsUserData: false), {'ok': true});
    expect(adapter.calls, 1);
  });

  test('granted consent: the request goes out', () async {
    AiConsent.debugGranted = true;
    expect(await AIEndpointClient.post('/api/aarna', {'message': 'hi'}), {'ok': true});
    expect(adapter.calls, 1);
  });
}
