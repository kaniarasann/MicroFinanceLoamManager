import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/errors/app_failure.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/validation/onboarding_validators.dart';
import '../../../../core/widgets/code_point_limit_formatter.dart';
import '../../../../core/widgets/form_gate.dart';
import '../../../company/application/members_providers.dart';

/// Opens the owner's "Company name" editor. Resolves true when the name
/// was changed.
Future<bool> showCompanyNameDialog(
  BuildContext context,
  String current,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (BuildContext _) => CompanyNameDialog(current: current),
    ) ??
    false;

/// Edit company name (Task 31): 2–80 characters; Save stays disabled while
/// the trimmed name equals the current one. One batch renames the company
/// and records a "Company renamed" activity entry (queues offline).
class CompanyNameDialog extends ConsumerStatefulWidget {
  const CompanyNameDialog({required this.current, super.key});

  final String current;

  @override
  ConsumerState<CompanyNameDialog> createState() => _CompanyNameDialogState();
}

class _CompanyNameDialogState extends ConsumerState<CompanyNameDialog> {
  late final TextEditingController _name = TextEditingController(
    text: widget.current,
  )..addListener(_changed);
  final GlobalKey<FormState> _form = GlobalKey<FormState>();
  String? _error;

  /// The name field's validator is the error source; the gate runs it on
  /// Save and holds Save while the rename is in flight.
  final FormGate _gate = FormGate();

  bool get _busy => _gate.saving;

  void _changed() => setState(() => _error = null);

  bool get _unchanged => _name.text.trim() == widget.current.trim();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_unchanged) return;
    final ok = _gate.trySubmit(
      const <FieldError>[],
      form: _form.currentState,
      revealIn: context,
    );
    setState(() {});
    if (!ok) return;
    try {
      final changed = await ref
          .read(membersActionsProvider)
          .renameCompany(_name.text);
      if (!mounted) return;
      setState(_gate.succeeded);
      Navigator.of(context).pop(changed);
    } on AppFailure catch (f) {
      if (mounted) {
        setState(() {
          _gate.failed();
          _error = f.userMessage;
        });
      }
    } on Object {
      // Not an AppFailure: unfreeze so Save can be pressed again.
      if (mounted) setState(_gate.failed);
      rethrow;
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      key: const ValueKey<String>('company_name_dialog'),
      title: const Text('Company name'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(
          minWidth: AppSizes.dialogMinWidth,
          maxWidth: AppSizes.dialogMaxWidth,
        ),
        child: Form(
          key: _form,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              TextFormField(
                key: const ValueKey<String>('company_name_field'),
                controller: _name,
                autofocus: true,
                enabled: !_busy,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.done,
                inputFormatters: const <CodePointLimitFormatter>[
                  CodePointLimitFormatter(OnboardingValidators.companyNameMax),
                ],
                decoration: const InputDecoration(
                  labelText: 'Company name',
                  helperText:
                      '2–80 characters. Every member sees the new '
                      'name after their app syncs.',
                  helperMaxLines: 3,
                ),
                validator: OnboardingValidators.companyName,
                onFieldSubmitted: (_) => _save(),
              ),
              if (_error != null) ...<Widget>[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  _error!,
                  key: const ValueKey<String>('company_name_error'),
                  style: AppTextStyles.bodyMd.copyWith(
                    color: AppColors.overdue,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          key: const ValueKey<String>('company_name_cancel'),
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey<String>('company_name_save'),
          onPressed: _busy || _unchanged ? null : _save,
          child: _busy
              ? const SizedBox.square(
                  dimension: AppSizes.iconSm,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Save'),
        ),
      ],
    );
  }
}
