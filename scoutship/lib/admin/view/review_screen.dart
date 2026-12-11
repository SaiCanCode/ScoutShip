import 'package:flutter/material.dart';
import 'package:scoutship/core/theme/app_theme.dart';
import 'package:scoutship/core/widgets/widgets.dart';
import 'package:scoutship/admin/model/admin_models.dart';
import 'package:scoutship/admin/viewmodel/review_view_model.dart';

class ReviewScreen extends StatefulWidget {
  final ReviewViewModel viewModel;

  const ReviewScreen({super.key, required this.viewModel});

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  @override
  void initState() {
    super.initState();
    widget.viewModel.load();
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1100),
        child: ListenableBuilder(
          listenable: widget.viewModel,
          builder: (context, _) {
            final vm = widget.viewModel;
            return LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 720;
                if (isWide) {
                  return Padding(
                    padding: const EdgeInsets.all(32),
                    child: _content(vm, crossAxisCount: 2),
                  );
                }
                return SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: _content(vm, crossAxisCount: 1, shrinkWrap: true),
                );
              },
            );
          },
        ),
      ),
    );
  }

  Widget _content(ReviewViewModel vm, {required int crossAxisCount, bool shrinkWrap = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppTheme.primary,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.fact_check,
                color: Colors.white,
                size: 22,
              ),
            ),
            const SizedBox(width: 16),
            const Text(
              'Review queue',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(width: 12),
            if (!vm.loading)
              PillBadge(
                text: '${vm.items.length} pending',
                backgroundColor: AppTheme.primaryLight,
                textColor: AppTheme.primary,
              ),
          ],
        ),
        const SizedBox(height: 16),
        if (vm.lastAction != null)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFECFDF5),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFBBF7D0)),
            ),
            child: Row(
              children: [
                const Icon(Icons.check_circle, color: AppTheme.success, size: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    vm.lastAction!,
                    style: const TextStyle(color: AppTheme.success, fontSize: 14),
                  ),
                ),
              ],
            ),
          ),
        if (vm.error != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFFEF2F2),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFFECACA)),
            ),
            child: Row(
              children: [
                const Icon(Icons.error_outline, color: AppTheme.error, size: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    vm.error!,
                    style: const TextStyle(color: AppTheme.error, fontSize: 14),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        if (vm.loading)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: CircularProgressIndicator(color: AppTheme.primary),
            ),
          )
        else if (vm.items.isEmpty)
          _emptyState()
        else if (crossAxisCount == 2)
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 16,
              mainAxisSpacing: 16,
              childAspectRatio: 1.6,
            ),
            itemCount: vm.items.length,
            itemBuilder: (context, index) =>
                _submissionCard(vm, vm.items[index], compact: true),
          )
        else
          ...vm.items.map((s) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _submissionCard(vm, s),
              )),
      ],
    );
  }

  Widget _emptyState() {
    return Container(
      padding: const EdgeInsets.all(48),
      child: Column(
        children: [
          const Icon(Icons.task_alt, size: 64, color: AppTheme.textMuted),
          const SizedBox(height: 16),
          const Text(
            'Queue is clear.',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: AppTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'New crowd submissions will appear here for review.',
            style: TextStyle(fontSize: 14, color: AppTheme.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _submissionCard(ReviewViewModel vm, AdminSubmission s,
      {bool compact = false}) {
    final title = s.title ?? s.rawText;
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.textPrimary,
                  ),
                  maxLines: compact ? 2 : 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (s.company != null)
                Text(
                  s.company!,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppTheme.textSecondary,
                  ),
                ),
            ],
          ),
          if (s.location != null) ...[
            const SizedBox(height: 4),
            Text(
              s.location!,
              style: const TextStyle(
                fontSize: 13,
                color: AppTheme.textSecondary,
              ),
            ),
          ],
          if (s.note != null && s.note!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'Submitter note: ${s.note}',
                style: const TextStyle(
                  fontSize: 12,
                  color: Color(0xFF1D4ED8),
                ),
              ),
            ),
          ],
          if (!compact) ...[
            const SizedBox(height: 8),
            Text(
              s.rawText,
              style: const TextStyle(
                fontSize: 13,
                color: AppTheme.textSecondary,
                height: 1.4,
              ),
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
            ),
            if (s.imagePath != null) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(Icons.image, size: 14, color: AppTheme.textMuted),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Screenshot on file: ${s.imagePath}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.textMuted,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ],
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: vm.loading ? null : () => _confirmReject(vm, s),
                  icon: const Icon(Icons.close, size: 18),
                  label: const Text('Reject'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.error,
                    side: const BorderSide(color: AppTheme.error),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: vm.loading ? null : () => vm.approve(s.id),
                  icon: const Icon(Icons.check, size: 18),
                  label: const Text('Approve'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _confirmReject(ReviewViewModel vm, AdminSubmission s) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Reject submission?'),
        content: const Text(
          'It will be marked rejected and never published.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.error,
              foregroundColor: Colors.white,
            ),
            child: const Text('Reject'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await vm.reject(s.id);
    }
  }
}
