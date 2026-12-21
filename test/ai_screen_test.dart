import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mydraw/ai/ai_api.dart';
import 'package:mydraw/ai/ai_screen.dart';
import 'package:mydraw/l10n/l10n.dart';
import 'package:mydraw/services/blob_store.dart';

void main() {
  final png = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==');

  http.Client fakeServer(List<String> calls) => MockClient((req) async {
        calls.add('${req.method} ${req.url.path}');
        expect(req.headers['Authorization'], 'Bearer tok');
        switch (req.url.path) {
          case '/v1/me':
            return http.Response(jsonEncode({'user': {'id': 1, 'credits': 3, 'appAccountToken': 'u'}}), 200);
          case '/v1/jobs':
            return http.Response(
                jsonEncode({
                  'jobs': [
                    {
                      'id': 'j1', 'status': 'done', 'views': ['side'], 'error': null, 'created': 1797000000, 'finished': 1,
                      'files': {'side': {'pose.png': '/f/pose.png', 'result.ora': '/f/result.ora'}},
                    },
                    {'id': 'j2', 'status': 'failed', 'views': ['front'], 'error': 'moderation', 'created': 1797000000,
                      'finished': 1, 'files': {}},
                  ]
                }),
                200);
          case '/f/pose.png':
            return http.Response.bytes(png, 200);
          case '/f/result.ora':
            return http.Response.bytes(Uint8List.fromList([1, 2, 3]), 200);
        }
        return http.Response('{"detail":"nope"}', 404);
      });

  testWidgets('signed in: credits, results, open returns the .ora', (tester) async {
    final blobs = MemoryBlobStore();
    await blobs.write('ai.session', Uint8List.fromList(utf8.encode('tok')));
    final calls = <String>[];
    final api = AiApi(blobs, client: fakeServer(calls));
    AiOpenRequest? opened;
    tester.view.physicalSize = const Size(1400, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => opened = await Navigator.of(context).push<AiOpenRequest>(
              MaterialPageRoute(builder: (_) => AiScreen(api: api, available: true, listenPurchases: false))),
          child: const Text('go'),
        ),
      ),
    ));
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.text('3 credits'), findsOneWidget);
    expect(find.textContaining('this picture is not allowed'), findsOneWidget);
    expect(find.text('Open as artwork'), findsOneWidget);
    await tester.tap(find.text('Open as artwork'));
    await tester.pumpAndSettle();
    expect(opened?.ora, [1, 2, 3]);
    expect(calls, contains('GET /f/result.ora'));
  });

  testWidgets('not signed in: Apple sign-in; elsewhere: iPad only', (tester) async {
    Future<void> show(bool available) => tester.pumpWidget(MaterialApp(
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: AiScreen(
              key: UniqueKey(),
              api: AiApi(MemoryBlobStore(), client: MockClient((_) async => http.Response('', 500))),
              available: available,
              listenPurchases: false),
        ));
    await show(true);
    await tester.pumpAndSettle();
    expect(find.textContaining('Sign in with Apple to use'), findsOneWidget);
    await show(false);
    await tester.pumpAndSettle();
    expect(find.textContaining('available in the iPad app'), findsOneWidget);
  });
}
