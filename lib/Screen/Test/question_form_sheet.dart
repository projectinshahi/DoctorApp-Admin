import 'package:flutter/material.dart';

import '../../core/theam/theam_dart.dart';
import '../../models/admin_test_model.dart';
import '../../models/question_bank_model.dart';
import '../../services/admin_test_service.dart';
import '../../services/question_bank_service.dart';

/// Add or edit one question.
///
/// Nothing here is marked required. A stem can be an image alone — an ECG is
/// often the whole question — and so can an option, and the CSV importer
/// accepts exactly that. Marking the text fields required would make every
/// image-only question it imported uneditable.
///
/// The real rule is "text or image, never neither", checked per field before
/// the request; the server's 400 is the backstop, not the first line.
///
/// Options A–D are required. E and F are optional, as in the CSV: hidden until
/// the uploader adds them (or the question being edited already has them), F
/// only after E, and the correct answer can only be a filled option. All six
/// are always sent, a hidden one as "" — that is how a removed E/F is cleared
/// on the server.
///
/// [QuestionFormSheet.qbank] reuses the same form to edit a QBank question
/// (PUT /api/questions/:id). The question bank is stricter: the question and
/// every option need TEXT (an image is extra, never instead), as the
/// backend's readOptions requires. The paper-only fields (section, subject,
/// topic, position) give way to difficulty and marks; subject, topic and tags
/// are not sent, so the question stays in the quiz it was opened from.
class QuestionFormSheet extends StatefulWidget {
  final int testId;
  final TestPreviewQuestion? existing;

  /// Existing section names, offered as suggestions while still accepting a
  /// new one — sections are derived from these labels, not a fixed list.
  final List<String> knownSections;

  /// Where an appended question lands. The server refuses anything above
  /// lastOrder + 1.
  final int nextOrder;

  /// Replaces the network call (tests). Receives the exact request body.
  final Future<TestResult> Function(Map<String, dynamic> payload)? submit;

  /// The QBank question being edited. Set only by [QuestionFormSheet.qbank].
  final Question? bankQuestion;

  /// Replaces the QBank network call (tests). Receives the exact PUT body.
  final Future<QuestionResult> Function(Map<String, dynamic> payload)?
      bankSubmit;

  const QuestionFormSheet({
    super.key,
    required this.testId,
    this.existing,
    this.knownSections = const [],
    required this.nextOrder,
    this.submit,
  })  : bankQuestion = null,
        bankSubmit = null;

  /// Edit one question-bank (QBank) question.
  const QuestionFormSheet.qbank({
    super.key,
    required Question question,
    Future<QuestionResult> Function(Map<String, dynamic> payload)? onSubmit,
  })  : bankQuestion = question,
        bankSubmit = onSubmit,
        testId = 0,
        existing = null,
        knownSections = const [],
        nextOrder = 0,
        submit = null;

  @override
  State<QuestionFormSheet> createState() => _QuestionFormSheetState();
}

class _QuestionFormSheetState extends State<QuestionFormSheet> {
  late final _service = AdminTestService();
  late final _bankService = QuestionBankService();
  final _formKey = GlobalKey<FormState>();

  late final _questionText = TextEditingController();
  late final _questionImage = TextEditingController();
  late final _explanation = TextEditingController();
  late final _section = TextEditingController();
  late final _subject = TextEditingController();
  late final _topic = TextEditingController();
  late final _order = TextEditingController();
  late final _marksCorrect = TextEditingController();
  late final _marksIncorrect = TextEditingController();
  Difficulty _difficulty = Difficulty.medium;

  final _optionText =
      List.generate(_letters.length, (_) => TextEditingController());
  final _optionImage =
      List.generate(_letters.length, (_) => TextEditingController());

  /// How many option blocks are on screen: 4 (A–D), 5 (+E) or 6 (+F).
  int _shown = _requiredCount;

  /// '' when no letter is chosen — e.g. the chosen option was just removed.
  String _correct = 'A';
  bool _isBusy = false;
  String? _error;

  /// Field-level problems from the server's 400, shown under the field named.
  Map<String, String> _problems = const {};

  /// Same letters and rules as the backend's REQUIRED_OPTIONS (A–D) and
  /// OPTIONAL_OPTIONS (E, F).
  static const _letters = ['A', 'B', 'C', 'D', 'E', 'F'];
  static const _requiredCount = 4;

  bool get _isBank => widget.bankQuestion != null;
  bool get _isEdit => widget.existing != null || _isBank;

  @override
  void initState() {
    super.initState();
    final q = widget.existing;
    final b = widget.bankQuestion;
    if (b != null) {
      _questionText.text = b.questionText;
      _questionImage.text = b.questionImageUrl ?? '';
      _explanation.text = b.explanation ?? '';
      _difficulty = b.difficulty;
      _marksCorrect.text = _numText(b.marksCorrect);
      _marksIncorrect.text = _numText(b.marksIncorrect);
      final options = b.options.take(_letters.length).toList();
      for (var i = 0; i < options.length; i++) {
        _optionText[i].text = options[i].optionText;
        _optionImage[i].text = options[i].optionImageUrl ?? '';
      }
      final correct = options.indexWhere((o) => o.isCorrect);
      _correct = correct >= 0 ? _letters[correct] : '';
      // An older question with fewer than four options opens with empty
      // blocks to fill: the server now refuses fewer than four.
      _shown = options.length.clamp(_requiredCount, _letters.length);
    } else if (q != null) {
      _questionText.text = q.questionText;
      _questionImage.text = q.questionImageUrl ?? '';
      _explanation.text = q.explanation ?? '';
      _section.text = q.section ?? '';
      _subject.text = q.subject ?? '';
      _topic.text = q.topic ?? '';
      _order.text = q.questionOrder?.toString() ?? '';
      _correct = q.correctOption.trim().toUpperCase().isEmpty
          ? 'A'
          : q.correctOption.trim().toUpperCase();
      for (var i = 0; i < _letters.length && i < q.options.length; i++) {
        _optionText[i].text = q.options[i].text;
        _optionImage[i].text = q.options[i].imageUrl ?? '';
      }
      // A question that already has E/F opens with them showing and filled.
      _shown = q.options.length.clamp(_requiredCount, _letters.length);
    } else {
      _order.text = '${widget.nextOrder}';
    }
    // The correct-answer chips for E/F appear only once those are filled.
    for (final c in [..._optionText, ..._optionImage]) {
      c.addListener(_onOptionEdited);
    }
  }

  /// 1.0 shows as "1", 0.25 as "0.25".
  static String _numText(num value) =>
      value == value.roundToDouble() ? '${value.toInt()}' : '$value';

  void _onOptionEdited() {
    if (mounted) setState(() {});
  }

  /// QBank options need text (backend readOptions); a Mock Test option may
  /// be an image alone.
  bool _filled(int i) =>
      _optionText[i].text.trim().isNotEmpty ||
      (!_isBank && _optionImage[i].text.trim().isNotEmpty);

  /// Letters the correct answer may be: A–D always, E/F only when filled.
  List<String> get _answerLetters => [
        for (var i = 0; i < _shown; i++)
          if (i < _requiredCount || _filled(i)) _letters[i],
      ];

  void _addOption() {
    if (_shown >= _letters.length) return;
    setState(() => _shown++);
  }

  /// Only the last optional block can be removed, so E goes only once F is
  /// gone — removing E under a filled F would be the F-without-E the server
  /// refuses.
  Future<void> _removeLastOption() async {
    final i = _shown - 1;
    if (i < _requiredCount) return;
    final letter = _letters[i];

    if (_filled(i)) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Remove option $letter?'),
          content: const Text('Its text and image will be cleared when you save.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Keep it')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Remove')),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }

    setState(() {
      _optionText[i].clear();
      _optionImage[i].clear();
      if (_correct == letter) _correct = '';
      _shown--;
    });
  }

  @override
  void dispose() {
    for (final c in [
      _questionText,
      _questionImage,
      _explanation,
      _section,
      _subject,
      _topic,
      _order,
      _marksCorrect,
      _marksIncorrect,
      ..._optionText,
      ..._optionImage,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Text or image, never neither.
  String? _missing() {
    final needs = _isBank ? 'needs text' : 'needs text or an image';
    if (_isBank
        ? _questionText.text.trim().isEmpty
        : _questionText.text.trim().isEmpty &&
            _questionImage.text.trim().isEmpty) {
      return 'The question $needs';
    }
    for (var i = 0; i < _requiredCount; i++) {
      if (!_filled(i)) return 'Option ${_letters[i]} $needs';
    }
    // Backend rule "F needs E".
    if (_shown > 5 && _filled(5) && !_filled(4)) {
      return 'Fill option E before option F';
    }
    for (var i = _requiredCount; i < _shown; i++) {
      if (!_filled(i)) {
        return 'Option ${_letters[i]} is empty — fill it or remove it';
      }
    }
    if (!_answerLetters.contains(_correct)) {
      return 'The correct answer must be a filled option';
    }
    if (_isBank) {
      for (final (c, label) in [
        (_marksCorrect, 'Marks if correct'),
        (_marksIncorrect, 'Marks if wrong'),
      ]) {
        final t = c.text.trim();
        if (t.isNotEmpty && num.tryParse(t) == null) {
          return '$label must be a number';
        }
      }
    }
    return null;
  }

  /// PUT /api/questions/:id body. Options are replaced wholesale on the
  /// server, so only the shown ones go (a removed E/F simply is not sent).
  /// Subject, topic, tags and status are left out, so they stay as they are.
  /// An emptied image or explanation goes as null, which clears it.
  Map<String, dynamic> _bankPayload() {
    String? orNull(TextEditingController c) {
      final t = c.text.trim();
      return t.isEmpty ? null : t;
    }

    final marksCorrect = num.tryParse(_marksCorrect.text.trim());
    final marksIncorrect = num.tryParse(_marksIncorrect.text.trim());

    return {
      'questionText': _questionText.text.trim(),
      'questionImageUrl': orNull(_questionImage),
      'explanation': orNull(_explanation),
      'difficulty': _difficulty.apiValue,
      'marksCorrect': ?marksCorrect,
      'marksIncorrect': ?marksIncorrect,
      'options': [
        for (var i = 0; i < _shown; i++)
          {
            'optionText': _optionText[i].text.trim(),
            'optionImageUrl': orNull(_optionImage[i]),
            'isCorrect': _letters[i] == _correct,
            'displayOrder': i,
          },
      ],
    };
  }

  /// Empty strings are sent, not dropped: `""` clears a field on the server,
  /// and an admin removing an explanation means to remove it.
  Map<String, dynamic> _payload() {
    final order = int.tryParse(_order.text.trim());

    return {
      'questionText': _questionText.text.trim(),
      'questionImageUrl': _questionImage.text.trim(),
      // All six, always: a hidden E/F goes as "" so removing it really
      // clears it on the server instead of leaving the old value behind.
      for (var i = 0; i < _letters.length; i++) ...{
        'option${_letters[i]}': i < _shown ? _optionText[i].text.trim() : '',
        'option${_letters[i]}ImageUrl':
            i < _shown ? _optionImage[i].text.trim() : '',
      },
      'correctOption': _correct,
      'explanation': _explanation.text.trim(),
      'section': _section.text.trim(),
      'subject': _subject.text.trim(),
      'topic': _topic.text.trim(),
      if (order != null) 'questionOrder': order,
    };
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    final missing = _missing();
    if (missing != null) {
      setState(() => _error = missing);
      return;
    }

    setState(() {
      _isBusy = true;
      _error = null;
      _problems = const {};
    });

    if (_isBank) {
      final bankSubmit = widget.bankSubmit;
      final result = bankSubmit != null
          ? await bankSubmit(_bankPayload())
          : await _bankService.updateQuestionFields(
              widget.bankQuestion!.id, _bankPayload());
      if (!mounted) return;
      if (result.isSuccess) {
        Navigator.pop(context, true);
        return;
      }
      setState(() {
        _isBusy = false;
        _error = result.errorMessage ?? 'Could not save the question';
      });
      return;
    }

    final submit = widget.submit;
    final result = submit != null
        ? await submit(_payload())
        : _isEdit
        ? await _service.updateQuestion(
            widget.testId, widget.existing!.id, _payload())
        : await _service.createQuestion(widget.testId, _payload());

    if (!mounted) return;

    if (result.isSuccess) {
      Navigator.pop(context, true);
      return;
    }

    setState(() {
      _isBusy = false;
      _error = result.errorMessage;
      _problems = {
        for (final p in result.problems) p.field.toLowerCase(): p.message,
      };
    });
  }

  String? _problemFor(String field) =>
      _problems[field.toLowerCase()] ??
      _problems[field.toLowerCase().replaceAll('_', '')];

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 720),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 20, 22, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _isEdit ? 'Edit question' : 'Add a question',
                      style: const TextStyle(
                          fontSize: 16.5, fontWeight: FontWeight.w800),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: LmsColors.border),

            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _Hint(
                        _isBank
                            ? 'The question and every option need text. An '
                                'image URL is optional and shows alongside it.'
                            : 'A question or an option can be an image with no '
                                'text. Fill either side — just not neither.',
                      ),
                      const SizedBox(height: 16),

                      _field(_questionText, 'Question',
                          minLines: 3,
                          maxLines: 12,
                          errorText: _problemFor('question_text') ??
                              _problemFor('questionText')),
                      const SizedBox(height: 12),
                      _field(_questionImage, 'Question image URL',
                          hint: 'https://...',
                          errorText: _problemFor('question_image_url')),
                      const SizedBox(height: 20),

                      for (var i = 0; i < _shown; i++) ...[
                        _optionBlock(i),
                        const SizedBox(height: 14),
                      ],
                      if (_shown < _letters.length) ...[
                        OutlinedButton.icon(
                          onPressed: _addOption,
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: Text('Add option ${_letters[_shown]}'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: LmsColors.primary,
                            side: const BorderSide(color: LmsColors.border),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],

                      const SizedBox(height: 4),
                      const Text('Correct answer',
                          style: TextStyle(
                              fontSize: 12.5, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final letter in _answerLetters)
                            ChoiceChip(
                              label: Text(letter),
                              selected: _correct == letter,
                              onSelected: (_) =>
                                  setState(() => _correct = letter),
                              selectedColor: LmsColors.primarySoft,
                              labelStyle: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: _correct == letter
                                    ? LmsColors.primary
                                    : LmsColors.textDark,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 20),

                      _field(_explanation, 'Explanation',
                          minLines: 2, maxLines: 12),
                      const SizedBox(height: 14),

                      if (_isBank)
                        ..._bankFields()
                      else ...[
                        _sectionField(),
                        const SizedBox(height: 14),

                        Row(
                          children: [
                            Expanded(child: _field(_subject, 'Subject')),
                            const SizedBox(width: 12),
                            Expanded(child: _field(_topic, 'Topic')),
                          ],
                        ),
                        const SizedBox(height: 14),

                        _field(_order, 'Position in the paper',
                            keyboardType: TextInputType.number),
                        const SizedBox(height: 5),
                        _Hint(
                          _isEdit
                              ? 'Changing this swaps places with whatever '
                                  'question currently holds that position.'
                              : 'Leave as ${widget.nextOrder} to append. A '
                                  'lower number inserts here and shifts the '
                                  'rest down.',
                        ),
                      ],

                      if (_error != null) ...[
                        const SizedBox(height: 16),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: LmsColors.errorBg,
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(color: LmsColors.errorBorder),
                          ),
                          child: Text(_error!,
                              style: const TextStyle(
                                  fontSize: 12.5, color: LmsColors.error)),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),

            const Divider(height: 1, color: LmsColors.border),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: _isBusy ? null : () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 10),
                  FilledButton(
                    onPressed: _isBusy ? null : _save,
                    style: FilledButton.styleFrom(
                      backgroundColor: LmsColors.primary,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 22, vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11)),
                    ),
                    child: _isBusy
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white),
                          )
                        : Text(_isEdit ? 'Save changes' : 'Add question',
                            style: const TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _optionBlock(int i) {
    final letter = _letters[i];
    final problem = _problemFor('option_${letter.toLowerCase()}') ??
        _problemFor('option$letter');

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _correct == letter ? LmsColors.primarySoft : LmsColors.bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: problem != null
              ? LmsColors.errorBorder
              : _correct == letter
                  ? LmsColors.primary.withValues(alpha: 0.35)
                  : LmsColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('Option $letter',
                  style: const TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w800)),
              if (i >= _requiredCount) ...[
                const SizedBox(width: 6),
                const Text('(optional)',
                    style: TextStyle(
                        fontSize: 11.5, color: LmsColors.textGrey)),
              ],
              if (_correct == letter) ...[
                const SizedBox(width: 8),
                const Icon(Icons.check_circle_rounded,
                    size: 14, color: LmsColors.primary),
              ],
              if (i >= _requiredCount && i == _shown - 1) ...[
                const Spacer(),
                TextButton.icon(
                  key: ValueKey('remove-option-$letter'),
                  onPressed: _removeLastOption,
                  icon: const Icon(Icons.close_rounded, size: 16),
                  label: Text('Remove option $letter'),
                  style: TextButton.styleFrom(
                    foregroundColor: LmsColors.textGrey,
                    visualDensity: VisualDensity.compact,
                    textStyle: const TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          _field(_optionText[i], 'Text',
              dense: true, maxLines: 6),
          const SizedBox(height: 8),
          _field(_optionImage[i], 'Image URL',
              hint: 'https://...', dense: true, errorText: problem),
        ],
      ),
    );
  }

  /// QBank only: difficulty and marks, in place of the paper fields.
  List<Widget> _bankFields() => [
        const Text('Difficulty',
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final d in Difficulty.values)
              ChoiceChip(
                label: Text(d.label),
                selected: _difficulty == d,
                onSelected: (_) => setState(() => _difficulty = d),
                selectedColor: LmsColors.primarySoft,
                labelStyle: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: _difficulty == d
                      ? LmsColors.primary
                      : LmsColors.textDark,
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: _field(_marksCorrect, 'Marks if correct',
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _field(_marksIncorrect, 'Marks if wrong',
                  hint: 'e.g. -0.25',
                  keyboardType: const TextInputType.numberWithOptions(
                      decimal: true, signed: true)),
            ),
          ],
        ),
        const SizedBox(height: 5),
        const _Hint('Subject, topic and tags stay as they are.'),
      ];

  Widget _sectionField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _field(_section, 'Section', hint: 'Part A'),
        if (widget.knownSections.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final name in widget.knownSections)
                ActionChip(
                  label: Text(name, style: const TextStyle(fontSize: 11.5)),
                  onPressed: () => setState(() => _section.text = name),
                  backgroundColor: LmsColors.bg,
                  side: const BorderSide(color: LmsColors.border),
                ),
            ],
          ),
          const SizedBox(height: 4),
          const _Hint(
            'Sections are just labels on questions — typing a new name creates '
            'that part, and clearing it removes the question from every part.',
          ),
        ],
      ],
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    String? hint,
    int maxLines = 1,
    int? minLines,
    bool dense = false,
    String? errorText,
    TextInputType? keyboardType,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: TextStyle(
                fontSize: dense ? 11.5 : 12.5,
                fontWeight: dense ? FontWeight.w600 : FontWeight.w700,
                color: dense ? LmsColors.textGrey : LmsColors.textDark)),
        const SizedBox(height: 6),
        TextFormField(
          controller: controller,
          // Grows with the text up to maxLines, then scrolls. No length cap.
          minLines: minLines,
          maxLines: maxLines,
          keyboardType: maxLines > 1 ? TextInputType.multiline : keyboardType,
          style: const TextStyle(fontSize: 13),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle:
                const TextStyle(fontSize: 12.5, color: LmsColors.textGrey),
            errorText: errorText,
            filled: true,
            fillColor: Colors.white,
            isDense: dense,
            contentPadding: EdgeInsets.symmetric(
                horizontal: 12, vertical: dense ? 10 : 13),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: LmsColors.border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: LmsColors.border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: LmsColors.primary),
            ),
          ),
        ),
      ],
    );
  }
}

class _Hint extends StatelessWidget {
  final String text;
  const _Hint(this.text);

  @override
  Widget build(BuildContext context) => Text(
        text,
        style: const TextStyle(
            fontSize: 11.5, height: 1.35, color: LmsColors.textGrey),
      );
}
