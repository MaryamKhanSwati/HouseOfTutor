import 'package:flutter/material.dart';
import 'package:house_of_tutor/EarningsWidgets.dart';
import 'package:house_of_tutor/TutorPayment.dart';
import 'package:house_of_tutor/services/earnings_service.dart';

class TutorEarningsDashboard extends StatefulWidget {
  const TutorEarningsDashboard({super.key});

  @override
  State<TutorEarningsDashboard> createState() => _TutorEarningsDashboardState();
}

class _TutorEarningsDashboardState extends State<TutorEarningsDashboard> {
  Map<int, String> _subjects = {};

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 4,
    child: Scaffold(
      backgroundColor: earningsBackground,
      appBar: AppBar(
        backgroundColor: earningsPrimary,
        foregroundColor: Colors.white,
        title: const Text('My Earnings'),
        bottom: const TabBar(
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          indicatorColor: Colors.white,
          labelPadding: EdgeInsets.zero,
          tabs: [
            Tab(text: 'Overview'),
            Tab(text: 'Classes'),
            Tab(text: 'History'),
            Tab(text: 'Reports'),
          ],
        ),
      ),
      body: TabBarView(
        children: [
          _overview(),
          _LedgerTab(classes: true, subjects: _subjects),
          _LedgerTab(classes: false, subjects: _subjects),
          const _ReportsTab(),
        ],
      ),
    ),
  );

  Widget _overview() => AsyncView(
    load: () async {
      final data = await EarningsService.getJson('/api/Earnings/summary');
      if (mounted) {
        setState(() {
          _subjects = {
            for (final s in data['subjects'] as List? ?? const [])
              (s['courseId'] as num).toInt(): '${s['name']}',
          };
        });
      }
      return data;
    },
    builder: (context, d, reload) {
      final total = asDouble(d['totalEarnings']);
      final excess = asDouble(d['excessReceived']);
      final notBilled = asDouble(d['notYetBilled']);
      final processing = asDouble(d['processingPayments']);
      return [
        StatGrid([
          ('Total earnings', money(total), earningsPrimary),
          ('Received', money(d['receivedPayments']), earningsSuccess),
          ('Pending', money(d['pendingPayments']), earningsWarning),
          ('This month', money(d['thisMonthEarnings']), Colors.blue),
          ('Previous month', money(d['previousMonthEarnings']), Colors.indigo),
          ('Completed classes', '${d['completedClasses']}', Colors.teal),
          ('Average per class', money(d['averagePerClass']), Colors.purple),
        ]),
        const SizedBox(height: 10),
        if (total == 0 && asDouble(d['receivedPayments']) == 0)
          const EmptyState(
            'No earnings yet. They appear here when you mark a class as completed.',
          ),
        if (processing > 0)
          SectionCard(
            child: Text(
              '${money(processing)} of your pending amount has been submitted by students or parents and is waiting for you to verify it.',
            ),
          ),
        if (notBilled > 0)
          SectionCard(
            child: Text(
              '${money(notBilled)} is from classes in courses you have not finalised yet. The student can pay it after you finalise the course.',
            ),
          ),
        if (excess > 0)
          SectionCard(
            child: Text(
              'Received includes ${money(excess)} more than the completed classes on record.',
            ),
          ),
        const SectionCard(
          child: Text(
            'Students and parents pay you directly. No platform commission is deducted, so there is nothing to withdraw.',
            style: TextStyle(color: earningsMuted, fontSize: 12.5),
          ),
        ),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: earningsPrimary),
          onPressed: () async {
            await Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const TutorPayment()),
            );
            reload();
          },
          icon: const Icon(Icons.verified),
          label: const Text('Verify payments and manage bank account'),
        ),
      ];
    },
  );
}

/// "Classes" (earnings breakdown) and "History" (transactions) share filters.
class _LedgerTab extends StatefulWidget {
  const _LedgerTab({required this.classes, required this.subjects});

  final bool classes;
  final Map<int, String> subjects;

  @override
  State<_LedgerTab> createState() => _LedgerTabState();
}

class _LedgerTabState extends State<_LedgerTab>
    with AutomaticKeepAliveClientMixin {
  DateTimeRange? _range;
  String? _status;
  int? _subject;
  String _search = '';
  int _page = 1;

  @override
  bool get wantKeepAlive => true;

  void _filter(VoidCallback change) => setState(() {
    change();
    _page = 1;
  });

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final query = <String, Object?>{
      'from': _range == null ? null : apiDate(_range!.start),
      'to': _range == null ? null : apiDate(_range!.end),
      'status': _status,
      'courseId': _subject,
      'search': _search,
      'page': _page,
    };
    final path = widget.classes
        ? '/api/Earnings/breakdown'
        : '/api/Earnings/transactions';
    return Column(
      children: [
        FilterBar(
          range: _range,
          onRange: (v) => _filter(() => _range = v),
          searchHint: widget.classes
              ? 'Search student'
              : 'Search student or transaction ID',
          onSearch: (v) => _filter(() => _search = v.trim()),
          status: _status,
          statuses: widget.classes
              ? const ['Pending', 'Processing', 'Paid', 'Failed', 'Cancelled']
              : const ['Processing', 'Paid', 'Failed', 'Cancelled'],
          onStatus: (v) => _filter(() => _status = v),
          subject: _subject,
          subjects: widget.subjects,
          onSubject: (v) => _filter(() => _subject = v),
        ),
        Expanded(
          child: AsyncView(
            key: ValueKey('$path $query'),
            load: () => EarningsService.getJson(path, query),
            builder: (context, data, reload) {
              final items = data['items'] as List? ?? const [];
              final total = (data['totalCount'] as num?)?.toInt() ?? 0;
              return [
                if (items.isEmpty)
                  EmptyState(
                    widget.classes
                        ? 'No class earnings match these filters.'
                        : 'No transactions match these filters.',
                  ),
                if (items.isNotEmpty && widget.classes) ..._summary(data),
                for (final item in items)
                  if (widget.classes)
                    _classCard(item as Map)
                  else
                    TransactionCard(item as Map),
                Pager(
                  page: _page,
                  total: total,
                  onPage: (p) => setState(() => _page = p),
                ),
              ];
            },
          ),
        ),
      ],
    );
  }

  List<Widget> _summary(Map<String, dynamic> data) => [
    SectionCard(
      title: 'By subject',
      child: Column(
        children: [
          for (final s in data['bySubject'] as List? ?? const [])
            DetailRow(
              '${s['subject']}',
              '${money(s['amount'])}  (${s['classes']} ${s['classes'] == 1 ? 'class' : 'classes'})',
            ),
        ],
      ),
    ),
  ];

  Widget _classCard(Map item) {
    final minutes = (item['durationMinutes'] as num?)?.toInt() ?? 0;
    final paid = asDouble(item['paidAmount']);
    final amount = asDouble(item['amount']);
    return SectionCard(
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${item['subject']}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              StatusChip('${item['status']}'),
            ],
          ),
          const SizedBox(height: 8),
          DetailRow('Student', '${item['student']}'),
          DetailRow(
            item['requestId'] == null ? 'Billed on' : 'Class date',
            '${shortDate(item['classDate'])}  ${item['classTime'] ?? ''}',
          ),
          DetailRow(
            'Duration',
            item['requestId'] == null
                ? 'No class record'
                : minutes == 0
                ? 'Not readable'
                : '$minutes minutes',
          ),
          DetailRow('Amount earned', money(amount)),
          if (paid > 0 && paid < amount) DetailRow('Paid so far', money(paid)),
          if (item['paymentDate'] != null)
            DetailRow('Payment date', shortDate(item['paymentDate'])),
          if (item['isBilled'] == false)
            const DetailRow('Billing', 'Course not finalised yet'),
        ],
      ),
    );
  }
}

class _ReportsTab extends StatefulWidget {
  const _ReportsTab();

  @override
  State<_ReportsTab> createState() => _ReportsTabState();
}

class _ReportsTabState extends State<_ReportsTab>
    with AutomaticKeepAliveClientMixin {
  String _granularity = 'monthly';
  DateTimeRange? _range;

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final dates = <String, Object?>{
      'from': _range == null ? null : apiDate(_range!.start),
      'to': _range == null ? null : apiDate(_range!.end),
    };
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
          child: SegmentedButton<String>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 'daily', label: Text('Daily')),
              ButtonSegment(value: 'weekly', label: Text('Weekly')),
              ButtonSegment(value: 'monthly', label: Text('Monthly')),
              ButtonSegment(value: 'yearly', label: Text('Yearly')),
            ],
            selected: {_granularity},
            onSelectionChanged: (v) => setState(() => _granularity = v.first),
          ),
        ),
        FilterBar(
          range: _range,
          onRange: (v) => setState(() => _range = v),
        ),
        Expanded(
          child: AsyncView(
            key: ValueKey('$_granularity $dates'),
            load: () => EarningsService.getJson('/api/Earnings/report', {
              ...dates,
              'granularity': _granularity,
            }),
            builder: (context, data, reload) {
              final series = (data['series'] as List? ?? const []).cast<Map>();
              final totals = data['totals'] as Map? ?? const {};
              final labels = [
                for (final s in series) bucketLabel(s['start'], _granularity),
              ];
              List<double> values(String key) => [
                for (final s in series) asDouble(s[key]),
              ];
              final title =
                  '${_granularity[0].toUpperCase()}${_granularity.substring(1)}';
              return [
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    '${shortDate(data['from'])} to ${shortDate(data['to'])}',
                    style: const TextStyle(color: earningsMuted),
                  ),
                ),
                StatGrid([
                  ('Earned', money(totals['totalEarnings']), earningsPrimary),
                  ('Paid', money(totals['received']), earningsSuccess),
                  ('Pending', money(totals['pending']), earningsWarning),
                  ('Classes', '${totals['completedClasses'] ?? 0}', Colors.teal),
                ]),
                const SizedBox(height: 10),
                SectionCard(
                  title: '$title earnings',
                  child: BarChart(
                    labels: labels,
                    series: [values('earned')],
                    colors: const [earningsPrimary],
                    names: const ['Earned'],
                  ),
                ),
                SectionCard(
                  title: 'Received vs pending (by class date)',
                  child: BarChart(
                    labels: labels,
                    series: [values('paid'), values('pending')],
                    colors: const [earningsSuccess, earningsWarning],
                    names: const ['Received', 'Pending'],
                  ),
                ),
                SectionCard(
                  title: 'Earnings trend',
                  child: TrendChart(labels: labels, values: values('earned')),
                ),
                SectionCard(
                  title: 'Money received (by confirmation date)',
                  child: BarChart(
                    labels: labels,
                    series: [values('received')],
                    colors: const [Colors.blue],
                    names: const ['Confirmed'],
                  ),
                ),
                DownloadButtons(
                  path: '/api/Earnings/statement',
                  filePrefix: 'earnings',
                  query: dates,
                ),
                const Padding(
                  padding: EdgeInsets.all(8),
                  child: Text(
                    'The download covers the chosen dates, or all records when no dates are chosen.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: earningsMuted, fontSize: 12),
                  ),
                ),
              ];
            },
          ),
        ),
      ],
    );
  }
}
