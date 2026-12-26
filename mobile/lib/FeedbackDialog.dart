import 'package:flutter/material.dart';

/// The "Give Feedback" popup, shared by the student and tutor screens.
///
/// [onSubmit] runs while the popup shows a spinner; the popup closes after it.
class FeedbackDialog extends StatefulWidget {
  final String name;
  final String course;
  final Color color;
  final bool commentRequired;
  final Future<void> Function(int rating, String comment) onSubmit;

  const FeedbackDialog({
    super.key,
    required this.name,
    required this.course,
    required this.color,
    required this.onSubmit,
    this.commentRequired = false,
  });

  @override
  State<FeedbackDialog> createState() => _FeedbackDialogState();
}

class _FeedbackDialogState extends State<FeedbackDialog> {
  static const Color _ink = Color(0xFF172B35);
  static const Color _muted = Color(0xFF6B7A85);
  static const Color _soft = Color(0xFFF5F7FA);
  static const Color _line = Color(0xFFE3E8EC);
  static const Color _star = Color(0xFFF5B82E);
  static const List<String> _labels = [
    'Poor',
    'Fair',
    'Good',
    'Very Good',
    'Excellent',
  ];

  final TextEditingController _comment = TextEditingController();

  int _rating = 5;
  bool _submitting = false;
  String? _commentError;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final comment = _comment.text.trim();

    // Shown under the field: a snackbar would sit behind the popup.
    if (widget.commentRequired && comment.isEmpty) {
      setState(() => _commentError = 'Please write a comment');
      return;
    }

    setState(() => _submitting = true);

    await widget.onSubmit(_rating, comment);

    if (mounted) Navigator.pop(context);
  }

  OutlineInputBorder _border(Color color, [double width = 1]) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(13),
      borderSide: BorderSide(color: color, width: width),
    );
  }

  Widget _header() {
    return Row(
      children: [
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: widget.color.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(13),
          ),
          child: Icon(Icons.rate_review_outlined, color: widget.color),
        ),
        const SizedBox(width: 12),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Give Feedback',
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: _ink,
                ),
              ),
              Text(
                'Share your learning experience',
                style: TextStyle(fontSize: 12, color: _muted),
              ),
            ],
          ),
        ),
        IconButton(
          onPressed: _submitting ? null : () => Navigator.pop(context),
          icon: const Icon(Icons.close_rounded, color: _muted),
          style: IconButton.styleFrom(backgroundColor: _soft),
        ),
      ],
    );
  }

  Widget _who() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _soft,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: _ink,
            ),
          ),
          if (widget.course.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              widget.course,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, color: _muted),
            ),
          ],
        ],
      ),
    );
  }

  Widget _stars() {
    return Column(
      children: [
        // Scales down instead of overflowing on narrow phones.
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: List.generate(5, (index) {
              final star = index + 1;

              return IconButton(
                tooltip: '$star Star',
                onPressed:
                    _submitting ? null : () => setState(() => _rating = star),
                icon: Icon(
                  star <= _rating
                      ? Icons.star_rounded
                      : Icons.star_outline_rounded,
                  color: _star,
                  size: 38,
                ),
              );
            }),
          ),
        ),
        Text(
          '${_labels[_rating - 1]} ($_rating / 5)',
          style: TextStyle(
            color: widget.color,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }

  Widget _buttons() {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    );
    const textStyle = TextStyle(fontSize: 14, fontWeight: FontWeight.w700);

    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: _submitting ? null : () => Navigator.pop(context),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 48),
              foregroundColor: _ink,
              side: const BorderSide(color: _line),
              shape: shape,
              textStyle: textStyle,
            ),
            child: const Text('Cancel'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: ElevatedButton(
            onPressed: _submitting ? null : _submit,
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(0, 48),
              backgroundColor: widget.color,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: shape,
              textStyle: textStyle,
            ),
            child: _submitting
                ? const SizedBox(
                    height: 19,
                    width: 19,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text('Submit'),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_submitting,
      child: Dialog(
        backgroundColor: Colors.white,
        insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _header(),
                const SizedBox(height: 18),
                _who(),
                const SizedBox(height: 18),
                const Text(
                  'How was your experience?',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: _ink,
                  ),
                ),
                const SizedBox(height: 6),
                _stars(),
                const SizedBox(height: 18),
                const Text(
                  'Your Comments',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: _ink,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _comment,
                  enabled: !_submitting,
                  maxLines: 4,
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: (_) {
                    if (_commentError != null) {
                      setState(() => _commentError = null);
                    }
                  },
                  style: const TextStyle(fontSize: 14, color: _ink),
                  decoration: InputDecoration(
                    hintText: 'Write your feedback here...',
                    hintStyle: const TextStyle(fontSize: 13, color: _muted),
                    errorText: _commentError,
                    filled: true,
                    fillColor: _soft,
                    contentPadding: const EdgeInsets.all(14),
                    border: _border(_line),
                    enabledBorder: _border(_line),
                    focusedBorder: _border(widget.color, 1.5),
                  ),
                ),
                const SizedBox(height: 20),
                _buttons(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
