import 'package:flutter/material.dart';

import '../../config.dart';
import '../../models/models.dart';
import '../../services/api.dart';
import '../../services/queue_logic.dart';
import '../../widgets/common.dart';

/// Book an appointment: reason, day, then time. Pops with true when booked
/// and the patient chose to see their visits.
class BookingScreen extends StatefulWidget {
  const BookingScreen({super.key, required this.user, required this.clinic});

  final AppUser user;
  final DirectoryClinic clinic;

  @override
  State<BookingScreen> createState() => _BookingScreenState();
}

class _BookingScreenState extends State<BookingScreen> {
  static const int _daysAhead = 8;

  String? _reason;
  String? _date;
  String? _time;
  String? _error;
  bool _busy = false;
  bool _done = false;
  Stream<Set<String>>? _taken;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    for (var i = 0; i < _daysAhead; i++) {
      final d = ymd(addDays(now, i));
      if (bookableTimes(widget.clinic, d, now).isNotEmpty) {
        _setDay(d);
        break;
      }
    }
  }

  void _setDay(String date) {
    _date = date;
    _time = null;
    _error = null;
    _taken = Api.watchBookedTimes(widget.clinic.id, date);
  }

  Future<void> _confirm() async {
    final reason = _reason, date = _date, time = _time;
    if (reason == null) {
      setState(() => _error = 'Choose a reason for your visit.');
      return;
    }
    if (date == null || time == null) {
      setState(() => _error = 'Choose a day and a time.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await Api.bookAppointment(
        user: widget.user,
        clinic: widget.clinic,
        date: date,
        time: time,
        reason: reason,
      );
      if (mounted) setState(() => _done = true);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          if (e.message.contains('taken')) _time = null;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_done ? 'Booked' : 'Book appointment')),
      body: SafeArea(child: PageBody(child: _done ? _doneView(context) : _form(context))),
    );
  }

  Widget _form(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final c = widget.clinic;
    final now = DateTime.now();
    final date = _date;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: <Widget>[
        Text(c.name, style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
        Text('${c.street}, ${c.area}', style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
        const SizedBox(height: 24),
        Text('1. Reason for visit', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            for (final r in kVisitReasons)
              ChoiceChip(
                label: Text(r),
                selected: _reason == r,
                onSelected: _busy ? null : (on) => setState(() {
                      _reason = on ? r : null;
                      _error = null;
                    }),
              ),
          ],
        ),
        const SizedBox(height: 24),
        Text('2. Day', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        SizedBox(
          height: 84,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _daysAhead,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, i) {
              final day = addDays(now, i);
              final d = ymd(day);
              final hours = c.hoursOn(day);
              final open = bookableTimes(c, d, now).isNotEmpty;
              final top = i == 0 ? 'Today' : i == 1 ? 'Tmrw' : shortDow(day);
              final sub = hours == null ? 'Closed' : open ? 'Open' : 'No times';
              return _DayButton(
                top: top,
                middle: monthDay(day),
                bottom: sub,
                selected: date == d,
                enabled: open && !_busy,
                onTap: () => setState(() => _setDay(d)),
              );
            },
          ),
        ),
        const SizedBox(height: 24),
        Text(
          date == null ? '3. Time' : '3. Time, ${fmtDay(date, now)}',
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        if (date == null)
          Text('No times are open in the next $_daysAhead days.', style: TextStyle(color: scheme.onSurfaceVariant))
        else
          StreamBuilder<Set<String>>(
            stream: _taken,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Text('Could not load times. Check your connection.', style: TextStyle(color: scheme.error));
              }
              final taken = snapshot.data;
              if (taken == null) return const LinearProgressIndicator();
              final times = bookableTimes(c, date, DateTime.now());
              if (times.every(taken.contains)) {
                return Text('No times left on this day. Try another day.', style: TextStyle(color: scheme.onSurfaceVariant));
              }
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  for (final t in times)
                    ChoiceChip(
                      label: Text(fmtTime(t)),
                      selected: _time == t,
                      onSelected: taken.contains(t) || _busy
                          ? null
                          : (on) => setState(() {
                                _time = on ? t : null;
                                _error = null;
                              }),
                    ),
                ],
              );
            },
          ),
        if (_reason != null && date != null && _time != null) ...<Widget>[
          const SizedBox(height: 20),
          AppCard(
            child: Text(
              '${fmtDay(date, now)} at ${fmtTime(_time!)}\n${_reason!} at ${c.name}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
        if (_error != null) ...<Widget>[
          const SizedBox(height: 12),
          Text(_error!, style: TextStyle(color: scheme.error)),
        ],
        const SizedBox(height: 20),
        FilledButton(
          onPressed: _busy ? null : _confirm,
          child: Text(_busy ? 'Booking…' : 'Confirm booking'),
        ),
      ],
    );
  }

  Widget _doneView(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final now = DateTime.now();
    final c = widget.clinic;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
      children: <Widget>[
        Icon(Icons.check_circle, size: 72, color: scheme.primary),
        const SizedBox(height: 12),
        Text(
          'You\'re booked',
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 20),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                '${fmtDay(_date!, now)} at ${fmtTime(_time!)}',
                style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(c.name, style: const TextStyle(fontWeight: FontWeight.w600)),
              Text('${c.street}, ${c.area}. Phone ${c.phone}'),
              Text('Reason: ${_reason!}'),
            ],
          ),
        ),
        if (c.live) ...<Widget>[
          const SizedBox(height: 12),
          Text(
            'On the day, check in with the QR code at the front desk and wait wherever you like.',
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
        ],
        const SizedBox(height: 24),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('See my visits'),
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Back to clinics'),
        ),
      ],
    );
  }
}

class _DayButton extends StatelessWidget {
  const _DayButton({
    required this.top,
    required this.middle,
    required this.bottom,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final String top;
  final String middle;
  final String bottom;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = selected ? scheme.onPrimary : scheme.onSurface;
    return Opacity(
      opacity: enabled || selected ? 1 : 0.45,
      child: Material(
        color: selected ? scheme.primary : scheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: selected ? scheme.primary : scheme.outlineVariant),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? onTap : null,
          child: SizedBox(
            width: 78,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Text(top, style: TextStyle(fontSize: 12, color: fg)),
                Text(middle, style: TextStyle(fontWeight: FontWeight.w700, color: fg)),
                Text(bottom, style: TextStyle(fontSize: 12, color: fg)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
