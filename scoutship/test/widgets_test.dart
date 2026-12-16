import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutship/core/theme/app_theme.dart';
import 'package:scoutship/core/theme/opportunity_kind.dart';
import 'package:scoutship/core/widgets/widgets.dart';

Widget _host(Widget child) {
  return MaterialApp(
    theme: AppTheme.light(),
    home: Scaffold(body: SingleChildScrollView(child: child)),
  );
}

void main() {
  group('taxonomy helpers', () {
    test('maps known types and falls back for unknown values', () {
      expect(opportunityKindFrom('internship'), OpportunityKind.internship);
      expect(
        opportunityKindFrom('graduate_trainee'),
        OpportunityKind.graduateTrainee,
      );
      expect(opportunityKindFrom('FULL_TIME'), OpportunityKind.fullTime);
      expect(opportunityKindFrom('scholarship'), OpportunityKind.scholarship);
      expect(opportunityKindFrom('volunteering'), OpportunityKind.unknown);
      expect(opportunityKindFrom(null), OpportunityKind.unknown);
    });

    test('labels the eight field taxonomy values', () {
      expect(fieldLabel('software_engineering'), 'Software');
      expect(fieldLabel('mobile_development'), 'Mobile');
      expect(fieldLabel('data_ai'), 'Data & AI');
      expect(fieldLabel('agriculture'), 'Agriculture');
      expect(fieldLabel('oil_gas'), 'Oil & gas');
      expect(fieldLabel('finance'), 'Finance');
      expect(fieldLabel('marketing'), 'Marketing');
      expect(fieldLabel('other'), 'Other');
    });

    test('falls back to a readable label for an unknown value', () {
      expect(fieldLabel('urban-planning'), 'Urban planning');
      expect(fieldLabel('  '), '');
      expect(fieldLabel(null), '');
    });
  });

  group('TypeTag', () {
    testWidgets('renders the kind label', (tester) async {
      await tester.pumpWidget(
        _host(const TypeTag(kind: OpportunityKind.graduateTrainee)),
      );
      expect(find.text('Graduate trainee'), findsOneWidget);
    });

    testWidgets('unknown kind has a neutral fallback label', (tester) async {
      await tester.pumpWidget(
        _host(const TypeTag(kind: OpportunityKind.unknown)),
      );
      expect(find.text('Other'), findsOneWidget);
    });
  });

  group('DeadlinePill', () {
    final now = DateTime(2026, 1, 1);

    testWidgets('tints deadlines inside seven days', (tester) async {
      await tester.pumpWidget(
        _host(DeadlinePill(date: DateTime(2026, 1, 4), now: now)),
      );
      expect(find.text('Closes in 3 days'), findsOneWidget);
    });

    testWidgets('shows a date when the deadline is further away', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(DeadlinePill(date: DateTime(2026, 1, 22), now: now)),
      );
      expect(find.text('Closes 22 Jan'), findsOneWidget);
    });

    testWidgets('renders nothing without a date', (tester) async {
      await tester.pumpWidget(_host(const DeadlinePill(date: null)));
      expect(find.byType(Text), findsNothing);
    });
  });

  group('OpportunityCard', () {
    testWidgets('shows company first, then title and tags', (tester) async {
      await tester.pumpWidget(
        _host(
          OpportunityCard(
            companyName: 'Flutterwave',
            location: 'Lagos, Nigeria',
            title: 'Graduate Software Engineer Programme',
            opportunityType: 'graduate_trainee',
            field: 'software_engineering',
            skillTags: const ['Dart', 'Flutter'],
            deadline: DateTime(2026, 1, 20),
          ),
        ),
      );

      expect(find.text('Flutterwave'), findsOneWidget);
      expect(find.text('Lagos, Nigeria'), findsOneWidget);
      expect(
        find.text('Graduate Software Engineer Programme'),
        findsOneWidget,
      );
      expect(find.text('Graduate trainee'), findsOneWidget);
      expect(find.text('Software'), findsOneWidget);
      expect(find.text('Dart'), findsOneWidget);
    });

    testWidgets('truncates a long company name to one line', (tester) async {
      const company = 'National Information Technology Development Agency';
      await tester.pumpWidget(
        _host(
          OpportunityCard(
            companyName: company,
            title: 'Data internship',
            opportunityType: 'internship',
          ),
        ),
      );

      final text = tester.widget<Text>(find.text(company));
      expect(text.maxLines, 1);
      expect(text.overflow, TextOverflow.ellipsis);
    });
  });

  group('controls', () {
    testWidgets('RoleSelector reports a single choice', (tester) async {
      String? picked;
      await tester.pumpWidget(
        _host(
          RoleSelector(
            value: 'member',
            options: const [
              RoleOption(value: 'member', label: 'Member'),
              RoleOption(value: 'reviewer', label: 'Reviewer'),
              RoleOption(value: 'admin', label: 'Admin'),
            ],
            onChanged: (value) => picked = value,
          ),
        ),
      );

      await tester.tap(find.text('Admin'));
      await tester.pump();
      expect(picked, 'admin');
    });

    testWidgets('ScoutSwitch reports toggles', (tester) async {
      bool? toggled;
      await tester.pumpWidget(
        _host(
          ScoutSwitch(
            label: 'Pause this alert',
            value: false,
            onChanged: (value) => toggled = value,
          ),
        ),
      );

      await tester.tap(find.byType(Switch));
      await tester.pump();
      expect(toggled, isTrue);
    });

    testWidgets('FilterChipX calls onTap', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _host(
          FilterChipX(
            label: 'Data AI',
            selected: true,
            dotColor: const Color(0xFF10B981),
            onTap: () => taps++,
          ),
        ),
      );

      await tester.tap(find.text('Data AI'));
      await tester.pump();
      expect(taps, 1);
    });
  });

  group('surfaces', () {
    testWidgets('AppCard forwards taps', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _host(AppCard(onTap: () => taps++, child: const Text('Tap me'))),
      );
      await tester.tap(find.text('Tap me'));
      await tester.pump();
      expect(taps, 1);
    });

    testWidgets('InlineBanner shows its message', (tester) async {
      await tester.pumpWidget(
        _host(
          const InlineBanner(
            kind: InlineBannerKind.error,
            message: 'Could not reach the server.',
          ),
        ),
      );
      expect(find.text('Could not reach the server.'), findsOneWidget);
    });

    testWidgets('EmptyState shows both actions', (tester) async {
      await tester.pumpWidget(
        _host(
          EmptyState(
            icon: Icons.search_off,
            title: 'Nothing here',
            message: 'Try clearing the filters.',
            primaryAction: FilledButton(
              onPressed: () {},
              child: const Text('Clear all filters'),
            ),
            secondaryAction: OutlinedButton(
              onPressed: () {},
              child: const Text('Submit an opportunity'),
            ),
          ),
        ),
      );
      expect(find.text('Clear all filters'), findsOneWidget);
      expect(find.text('Submit an opportunity'), findsOneWidget);
    });

    testWidgets('InitialAvatar uses the first letter', (tester) async {
      await tester.pumpWidget(
        _host(const InitialAvatar(email: 'samue@example.com')),
      );
      expect(find.text('S'), findsOneWidget);
    });
  });

  group('toast', () {
    testWidgets('appears and auto-dismisses', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () => showScoutToast(
                    context,
                    'Alert created and switched on.',
                    title: 'Alert created',
                  ),
                  child: const Text('show'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('show'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Alert created and switched on.'), findsOneWidget);

      await tester.pump(const Duration(seconds: 5));
      await tester.pump();
      expect(find.text('Alert created and switched on.'), findsNothing);
    });
  });
}
