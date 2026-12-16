import 'package:flutter/material.dart';
import 'package:scoutship/core/theme/app_theme.dart';

/// Dot / surface / text colours for an opportunity type.
@immutable
class TypeStyle {
  final Color dot;
  final Color surface;
  final Color text;

  const TypeStyle({
    required this.dot,
    required this.surface,
    required this.text,
  });
}

/// The four opportunity types the taxonomy recognises, plus [unknown]
/// so an unrecognised server value never crashes the UI.
enum OpportunityKind {
  internship,
  graduateTrainee,
  fullTime,
  scholarship,
  unknown,
}

extension OpportunityKindStyle on OpportunityKind {
  String get label => switch (this) {
        OpportunityKind.internship => 'Internship',
        OpportunityKind.graduateTrainee => 'Graduate trainee',
        OpportunityKind.fullTime => 'Full time',
        OpportunityKind.scholarship => 'Scholarship',
        OpportunityKind.unknown => 'Other',
      };

  TypeStyle get style => switch (this) {
        OpportunityKind.internship => const TypeStyle(
            dot: Color(0xFF10B981),
            surface: Color(0xFFD1FAE5),
            text: Color(0xFF0B6B5F),
          ),
        OpportunityKind.graduateTrainee => const TypeStyle(
            dot: Color(0xFF8B6CFF),
            surface: Color(0xFFEEE8FF),
            text: Color(0xFF5B3FD0),
          ),
        OpportunityKind.fullTime => const TypeStyle(
            dot: Color(0xFF3B82F6),
            surface: Color(0xFFE4EDFF),
            text: Color(0xFF2A5BDB),
          ),
        OpportunityKind.scholarship => const TypeStyle(
            dot: Color(0xFFF5A524),
            surface: Color(0xFFFFF1D6),
            text: Color(0xFF946000),
          ),
        OpportunityKind.unknown => const TypeStyle(
            dot: AppTheme.textMuted,
            surface: AppTheme.surfaceMuted,
            text: AppTheme.textSecondary,
          ),
      };
}

/// Maps a taxonomy string from the API (`internship`, `graduate_trainee`,
/// `full_time`, `scholarship`) to an [OpportunityKind]. Anything else is
/// [OpportunityKind.unknown].
OpportunityKind opportunityKindFrom(String? raw) {
  switch (raw?.trim().toLowerCase()) {
    case 'internship':
      return OpportunityKind.internship;
    case 'graduate_trainee':
      return OpportunityKind.graduateTrainee;
    case 'full_time':
      return OpportunityKind.fullTime;
    case 'scholarship':
      return OpportunityKind.scholarship;
    default:
      return OpportunityKind.unknown;
  }
}

/// The display label for a field taxonomy value.
///
/// The eight values the API stores do not all humanise cleanly — `data_ai`
/// would come out as "Data ai" and `oil_gas` as "Oil gas" — so every known
/// value has an explicit label here. A value the app has not seen before
/// still gets a readable form rather than the raw database string.
String fieldLabel(String? raw) {
  final value = raw?.trim().toLowerCase() ?? '';
  switch (value) {
    case 'software_engineering':
      return 'Software';
    case 'mobile_development':
      return 'Mobile';
    case 'data_ai':
      return 'Data & AI';
    case 'agriculture':
      return 'Agriculture';
    case 'oil_gas':
      return 'Oil & gas';
    case 'finance':
      return 'Finance';
    case 'marketing':
      return 'Marketing';
    case 'other':
      return 'Other';
    default:
      return _humanize(value);
  }
}

/// Splits an unknown taxonomy value on its separators and capitalises it.
String _humanize(String value) {
  if (value.isEmpty) return '';
  final words = value.split(RegExp(r'[_\-\s]+')).where((w) => w.isNotEmpty);
  final joined = words.join(' ');
  if (joined.isEmpty) return '';
  return joined[0].toUpperCase() + joined.substring(1);
}

/// Small colour dot for field filter chips (the chip surface stays
/// neutral). Unknown fields fall back to muted text grey.
Color fieldDotColor(String? raw) {
  switch (raw?.trim().toLowerCase()) {
    case 'software_engineering':
    case 'software':
    case 'engineering':
      return const Color(0xFF3B82F6);
    case 'mobile_development':
      return const Color(0xFF8B6CFF);
    case 'data_ai':
    case 'data':
      return const Color(0xFF10B981);
    case 'agriculture':
      return const Color(0xFF16A34A);
    case 'oil_gas':
      return const Color(0xFFF5A524);
    case 'finance':
      return const Color(0xFF0B6B5F);
    case 'marketing':
      return const Color(0xFFEC4899);
    case 'design':
      return const Color(0xFF8B6CFF);
    default:
      return AppTheme.textMuted;
  }
}
