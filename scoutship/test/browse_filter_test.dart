import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:scoutship/browse/data/browse_handler.dart';
import 'package:scoutship/browse/view/browse_screen.dart';
import 'package:scoutship/browse/viewmodel/browse_view_model.dart';
import 'package:scoutship/core/api/api_client.dart';
import 'package:scoutship/core/session/session_store.dart';
import 'package:scoutship/core/theme/app_theme.dart';

class _RecordingAdapter implements HttpClientAdapter {
  final List<Map<String, dynamic>> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(Map<String, dynamic>.from(options.uri.queryParameters));
    return ResponseBody.fromString(
      jsonEncode(<dynamic>[]),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  testWidgets('filters and search reach the browse request', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});

    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final adapter = _RecordingAdapter();
    final api = ApiClient(session: SessionStore());
    api.dio.httpClientAdapter = adapter;
    final viewModel = BrowseViewModel(BrowseHandler(api));
    addTearDown(viewModel.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: BrowseScreen(
            viewModel: viewModel,
            currentIndex: 0,
            onIndexChanged: (_) {},
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));

    expect(adapter.requests, hasLength(1));
    expect(adapter.requests.last, {'limit': '20'});

    await tester.tap(find.text('Internship'));
    await tester.pumpAndSettle();

    expect(adapter.requests.last['type'], 'internship');
    expect(adapter.requests.last.containsKey('field'), isFalse);

    await tester.tap(find.text('Software'));
    await tester.pumpAndSettle();

    expect(adapter.requests.last['type'], 'internship');
    expect(adapter.requests.last['field'], 'software_engineering');

    await tester.enterText(find.byType(TextField), 'flutter');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    expect(adapter.requests.last['role'], 'flutter');
    expect(adapter.requests.last['type'], 'internship');
    expect(adapter.requests.last['field'], 'software_engineering');

    await tester.tap(find.text('Clear all (3)'));
    await tester.pumpAndSettle();

    expect(adapter.requests.last, {'limit': '20'});
    expect(viewModel.items, isEmpty);
    expect(find.text('Nothing published yet'), findsOneWidget);
  });
}
