import 'package:flutter/material.dart';
import 'package:scoutship/core/theme/app_theme.dart';
import 'package:scoutship/core/widgets/widgets.dart';
import 'package:scoutship/submit/viewmodel/submit_view_model.dart';

class SubmitScreen extends StatefulWidget {
  final SubmitViewModel viewModel;
  final int currentIndex;
  final ValueChanged<int> onIndexChanged;

  const SubmitScreen({
    super.key,
    required this.viewModel,
    required this.currentIndex,
    required this.onIndexChanged,
  });

  @override
  State<SubmitScreen> createState() => _SubmitScreenState();
}

class _SubmitScreenState extends State<SubmitScreen> {
  final TextEditingController _textController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();

  @override
  void dispose() {
    _textController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960),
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
                    child: _buildWide(vm),
                  );
                }
                return SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: _buildNarrow(vm),
                );
              },
            );
          },
        ),
      ),
    );
  }

  // ---------- Shared pieces ----------

  Widget _header() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: AppTheme.primary,
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(
            Icons.add_circle_outline,
            color: Colors.white,
            size: 24,
          ),
        ),
        const SizedBox(width: 16),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Seen an opportunity?',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.textPrimary,
                ),
              ),
              SizedBox(height: 4),
              Text(
                'One quick submission, one reviewer check, then it\'s visible to everyone.',
                style: TextStyle(
                  fontSize: 14,
                  color: AppTheme.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _sectionLabel(String text) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: AppTheme.textPrimary,
      ),
    );
  }

  Widget _textField(SubmitViewModel vm) {
    return TextField(
      controller: _textController,
      onChanged: vm.setText,
      maxLines: 4,
      textInputAction: TextInputAction.done,
      decoration: InputDecoration(
        hintText:
            'e.g. Software engineering internship at Flutterwave, Lagos, deadline Dec 20',
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    );
  }

  Widget _noteField(SubmitViewModel vm) {
    return TextField(
      controller: _noteController,
      onChanged: vm.setNote,
      maxLines: 2,
      decoration: InputDecoration(
        hintText: 'e.g. found this on IG',
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    );
  }

  Widget _noteHeader() {
    return Row(
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: AppTheme.primaryLight,
            borderRadius: BorderRadius.circular(8),
          ),
          child: const Icon(
            Icons.note,
            color: AppTheme.primary,
            size: 16,
          ),
        ),
        const SizedBox(width: 10),
        const Text(
          'Add a note (optional)',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: AppTheme.textPrimary,
          ),
        ),
      ],
    );
  }

  Widget _screenshotCard(SubmitViewModel vm) {
    return AppCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: AppTheme.primaryLight,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.image,
                  color: AppTheme.primary,
                  size: 16,
                ),
              ),
              const SizedBox(width: 10),
              const Text(
                'Add a screenshot',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            height: 140,
            decoration: BoxDecoration(
              color: const Color(0xFFF3F4F6),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: AppTheme.border,
                style: BorderStyle.solid,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.cloud_upload_outlined,
                  color: AppTheme.textMuted,
                  size: 32,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Drag a screenshot or click here to browse',
                  style: TextStyle(
                    fontSize: 14,
                    color: AppTheme.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: vm.loading ? null : vm.pickImage,
                  child: const Text('Choose image'),
                ),
              ],
            ),
          ),
          if (vm.image != null) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                const Icon(
                  Icons.check_circle,
                  color: AppTheme.success,
                  size: 16,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    vm.image!.path.split(RegExp(r'[\\/]')).last,
                    style: const TextStyle(
                      fontSize: 14,
                      color: AppTheme.textPrimary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _submitButton(SubmitViewModel vm) {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: ElevatedButton(
        onPressed: vm.loading ? null : vm.submit,
        child: vm.loading
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : const Text('Submit for review'),
      ),
    );
  }

  Widget _errorBox(SubmitViewModel vm) {
    if (vm.error == null) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFFECACA)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.error_outline,
            color: AppTheme.error,
            size: 20,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              vm.error!,
              style: const TextStyle(
                color: AppTheme.error,
                fontSize: 14,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------- Desktop layout: two columns, fits on screen ----------

  Widget _buildWide(SubmitViewModel vm) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _header(),
        const SizedBox(height: 24),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _sectionLabel('What did you see?'),
                  const SizedBox(height: 8),
                  _textField(vm),
                  const SizedBox(height: 20),
                  _noteHeader(),
                  const SizedBox(height: 8),
                  _noteField(vm),
                ],
              ),
            ),
            const SizedBox(width: 24),
            Expanded(
              child: _screenshotCard(vm),
            ),
          ],
        ),
        const SizedBox(height: 24),
        _submitButton(vm),
        const SizedBox(height: 16),
        _errorBox(vm),
      ],
    );
  }

  // ---------- Mobile layout: single column, scrolls ----------

  Widget _buildNarrow(SubmitViewModel vm) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _header(),
        const SizedBox(height: 24),
        _sectionLabel('What did you see?'),
        const SizedBox(height: 8),
        _textField(vm),
        const SizedBox(height: 24),
        _screenshotCard(vm),
        const SizedBox(height: 24),
        _noteHeader(),
        const SizedBox(height: 8),
        _noteField(vm),
        const SizedBox(height: 24),
        _submitButton(vm),
        const SizedBox(height: 16),
        _errorBox(vm),
      ],
    );
  }
}
