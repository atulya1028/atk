import 'package:atk/common/theme/atk_palette.dart';
import 'package:atk/common/widgets/back_navigation_button.dart';
import 'package:atk/common/widgets/novtek_brand_widgets.dart';
import 'package:atk/patient/bloc/survey_question_cubit.dart';
import 'package:atk/patient/models/survey_args.dart';
import 'package:atk/patient/widgets/responsive_action.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../../common/widgets/lottie_progress_widgets.dart';
import 'survey_questions.dart';
import 'package:atk/common/widgets/atk_copyable_icon.dart';

/// Survey flow: one API-provided question per page, resuming at the first
/// unanswered question.
class SurveyQuestionPage extends StatefulWidget {
  const SurveyQuestionPage({super.key, required this.args});
  final SurveyArgs args;

  @override
  State<SurveyQuestionPage> createState() => _SurveyQuestionPageState();
}

class _SurveyQuestionPageState extends State<SurveyQuestionPage> {
  static const _teal = AtkPalette.brand;
  static const _bg = AtkPalette.canvas;
  static const _optionBorder = AtkPalette.fieldOutline;

  late final _controller = PageController(
    initialPage: context.read<SurveyQuestionCubit>().state.page.clamp(
      0,
      1 << 30,
    ),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.select((SurveyQuestionCubit cubit) => cubit);
    return BlocListener<SurveyQuestionCubit, SurveyQuestionState>(
      listenWhen: (previous, current) =>
          previous.page != current.page ||
          previous.error != current.error ||
          previous.completed != current.completed,
      listener: (context, state) {
        if (state.error != null) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(state.error ?? '')));
          context.read<SurveyQuestionCubit>().clearError();
        }
        if (state.completed) {
          Navigator.pop(context, state.score ?? 0);
        } else if (state.page >= 0 && _controller.hasClients) {
          _controller.animateToPage(
            state.page,
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
          );
        }
      },
      child: StreamBuilder<SurveyQuestionState>(
        key: ObjectKey(cubit),
        stream: cubit.stream,
        initialData: cubit.state,
        builder: (context, snapshot) =>
            _buildSurvey(context, snapshot.requireData),
      ),
    );
  }

  Widget _buildSurvey(BuildContext context, SurveyQuestionState state) {
    final cubit = context.read<SurveyQuestionCubit>();
    final items = cubit.items;
    final canGoBack = cubit.canGoBack;
    final currentItem = (state.page >= 0 && state.page < items.length)
        ? items[state.page]
        : null;
    final isLastPage = state.page >= 0 && state.page == items.length - 1;
    final canGoForward =
        cubit.canGoForward &&
        !isLastPage &&
        currentItem?.kind != AnswerKind.number;
    final surveyLabel = switch (widget.args.type) {
      'INITIAL' => 'Initial Assessment',
      'DETAILED' => 'Detailed Assessment',
      _ => 'Mental Health Check-In',
    };

    return PopScope<Object?>(
      canPop: !state.busy && !canGoBack,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && canGoBack) {
          cubit.previousPage();
        }
      },
      child: Scaffold(
        backgroundColor: _bg,
        appBar: AppBar(
          backgroundColor: AtkPalette.surface,
          elevation: 0,
          scrolledUnderElevation: 0,
          leading: Center(
            child: BackNavigationButton(
              enabled: !state.busy,
              tooltip: 'Back to dashboard',
              onPressed: () {
                if (Navigator.canPop(context)) {
                  Navigator.pop(context);
                } else {
                  Navigator.pushReplacementNamed(context, '/home');
                }
              },
            ),
          ),
          title: Text(
            surveyLabel,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AtkPalette.ink,
            ),
          ),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(58),
            child: Container(
              decoration: const BoxDecoration(
                color: AtkPalette.surface,
                border: Border(bottom: BorderSide(color: AtkPalette.outline)),
              ),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 6,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 680),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            LottieProgressRing(
                              progress: cubit.progress,
                              size: 20,
                              color: _teal,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                '${cubit.percent}% Complete · '
                                '${cubit.answeredCount}/${cubit.totalPages} answered',
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFamily: 'Inter',
                                  color: _teal,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 2, 20, 12),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 680),
                        child: LottieLinearProgressBar(
                          value: cubit.progress,
                          color: _teal,
                          backgroundColor: AtkPalette.outline,
                          height: 7,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        body: state.page == -1
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Container(
                      padding: const EdgeInsets.all(28),
                      decoration: BoxDecoration(
                        color: AtkPalette.surface,
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: AtkPalette.outline),
                        boxShadow: AtkPalette.cardShadow(),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'Ready to submit your assessment',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: AtkPalette.ink,
                            ),
                          ),
                          const SizedBox(height: 16),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              onPressed: state.busy ? null : cubit.finish,
                              child: state.busy
                                  ? const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        LottieLoadingIndicator(
                                          size: 20,
                                          color: Colors.white,
                                        ),
                                        SizedBox(width: 8),
                                        Text('Submitting…'),
                                      ],
                                    )
                                  : const Text('Finish assessment'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              )
            : Column(
                children: [
                  Expanded(
                    child: PageView.builder(
                      controller: _controller,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: cubit.totalPages,
                      itemBuilder: (context, i) {
                        if (i >= items.length) return const SizedBox.shrink();
                        final item = items[i];
                        final Widget step;
                        if (item.kind == AnswerKind.number) {
                          step = _NumberStep(
                            item: item,
                            initialValue: state.answers[item.id],
                            enabled: !state.busy,
                            error: state.numberError,
                            submitLabel: i == items.length - 1
                                ? 'Submit'
                                : 'Next',
                            onInvalid: (value) =>
                                cubit.validateNumber(item, value),
                            onSubmit: (value) => cubit.answer(item, value),
                          );
                        } else {
                          step = _ChoiceStep(
                            item: item,
                            selected: state.answers[item.id],
                            enabled: !state.busy,
                            onPick: (value) => cubit.answer(item, value),
                          );
                        }
                        final section = item.section;
                        if (widget.args.type != 'INITIAL' ||
                            section == null ||
                            section.isEmpty) {
                          return step;
                        }
                        final sectionItems = items
                            .where((question) => question.section == section)
                            .toList();
                        final position = sectionItems.indexOf(item) + 1;
                        return Column(
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                              child: AtkPillBadge(
                                label:
                                    '$section · $position of ${sectionItems.length}',
                                color: AtkPalette.brand,
                              ),
                            ),
                            Expanded(child: step),
                          ],
                        );
                      },
                    ),
                  ),
                  if (canGoBack || canGoForward)
                    Container(
                      decoration: const BoxDecoration(
                        color: AtkPalette.surface,
                        border: Border(
                          top: BorderSide(color: AtkPalette.outline),
                        ),
                      ),
                      child: SafeArea(
                        top: false,
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 680),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(
                                16,
                                10,
                                16,
                                12,
                              ),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  if (canGoBack)
                                    BackNavigationButton(
                                      onPressed: cubit.previousPage,
                                      tooltip: 'Previous question',
                                    )
                                  else
                                    const SizedBox.shrink(),
                                  if (canGoForward)
                                    Flexible(
                                      child: FilledButton.icon(
                                        onPressed: cubit.nextPage,
                                        icon: const AtkCopyableIcon(
                                          LucideIcons.arrowRight,
                                          size: 18,
                                        ),
                                        label: const Text('Next'),
                                        style: FilledButton.styleFrom(
                                          backgroundColor: _teal,
                                          foregroundColor: Colors.white,
                                          overlayColor: Colors.transparent,
                                          minimumSize: const Size(0, 44),
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}

class _ChoiceStep extends StatelessWidget {
  const _ChoiceStep({
    required this.item,
    required this.onPick,
    required this.selected,
    required this.enabled,
  });
  final SurveyItem item;
  final ValueChanged<String> onPick;
  final String? selected;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: IntrinsicHeight(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
                  child: Column(
                    children: [
                      Expanded(child: _QuestionText(item.text)),
                      const SizedBox(height: 8),
                      for (final option in item.options)
                        Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: SizedBox(
                            width: (constraints.maxWidth * 0.92).clamp(
                              0.0,
                              540.0,
                            ),
                            child: OutlinedButton(
                              onPressed: enabled ? () => onPick(option) : null,
                              style: OutlinedButton.styleFrom(
                                overlayColor: Colors.transparent,
                                minimumSize: const Size(0, 52),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 18,
                                  vertical: 14,
                                ),
                                foregroundColor: selected == option
                                    ? _SurveyQuestionPageState._teal
                                    : AtkPalette.ink,
                                backgroundColor: selected == option
                                    ? AtkPalette.brandTint
                                    : AtkPalette.surface,
                                side: BorderSide(
                                  color: selected == option
                                      ? _SurveyQuestionPageState._teal
                                      : _SurveyQuestionPageState._optionBorder,
                                  width: 1.5,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 20,
                                    height: 20,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: selected == option
                                          ? _SurveyQuestionPageState._teal
                                          : Colors.transparent,
                                      border: Border.all(
                                        color: selected == option
                                            ? _SurveyQuestionPageState._teal
                                            : AtkPalette.fieldOutline,
                                        width: 1.8,
                                      ),
                                    ),
                                    child: selected == option
                                        ? const AtkCopyableIcon(
                                            LucideIcons.check,
                                            size: 12,
                                            color: Colors.white,
                                          )
                                        : null,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      option,
                                      style: const TextStyle(
                                        fontFamily: 'Inter',
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NumberStep extends StatefulWidget {
  const _NumberStep({
    required this.item,
    required this.initialValue,
    required this.enabled,
    required this.error,
    required this.onInvalid,
    required this.onSubmit,
    this.submitLabel = 'Next',
  });

  final SurveyItem item;
  final String? initialValue;
  final bool enabled;
  final String? error;
  final ValueChanged<String> onInvalid;
  final ValueChanged<String> onSubmit;
  final String submitLabel;

  @override
  State<_NumberStep> createState() => _NumberStepState();
}

class _NumberStepState extends State<_NumberStep> {
  late final _controller = TextEditingController(text: widget.initialValue);

  @override
  void didUpdateWidget(covariant _NumberStep oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.id != widget.item.id ||
        oldWidget.initialValue != widget.initialValue) {
      final nextText = widget.initialValue ?? '';
      if (_controller.text != nextText) {
        _controller.text = nextText;
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _continue() {
    final value = int.tryParse(_controller.text.trim());
    if (value == null ||
        value < (widget.item.min ?? 0) ||
        value > (widget.item.max ?? 999)) {
      widget.onInvalid(_controller.text);
      return;
    }
    widget.onSubmit(value.toString());
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => SingleChildScrollView(
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: constraints.maxHeight),
        child: IntrinsicHeight(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 540),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
                child: Column(
                  children: [
                    Expanded(child: _QuestionText(widget.item.text)),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _controller,
                      enabled: widget.enabled,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: AtkPalette.ink,
                      ),
                      onSubmitted: (_) => _continue(),
                      decoration: InputDecoration(
                        hintText: 'Enter number',
                        errorText: widget.error,
                        filled: true,
                        fillColor: AtkPalette.surface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    ResponsiveAction(
                      height: 48,
                      child: FilledButton(
                        onPressed: widget.enabled ? _continue : null,
                        style: FilledButton.styleFrom(
                          backgroundColor: _SurveyQuestionPageState._teal,
                          foregroundColor: Colors.white,
                          overlayColor: Colors.transparent,
                          minimumSize: const Size(0, 48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: Text(
                          widget.submitLabel,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _QuestionText extends StatelessWidget {
  const _QuestionText(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
        decoration: BoxDecoration(
          color: AtkPalette.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AtkPalette.outline),
          boxShadow: AtkPalette.cardShadow(),
        ),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 21,
            height: 1.38,
            color: AtkPalette.ink,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
          ),
        ),
      ),
    );
  }
}
