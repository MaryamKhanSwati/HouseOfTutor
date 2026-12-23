import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:house_of_tutor/services/earnings_service.dart';

const earningsPrimary = Color(0xFF1E8E7E);
const earningsBackground = Color(0xFFF4F7F9);
const earningsMuted = Color(0xFF78909C);
const earningsSuccess = Color(0xFF15966B);
const earningsWarning = Color(0xFFE69A28);
const earningsDanger = Color(0xFFE05252);

double asDouble(dynamic value) =>
    value is num ? value.toDouble() : double.tryParse('$value') ?? 0;

/// "Rs 12,345" (paisa shown only when present).
String money(dynamic value) {
  final amount = asDouble(value);
  final fixed = amount.abs().toStringAsFixed(2);
  final parts = fixed.split('.');
  final whole = parts[0].replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+$)'),
    (m) => '${m[1]},',
  );
  final paisa = parts[1] == '00' ? '' : '.${parts[1]}';
  return '${amount < 0 ? '-' : ''}Rs $whole$paisa';
}

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

String shortDate(dynamic value) {
  final date = DateTime.tryParse('${value ?? ''}');
  if (date == null) return '-';
  return '${date.day} ${_months[date.month - 1]} ${date.year}';
}

String apiDate(DateTime date) =>
    '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

String bucketLabel(dynamic start, String granularity) {
  final date = DateTime.tryParse('$start');
  if (date == null) return '';
  return switch (granularity) {
    'yearly' => '${date.year}',
    'monthly' => "${_months[date.month - 1]} '${date.year % 100}",
    _ => '${date.day} ${_months[date.month - 1]}',
  };
}

Color statusColor(String status) => switch (status) {
  'Paid' => earningsSuccess,
  'Processing' => Colors.blue,
  'Failed' => earningsDanger,
  'Cancelled' => Colors.grey,
  _ => earningsWarning,
};

class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key});
  final String status;

  @override
  Widget build(BuildContext context) {
    final color = statusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}

/// Loading / error / retry / pull-to-refresh wrapper. Give it a new key to
/// reload when filters change.
class AsyncView extends StatefulWidget {
  const AsyncView({super.key, required this.load, required this.builder});

  final Future<Map<String, dynamic>> Function() load;
  final List<Widget> Function(
    BuildContext context,
    Map<String, dynamic> data,
    VoidCallback reload,
  )
  builder;

  @override
  State<AsyncView> createState() => _AsyncViewState();
}

class _AsyncViewState extends State<AsyncView> {
  Map<String, dynamic>? _data;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await widget.load();
      if (!mounted) return;
      setState(() {
        _data = data;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is EarningsException
            ? e.message
            : 'Could not load data. Check your connection.';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _data == null) {
      return const Center(
        child: CircularProgressIndicator(color: earningsPrimary),
      );
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off, size: 42, color: earningsMuted),
              const SizedBox(height: 10),
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton(onPressed: _load, child: const Text('Try again')),
            ],
          ),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(12),
        physics: const AlwaysScrollableScrollPhysics(),
        children: widget.builder(context, _data!, _load),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState(this.message, {super.key});
  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
    child: Column(
      children: [
        const Icon(Icons.receipt_long, size: 44, color: earningsMuted),
        const SizedBox(height: 10),
        Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(color: earningsMuted),
        ),
      ],
    ),
  );
}

class SectionCard extends StatelessWidget {
  const SectionCard({super.key, this.title, required this.child});
  final String? title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Card(
    color: Colors.white,
    elevation: 0,
    margin: const EdgeInsets.only(bottom: 10),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null) ...[
            Text(
              title!,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
          ],
          child,
        ],
      ),
    ),
  );
}

class StatGrid extends StatelessWidget {
  const StatGrid(this.stats, {super.key});
  final List<(String, String, Color)> stats;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = constraints.maxWidth > 600 ? 4 : 2;
      final width = (constraints.maxWidth - 8 * (columns - 1)) / columns;
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (label, value, color) in stats)
            Container(
              width: width,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border(left: BorderSide(color: color, width: 4)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(color: earningsMuted, fontSize: 12),
                  ),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      value,
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      );
    },
  );
}

class DetailRow extends StatelessWidget {
  const DetailRow(this.label, this.value, {super.key});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 118,
          child: Text(
            label,
            style: const TextStyle(color: earningsMuted, fontSize: 12.5),
          ),
        ),
        Expanded(child: Text(value, style: const TextStyle(fontSize: 12.5))),
      ],
    ),
  );
}

/// One payment transaction, used by both the tutor and admin lists.
class TransactionCard extends StatelessWidget {
  const TransactionCard(
    this.item, {
    super.key,
    this.showTutor = false,
    this.action,
  });

  final Map item;
  final bool showTutor;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final first = item['firstClassDate'];
    final last = item['lastClassDate'];
    final classes = first == null
        ? '-'
        : first == last
        ? shortDate(first)
        : '${shortDate(first)} to ${shortDate(last)}';
    final bank = item['bankName'];
    final reason = item['rejectionReason'];
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${item['transactionId']}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              StatusChip('${item['status']}'),
            ],
          ),
          const SizedBox(height: 8),
          if (showTutor) DetailRow('Tutor', '${item['tutor']}'),
          DetailRow('Student', '${item['student']}'),
          DetailRow('Subject', '${item['subject']}'),
          DetailRow('Class date', classes),
          DetailRow('Gross amount', money(item['grossAmount'])),
          DetailRow('Net earnings', money(item['netAmount'])),
          DetailRow(
            'Payment method',
            '${item['paymentMethod']}${bank == null ? '' : ' ($bank)'}',
          ),
          if (item['reference'] != null)
            DetailRow('Bank reference', '${item['reference']}'),
          DetailRow('Transaction date', shortDate(item['transactionDate'])),
          if (reason != null && item['status'] == 'Failed')
            DetailRow('Reason', '$reason'),
          ?action,
        ],
      ),
    );
  }
}

/// Grouped bar chart that scrolls sideways when there are many periods.
class BarChart extends StatelessWidget {
  const BarChart({
    super.key,
    required this.labels,
    required this.series,
    required this.colors,
    required this.names,
  });

  final List<String> labels;
  final List<List<double>> series;
  final List<Color> colors;
  final List<String> names;

  @override
  Widget build(BuildContext context) {
    final peak = series.expand((s) => s).fold(0.0, math.max);
    if (peak <= 0) return const EmptyState('Nothing to chart in this period.');
    const height = 140.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ChartLegend(names: names, colors: colors),
        Text(
          'Highest: ${money(peak)}. Tap a bar for its amount.',
          style: const TextStyle(color: earningsMuted, fontSize: 11),
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          reverse: true, // open on the most recent period
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < labels.length; i++)
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: Column(
                    children: [
                      SizedBox(
                        height: height,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            for (var s = 0; s < series.length; s++)
                              Tooltip(
                                triggerMode: TooltipTriggerMode.tap,
                                message:
                                    '${names[s]} ${labels[i]}: ${money(series[s][i])}',
                                child: Container(
                                  width: 14,
                                  margin: const EdgeInsets.only(right: 2),
                                  height: math.max(
                                    2,
                                    height * series[s][i] / peak,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colors[s],
                                    borderRadius: const BorderRadius.vertical(
                                      top: Radius.circular(4),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(labels[i], style: const TextStyle(fontSize: 10)),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class ChartLegend extends StatelessWidget {
  const ChartLegend({super.key, required this.names, required this.colors});
  final List<String> names;
  final List<Color> colors;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 14,
    children: [
      for (var i = 0; i < names.length; i++)
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 10, height: 10, color: colors[i]),
            const SizedBox(width: 4),
            Text(names[i], style: const TextStyle(fontSize: 12)),
          ],
        ),
    ],
  );
}

class TrendChart extends StatelessWidget {
  const TrendChart({super.key, required this.labels, required this.values});
  final List<String> labels;
  final List<double> values;

  @override
  Widget build(BuildContext context) {
    final peak = values.fold(0.0, math.max);
    if (peak <= 0) return const EmptyState('Nothing to chart in this period.');
    return Column(
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Text(
            'Highest: ${money(peak)}',
            style: const TextStyle(color: earningsMuted, fontSize: 11),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 130,
          width: double.infinity,
          child: CustomPaint(painter: _TrendPainter(values, peak)),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(labels.first, style: const TextStyle(fontSize: 10)),
            Text(labels.last, style: const TextStyle(fontSize: 10)),
          ],
        ),
      ],
    );
  }
}

class _TrendPainter extends CustomPainter {
  _TrendPainter(this.values, this.peak);
  final List<double> values;
  final double peak;

  @override
  void paint(Canvas canvas, Size size) {
    final points = [
      for (var i = 0; i < values.length; i++)
        Offset(
          values.length == 1
              ? size.width / 2
              : 4 + (size.width - 8) * i / (values.length - 1),
          size.height - 4 - (size.height - 8) * values[i] / peak,
        ),
    ];
    canvas.drawLine(
      Offset(0, size.height - 4),
      Offset(size.width, size.height - 4),
      Paint()..color = Colors.black12,
    );
    final line = Path()..moveTo(points.first.dx, points.first.dy);
    for (final point in points.skip(1)) {
      line.lineTo(point.dx, point.dy);
    }
    canvas.drawPath(
      line,
      Paint()
        ..color = earningsPrimary
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
    for (final point in points) {
      canvas.drawCircle(point, 3, Paint()..color = earningsPrimary);
    }
  }

  @override
  bool shouldRepaint(_TrendPainter old) =>
      old.values != values || old.peak != peak;
}

/// Search box, date range and optional drop-down filters.
class FilterBar extends StatelessWidget {
  const FilterBar({
    super.key,
    required this.range,
    required this.onRange,
    this.searchHint,
    this.onSearch,
    this.status,
    this.onStatus,
    this.statuses = const [],
    this.subject,
    this.onSubject,
    this.subjects = const {},
  });

  final DateTimeRange? range;
  final ValueChanged<DateTimeRange?> onRange;
  final String? searchHint;
  final ValueChanged<String>? onSearch;
  final String? status;
  final ValueChanged<String?>? onStatus;
  final List<String> statuses;
  final int? subject;
  final ValueChanged<int?>? onSubject;
  final Map<int, String> subjects;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
    child: Column(
      children: [
        if (onSearch != null)
          TextField(
            textInputAction: TextInputAction.search,
            onSubmitted: onSearch,
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              fillColor: Colors.white,
              hintText: searchHint,
              prefixIcon: const Icon(Icons.search),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              ActionChip(
                avatar: const Icon(Icons.date_range, size: 16),
                label: Text(
                  range == null
                      ? 'All dates'
                      : '${shortDate(apiDate(range!.start))} - ${shortDate(apiDate(range!.end))}',
                ),
                onPressed: () async {
                  final picked = await showDateRangePicker(
                    context: context,
                    firstDate: DateTime(2020),
                    lastDate: DateTime(DateTime.now().year + 2),
                    initialDateRange: range,
                  );
                  if (picked != null) onRange(picked);
                },
              ),
              if (range != null)
                IconButton(
                  tooltip: 'Clear dates',
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () => onRange(null),
                ),
              if (onStatus != null) ...[
                const SizedBox(width: 10),
                DropdownButton<String?>(
                  value: status,
                  underline: const SizedBox(),
                  items: [
                    const DropdownMenuItem(child: Text('All statuses')),
                    for (final s in statuses)
                      DropdownMenuItem(value: s, child: Text(s)),
                  ],
                  onChanged: onStatus,
                ),
              ],
              if (onSubject != null && subjects.isNotEmpty) ...[
                const SizedBox(width: 10),
                DropdownButton<int?>(
                  value: subject,
                  underline: const SizedBox(),
                  items: [
                    const DropdownMenuItem(child: Text('All subjects')),
                    for (final s in subjects.entries)
                      DropdownMenuItem(value: s.key, child: Text(s.value)),
                  ],
                  onChanged: onSubject,
                ),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

class Pager extends StatelessWidget {
  const Pager({
    super.key,
    required this.page,
    required this.total,
    required this.onPage,
    this.pageSize = 30,
  });

  final int page;
  final int total;
  final int pageSize;
  final ValueChanged<int> onPage;

  @override
  Widget build(BuildContext context) {
    final pages = (total / pageSize).ceil();
    if (pages <= 1) return const SizedBox.shrink();
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          tooltip: 'Previous page',
          onPressed: page > 1 ? () => onPage(page - 1) : null,
          icon: const Icon(Icons.chevron_left),
        ),
        Text('Page $page of $pages'),
        IconButton(
          tooltip: 'Next page',
          onPressed: page < pages ? () => onPage(page + 1) : null,
          icon: const Icon(Icons.chevron_right),
        ),
      ],
    );
  }
}

class DownloadButtons extends StatefulWidget {
  const DownloadButtons({
    super.key,
    required this.path,
    required this.filePrefix,
    this.query = const {},
  });

  final String path;
  final String filePrefix;
  final Map<String, Object?> query;

  @override
  State<DownloadButtons> createState() => _DownloadButtonsState();
}

class _DownloadButtonsState extends State<DownloadButtons> {
  String? _busy;

  Future<void> _download(String format) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = format);
    try {
      final saved = await EarningsService.downloadReport(
        widget.path,
        '${widget.filePrefix}-${apiDate(DateTime.now())}.$format',
        {...widget.query, 'format': format},
      );
      if (saved) {
        messenger.showSnackBar(const SnackBar(content: Text('Report saved.')));
      }
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            e is EarningsException ? e.message : 'Could not save the report.',
          ),
          backgroundColor: earningsDanger,
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (final (format, label, icon) in const [
        ('pdf', 'Download PDF', Icons.picture_as_pdf),
        ('xlsx', 'Download Excel', Icons.table_chart),
      ])
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: OutlinedButton.icon(
              onPressed: _busy == null ? () => _download(format) : null,
              icon: _busy == format
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(icon, size: 18),
              label: Text(label, style: const TextStyle(fontSize: 12)),
            ),
          ),
        ),
    ],
  );
}
