import 'package:flutter/material.dart';
import 'package:house_of_tutor/EarningsWidgets.dart';
import 'package:house_of_tutor/services/earnings_service.dart';

class AdminPayments extends StatefulWidget {
  const AdminPayments({super.key});

  @override
  State<AdminPayments> createState() => _AdminPaymentsState();
}

class _AdminPaymentsState extends State<AdminPayments> {
  DateTimeRange? _range;
  String? _status;
  String _search = '';
  int _page = 1;
  int _version = 0;
  bool _canConfirm = false;

  Map<String, Object?> get _dates => {
    'from': _range == null ? null : apiDate(_range!.start),
    'to': _range == null ? null : apiDate(_range!.end),
  };

  void _filter(VoidCallback change) => setState(() {
    change();
    _page = 1;
  });

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 2,
    child: Scaffold(
      backgroundColor: earningsBackground,
      appBar: AppBar(
        backgroundColor: earningsPrimary,
        foregroundColor: Colors.white,
        title: const Text('Payment Management'),
        bottom: const TabBar(
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          indicatorColor: Colors.white,
          tabs: [
            Tab(text: 'Overview'),
            Tab(text: 'Transactions'),
          ],
        ),
      ),
      body: TabBarView(children: [_overview(), _transactions()]),
    ),
  );

  Widget _overview() => AsyncView(
    key: ValueKey('overview $_version'),
    load: () async {
      final data = await EarningsService.getJson('/api/AdminPayments/overview');
      if (mounted) {
        setState(() => _canConfirm = data['adminConfirmationEnabled'] == true);
      }
      return data;
    },
    builder: (context, d, reload) {
      final tutors = d['tutors'] as List? ?? const [];
      return [
        StatGrid([
          ('Tutor earnings', money(d['totalTutorEarnings']), earningsPrimary),
          ('Pending to tutors', money(d['pendingTutorPayments']), earningsWarning),
          (
            'Completed (${d['completedCount']})',
            money(d['completedAmount']),
            earningsSuccess,
          ),
          (
            'Awaiting check (${d['awaitingConfirmationCount']})',
            money(d['awaitingConfirmationAmount']),
            Colors.blue,
          ),
        ]),
        const SizedBox(height: 10),
        const SectionCard(
          child: Text(
            'The platform takes no commission, so platform revenue is Rs 0. Students and parents pay tutors directly.',
            style: TextStyle(color: earningsMuted, fontSize: 12.5),
          ),
        ),
        if (d['adminConfirmationEnabled'] != true)
          const SectionCard(
            child: Text(
              'Marking payments as completed is off until the Payment_Admin_Audit database migration is applied.',
              style: TextStyle(color: earningsDanger, fontSize: 12.5),
            ),
          ),
        const DownloadButtons(
          path: '/api/AdminPayments/report',
          filePrefix: 'platform-payments',
        ),
        const SizedBox(height: 10),
        if (tutors.isEmpty) const EmptyState('No tutor earnings yet.'),
        for (final t in tutors)
          SectionCard(
            title: '${t['name']}',
            child: Column(
              children: [
                DetailRow('Earnings', money(t['totalEarnings'])),
                DetailRow('Received', money(t['received'])),
                DetailRow('Pending', money(t['pending'])),
                DetailRow('Completed classes', '${t['completedClasses']}'),
              ],
            ),
          ),
      ];
    },
  );

  Widget _transactions() {
    final query = <String, Object?>{
      ..._dates,
      'status': _status,
      'search': _search,
      'page': _page,
    };
    return Column(
      children: [
        FilterBar(
          range: _range,
          onRange: (v) => _filter(() => _range = v),
          searchHint: 'Search tutor name or transaction ID',
          onSearch: (v) => _filter(() => _search = v.trim()),
          status: _status,
          statuses: const ['Processing', 'Paid', 'Failed', 'Cancelled'],
          onStatus: (v) => _filter(() => _status = v),
        ),
        Expanded(
          child: AsyncView(
            key: ValueKey('$query $_version'),
            load: () => EarningsService.getJson(
              '/api/AdminPayments/transactions',
              query,
            ),
            builder: (context, data, reload) {
              final items = data['items'] as List? ?? const [];
              return [
                if (items.isEmpty)
                  const EmptyState('No transactions match these filters.'),
                for (final item in items)
                  TransactionCard(
                    item as Map,
                    showTutor: true,
                    action: _canConfirm && item['status'] == 'Processing'
                        ? Align(
                            alignment: Alignment.centerRight,
                            child: TextButton.icon(
                              onPressed: () => _confirm(item),
                              icon: const Icon(Icons.check_circle_outline),
                              label: const Text('Mark as completed'),
                            ),
                          )
                        : null,
                  ),
                Pager(
                  page: _page,
                  total: (data['totalCount'] as num?)?.toInt() ?? 0,
                  onPage: (p) => setState(() => _page = p),
                ),
                if (items.isNotEmpty)
                  DownloadButtons(
                    path: '/api/AdminPayments/report',
                    filePrefix: 'platform-payments',
                    query: _dates,
                  ),
              ];
            },
          ),
        ),
      ],
    );
  }

  Future<void> _confirm(Map item) async {
    final messenger = ScaffoldMessenger.of(context);
    final input = await showDialog<(String, String)>(
      context: context,
      builder: (_) => _ConfirmDialog(item),
    );
    if (input == null) return;
    try {
      await EarningsService.confirmPayment(
        (item['paymentId'] as num).toInt(),
        input.$1,
        input.$2,
      );
      messenger.showSnackBar(
        const SnackBar(content: Text('Payment marked as completed.')),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('$e'), backgroundColor: earningsDanger),
      );
    }
    if (mounted) setState(() => _version++);
  }
}

class _ConfirmDialog extends StatefulWidget {
  const _ConfirmDialog(this.item);
  final Map item;

  @override
  State<_ConfirmDialog> createState() => _ConfirmDialogState();
}

class _ConfirmDialogState extends State<_ConfirmDialog> {
  final _reference = TextEditingController();
  final _note = TextEditingController();

  @override
  void dispose() {
    _reference.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Confirm payment'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Only continue if you have verified that ${money(widget.item['grossAmount'])} reached ${widget.item['tutor']}. This cannot be undone.',
          ),
          TextField(
            controller: _reference,
            maxLength: 100,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Bank / wallet confirmation reference',
            ),
          ),
          TextField(
            controller: _note,
            maxLength: 500,
            decoration: const InputDecoration(labelText: 'Note (optional)'),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _reference.text.trim().length < 4
            ? null
            : () => Navigator.pop(context, (
                _reference.text.trim(),
                _note.text.trim(),
              )),
        child: const Text('Confirm'),
      ),
    ],
  );
}
