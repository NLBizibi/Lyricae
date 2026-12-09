import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../data/models.dart';
import '../logic/answer_check.dart';
import '../logic/masking.dart';

class QuizScreen extends StatefulWidget {
  const QuizScreen({
    super.key,
    required this.items,
    required this.title,
    this.startIndex = 0,
  });

  final List<QuizItem> items;
  final String title;
  final int startIndex;

  @override
  State<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends State<QuizScreen> {
  late final List<QuizItem> _items;
  final _controller = TextEditingController();
  final _focusNode = FocusNode();

  int _index = 0;
  AnswerCheck? _check;
  bool _finished = false;
  int _correct = 0;
  int _almost = 0;
  int _wrong = 0;

  @override
  void initState() {
    super.initState();
    _items = widget.items.sublist(widget.startIndex.clamp(0, widget.items.length));
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  QuizItem get _current => _items[_index];

  MaskedLyric get _masked {
    final item = _current;
    return maskAnswer(
      lines: item.stanzaLines,
      targetLine: item.targetLineIndex,
      offsetStart: item.blank.offsetStart,
      span: item.blank.lineSpan,
      answer: item.blank.answerText,
    );
  }

  void _submit() {
    if (_check != null || _finished) {
      return;
    }
    final given = _controller.text.trim();
    if (given.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Écris ce qui manque avant de valider.')),
      );
      return;
    }
    final result = checkAnswer(given, _current.blank.answerText);
    _applyResult(result, given);
  }

  void _giveUp() {
    if (_check != null || _finished) {
      return;
    }
    final result = AnswerCheck(
      verdict: AnswerVerdict.wrong,
      similarity: 0,
      normalizedExpected: _current.blank.answerText,
    );
    _applyResult(result, '');
  }

  void _applyResult(AnswerCheck result, String given) {
    final services = AppScope.of(context);
    services.progress.record(
      blank: _current.blank,
      verdict: result.verdict,
      given: given,
    );

    setState(() {
      _check = result;
      if (result.verdict == AnswerVerdict.correct) {
        _correct++;
      } else if (result.verdict == AnswerVerdict.almost) {
        _almost++;
      } else {
        _wrong++;
      }
    });
    _focusNode.unfocus();
  }

  void _next() {
    if (_index + 1 >= _items.length) {
      setState(() => _finished = true);
      return;
    }
    setState(() {
      _index++;
      _check = null;
      _controller.clear();
    });
    _focusNode.requestFocus();
  }

  void _replay() {
    setState(() {
      _index = 0;
      _check = null;
      _finished = false;
      _correct = 0;
      _almost = 0;
      _wrong = 0;
      _controller.clear();
    });
    _focusNode.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(4),
          child: LinearProgressIndicator(
            value: _finished
                ? 1
                : (_index + (_check == null ? 0 : 1)) / _items.length,
            minHeight: 4,
            backgroundColor:
                theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
          ),
        ),
      ),
      body: SafeArea(
        child: _finished ? _buildSummary(theme) : _buildQuestion(theme),
      ),
    );
  }

  Widget _buildQuestion(ThemeData theme) {
    final masked = _masked;
    final checked = _check != null;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                'Trou ${_index + 1} / ${_items.length}',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const Spacer(),
              _ValueChip(blank: _current.blank),
            ],
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: masked.before),
                    TextSpan(
                      text: masked.masked,
                      style: TextStyle(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.2,
                      ),
                    ),
                    TextSpan(text: masked.after),
                  ],
                ),
                style: theme.textTheme.titleMedium?.copyWith(
                  height: 1.6,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _controller,
            focusNode: _focusNode,
            autofocus: true,
            enabled: !checked,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              hintText: 'Écris la parole manquante…',
              prefixIcon: Icon(Icons.edit_outlined),
            ),
          ),
          const SizedBox(height: 12),
          if (!checked) ...[
            FilledButton(
              onPressed: _submit,
              child: const Text('Valider'),
            ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: _giveUp,
              child: const Text('Je ne sais pas'),
            ),
          ] else
            _FeedbackCard(
              check: _check!,
              revealed: masked.revealed,
              given: _controller.text.trim(),
              onNext: _next,
              isLast: _index + 1 >= _items.length,
            ),
        ],
      ),
    );
  }

  Widget _buildSummary(ThemeData theme) {
    final total = _correct + _almost + _wrong;
    final successes = _correct + _almost;
    final percent = total == 0 ? 0 : (successes / total * 100).round();

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              percent >= 80
                  ? Icons.emoji_events_rounded
                  : Icons.auto_stories_rounded,
              size: 72,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 16),
            Text(
              '$successes / $total',
              style: theme.textTheme.displaySmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              'bonnes réponses · $percent %',
              style: theme.textTheme.bodyLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _SummaryPill(
                  label: 'Exactes',
                  value: _correct,
                  color: Colors.green,
                ),
                const SizedBox(width: 8),
                _SummaryPill(
                  label: 'Presque',
                  value: _almost,
                  color: Colors.orange,
                ),
                const SizedBox(width: 8),
                _SummaryPill(
                  label: 'Ratés',
                  value: _wrong,
                  color: theme.colorScheme.error,
                ),
              ],
            ),
            const SizedBox(height: 28),
            FilledButton.icon(
              onPressed: _replay,
              icon: const Icon(Icons.replay_rounded),
              label: const Text('Rejouer'),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Terminer'),
            ),
          ],
        ),
      ),
    );
  }
}

class _FeedbackCard extends StatelessWidget {
  const _FeedbackCard({
    required this.check,
    required this.revealed,
    required this.given,
    required this.onNext,
    required this.isLast,
  });

  final AnswerCheck check;
  final String revealed;
  final String given;
  final VoidCallback onNext;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (color, icon, title, message) = switch (check.verdict) {
      AnswerVerdict.correct => (
          Colors.green,
          Icons.check_circle_rounded,
          'Bonne réponse !',
          'Tu connais la chanson.',
        ),
      AnswerVerdict.almost => (
          Colors.orange,
          Icons.adjust_rounded,
          'Presque !',
          'Quelques mots diffèrent, on considère que c\'est acquis.',
        ),
      AnswerVerdict.wrong => (
          theme.colorScheme.error,
          Icons.cancel_rounded,
          'Raté',
          'La réponse exacte est affichée ci-dessous.',
        ),
    };

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color),
              const SizedBox(width: 8),
              Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(message, style: theme.textTheme.bodySmall),
          const SizedBox(height: 12),
          Text(
            'Réponse attendue',
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            revealed.trim(),
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          if (check.verdict == AnswerVerdict.wrong && given.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Ta réponse : « $given »',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: onNext,
            child: Text(isLast ? 'Voir le bilan' : 'Suivant'),
          ),
        ],
      ),
    );
  }
}

class _ValueChip extends StatelessWidget {
  const _ValueChip({required this.blank});

  final BlankView blank;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = blank.format == BlankFormat.points
        ? theme.colorScheme.primary
        : theme.colorScheme.tertiary;
    return Tooltip(
      message: blank.valueLabel,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          blank.shortValueLabel,
          style: theme.textTheme.labelMedium?.copyWith(
            color: color,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _SummaryPill extends StatelessWidget {
  const _SummaryPill({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        '$value $label',
        style: theme.textTheme.labelMedium?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
