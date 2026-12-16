import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutship/core/api/api_client.dart';
import 'package:scoutship/core/session/session_store.dart';
import 'package:scoutship/core/theme/app_theme.dart';

/// A fake HTTP adapter that answers every endpoint the app calls with
/// fixed data.
///
/// The golden images have to be byte-identical between runs, so nothing in
/// the fixtures may depend on the clock or on a real network. Deadlines are
/// deliberately far in the future so the deadline pill always renders the
/// same date rather than a shrinking "closes in N days" count.
class GoldenAdapter implements HttpClientAdapter {
  /// When true the list endpoints return empty arrays, so the golden shows
  /// the screen's empty state instead of its content.
  final bool empty;

  const GoldenAdapter({this.empty = false});

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final path = options.uri.path;

    // The review cards ask for their screenshot as bytes. A real PNG keeps
    // the image builder on the success path, so no shimmer is left running
    // (an infinite animation would make pumpAndSettle hang).
    if (path.startsWith('/admin/submissions/') && path.endsWith('/image')) {
      return ResponseBody.fromBytes(
        _screenshotBytes,
        200,
        headers: {
          Headers.contentTypeHeader: ['image/png'],
        },
      );
    }

    if (empty) {
      switch (path) {
        case '/postings':
        case '/saved-searches':
        case '/admin/submissions':
        case '/admin/users':
          return _json(const <Object>[]);
      }
    }

    switch (path) {
      case '/postings':
        return _json(_postings);
      case '/saved-searches':
        return _json(_savedSearches);
      case '/admin/submissions':
        return _json(_submissions);
      case '/admin/users':
        return _json(_users);
      case '/me':
        return _json(_me);
      default:
        return _json(<String, dynamic>{});
    }
  }

  /// A 240 x 160 stand-in for an uploaded screenshot: a heading bar, four
  /// lines of body text and a button, so the review card's image area is
  /// visibly filled rather than blank. White, not surfaceMuted, so it does
  /// not blend into the canvas behind it.
  static final Uint8List _screenshotBytes = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAPAAAACgCAYAAAAy2+FlAAAAAXNSR0IArs4c6QAA'
    'AARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAAKQSURBVHhe7dmx'
    'bVVBFEVROnCB5CRIDl2vIwc0YSQCoj8aiX95bzasJZ0SdnS+vP/4+DSz5n4FDPQI'
    'GMIEDGEChjABQ5iAIUzAECZgCBMwhAkYwgQMYQKGMAFD2EjAL2+vZuNjT8B27NgT'
    'sB079gRsx449AduxY0/AduzYE7AdO/YEbMeOPQHbsWNPwHbs2BOwHTv2BGzHjr2R'
    'gIF7CBjCBAxhAoYwAUOYgCFMwBAmYAgTMIQJGMIEDGEChrCRgL9+/2Zmf7hnCNjs'
    '5j1DwGY37xkCNrt5zxCw2c17hoDNbt4zRgIG7iFgCBMwhAkYwgQMYQKGMAFDmIAh'
    'bCTgR+e02f+6KwnYbHhXErDZ8K4kYLPhXUnAZsO7koDNhnelkYCBewgYwgQMYQKG'
    'MAFDmIAhTMAQJmAIGwn40ZltZo83ScBmF2+SgM0u3iQBm128SQI2u3iTBGx28SaN'
    'BAzcQ8AQJmAIEzCECRjCBAxhAoYwAUPYSMCPzmr7d8a5BGzbcS4B23acS8C2HecS'
    'sG3HuQRs23GukYCBewgYwgQMYQKGMAFDmIAhTMAQJmAIEzCECRjCBAxhAoYwAUOY'
    'gCFMwBAmYAgTMIQJGMJGAn55e7W/OFgRcGCwIuDAYEXAgcGKgAODFQEHBisCDgxW'
    'BBwYrAg4MFgRcGCwIuDAYEXAgcGKgAODFQEHBisCDgxWBBwYrAg4MFgRcGCwIuDA'
    'YEXAgcGKgAODFQEHBisjAQP3EDCECRjCBAxhAoYwAUOYgCFMwBAmYAgTMIQJGMIE'
    'DGEChjABQ5iAIUzAECZgCBMwhAkYwgQMYQKGMAFDmIAhTMAQJmAIEzCECRjCBAxh'
    'AoYwAUOYgCFMwBAmYAj7HbCZFffx+RNrDRf9I9xnfQAAAABJRU5ErkJggg==',
  );
  @override
  void close({bool force = false}) {}

  ResponseBody _json(Object body) {
    return ResponseBody.fromString(
      jsonEncode(body),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  /// The clock every golden is rendered against.
  static final DateTime now = DateTime(2026, 6, 15, 9, 30);

  static const List<Map<String, dynamic>> _postings = [
    {
      'id': 1,
      'title': 'Graduate Software Engineer Programme',
      'company_name': 'Flutterwave',
      'location': 'Lagos, Nigeria',
      'skill_tags': ['Dart', 'Flutter', 'APIs'],
      'field': 'software_engineering',
      'opportunity_type': 'graduate_trainee',
      // Far enough away that the pill always reads as a date, never a
      // shrinking day count.
      'deadline': '2030-03-20',
    },
    {
      'id': 2,
      'title': 'Data Analyst Intern',
      'company_name': 'Kobo360',
      'location': 'Remote',
      'skill_tags': ['SQL', 'Python'],
      'field': 'data_ai',
      'opportunity_type': 'internship',
      'deadline': '2030-01-15',
    },
    {
      'id': 3,
      'title': 'Product Management Summer Internship',
      'company_name': 'Moniepoint',
      'location': 'Abuja',
      'skill_tags': ['Research', 'Strategy'],
      'field': 'marketing',
      'opportunity_type': 'internship',
      'deadline': '2030-06-01',
    },
    {
      'id': 4,
      'title': 'Finance Trainee Programme',
      'company_name': 'Access Bank',
      'location': 'Lagos, Nigeria',
      'skill_tags': ['Excel', 'Reporting'],
      'field': 'finance',
      'opportunity_type': 'graduate_trainee',
      'deadline': null,
    },
  ];

  static const List<Map<String, dynamic>> _savedSearches = [
    {
      'id': 1,
      'field': 'software_engineering',
      'opportunity_type': 'graduate_trainee',
      'location_query': 'Lagos',
      'skill_tags': <String>[],
      'frequency': 'daily',
      'created_at': '2026-06-15T08:00:00Z',
    },
    {
      'id': 2,
      'field': 'data_ai',
      'opportunity_type': 'internship',
      'location_query': 'Remote',
      'skill_tags': <String>[],
      'frequency': 'paused',
      'created_at': '2026-06-14T08:00:00Z',
    },
  ];

  static const List<Map<String, dynamic>> _submissions = [
    {
      'id': 3,
      'submitted_by_user_id': 7,
      'submitted_by_email': 'ada@example.com',
      'raw_text': 'Chevron internship 2026\nApply at chevron.example.com',
      'note': 'Saw this on their careers page.',
      'image_path': null,
      'parsed_fields': {
        'title': 'Chevron Internship 2026',
        'company': 'Chevron',
        'location': 'Lagos',
        'field': 'oil_gas',
        'opportunity_type': 'internship',
        'skill_tags': ['Engineering'],
      },
      'status': 'pending_review',
      'created_at': '2026-06-15T07:15:00Z',
    },
    {
      'id': 4,
      'submitted_by_user_id': null,
      'raw_text': 'Telecom graduate trainee scheme. Applications close soon.',
      'note': null,
      'image_path': null,
      'parsed_fields': {
        'title': 'Graduate Trainee Scheme',
        'company': null,
        'location': 'Abuja',
        'field': 'other',
        'opportunity_type': 'graduate_trainee',
        'skill_tags': <String>[],
      },
      'status': 'pending_review',
      'created_at': '2026-06-13T07:15:00Z',
    },
  ];

  static const List<Map<String, dynamic>> _users = [
    {
      'id': 1,
      'email': 'saim@example.com',
      'role': 'admin',
      'can_repost': true,
    },
    {
      'id': 2,
      'email': 'ada@example.com',
      'role': 'reviewer',
      'can_repost': false,
    },
    {
      'id': 3,
      'email': 'tunde@example.com',
      'role': 'user',
      'can_repost': false,
    },
  ];

  static const Map<String, dynamic> _me = {
    'id': 1,
    'email': 'saim@example.com',
    'role': 'admin',
    'can_repost': true,
    'interested_types': <String>[],
    'interested_fields': <String>[],
  };
}

/// Builds an [ApiClient] wired to the fake adapter.
///
/// Pass [empty] to render a screen with no data, which is how the golden
/// matrix covers the empty states.
ApiClient goldenApiClient({bool empty = false}) {
  FlutterSecureStorage.setMockInitialValues({});
  final api = ApiClient(session: SessionStore());
  api.dio.httpClientAdapter = GoldenAdapter(empty: empty);
  return api;
}

/// The viewport sizes the specification asks the golden matrix to cover.
class GoldenSize {
  final String name;
  final Size size;

  const GoldenSize(this.name, this.size);

  /// A phone, a large phone, a tablet, a laptop and a desktop.
  static const List<GoldenSize> all = [
    GoldenSize('360x640', Size(360, 640)),
    GoldenSize('390x844', Size(390, 844)),
    GoldenSize('768x1024', Size(768, 1024)),
    GoldenSize('1280x800', Size(1280, 800)),
    GoldenSize('1920x1080', Size(1920, 1080)),
  ];
}

/// The text scales the specification asks the golden matrix to cover.
const List<double> kGoldenTextScales = [1.0, 1.3];

/// Applies a viewport and a text scale to the test window.
void applyGoldenViewport(
  WidgetTester tester, {
  required Size size,
  required double textScale,
}) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  tester.view.padding = FakeViewPadding.zero;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPadding);
}

/// Pumps until the frame settles, failing fast instead of hanging.
///
/// The default timeout is ten minutes, so a skeleton shimmer that never
/// stops stalls the whole suite without saying why. Fifteen seconds is far
/// longer than any screen needs to settle.
Future<void> settleGolden(WidgetTester tester) {
  return tester.pumpAndSettle(
    const Duration(milliseconds: 50),
    EnginePhase.sendSemanticsUpdate,
    const Duration(seconds: 15),
  );
}

/// Decodes [bytes] into the image cache.
///
/// Widget tests run on a fake clock, so the engine's image decoder never
/// completes and an image would paint blank in the golden even though it
/// loaded fine. Call this inside [WidgetTester.runAsync] with the exact byte
/// list the widget will use — `MemoryImage` equality is by byte-list
/// identity, so a copy would miss the cache. The widget then finds the
/// decoded image synchronously and paints it on the next frame.
Future<void> decodeIntoImageCache(Uint8List bytes) async {
  final provider = MemoryImage(bytes);
  final stream = provider.resolve(ImageConfiguration.empty);
  final completer = Completer<void>();

  late final ImageStreamListener listener;
  void finish() {
    if (!completer.isCompleted) completer.complete();
    stream.removeListener(listener);
  }

  listener = ImageStreamListener(
    (image, synchronousCall) => finish(),
    onError: (error, stackTrace) => finish(),
  );
  stream.addListener(listener);
  await completer.future;
}

/// Wraps a screen in the app's real theme with the given text scale.
///
/// The scale is applied through the media query so the whole subtree,
/// including the app's own typography, scales together.
Widget goldenHost(Widget child, double textScale) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light(),
    builder: (context, inner) {
      final media = MediaQuery.of(context);
      return MediaQuery(
        data: media.copyWith(
          textScaler: TextScaler.linear(textScale),
        ),
        child: inner ?? const SizedBox.shrink(),
      );
    },
    home: child,
  );
}
