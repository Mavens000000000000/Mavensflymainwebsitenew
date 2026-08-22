/// The calendar, drawn.
///
/// Month, week and day are the SAME grid over a different list of days,
/// so a difference between them is impossible by construction. The
/// events come from [calendarEvents] and nothing here derives one.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/models/booking_crm.dart';
import 'admin_booking_crm.dart' show tierColour;
import 'booking_calendar.dart';
import 'booking_detail.dart';
import 'widgets/admin_ui.dart';

class BookingCalendar extends ConsumerStatefulWidget {
  const BookingCalendar({super.key, required this.bookings});
  final List<ConfirmedBooking> bookings;

  @override
  ConsumerState<BookingCalendar> createState() => _BookingCalendarState();
}

class _BookingCalendarState extends ConsumerState<BookingCalendar> {
  CalendarSpan _span = CalendarSpan.month;
  DateTime _anchor = DateTime.now();
  final _kinds = <BookingEventKind>{};

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now().toUtc();
    final events =
        calendarEvents(widget.bookings, now, kinds: _kinds);
    final byDay = eventsByDay(events);
    final days = spanDays(_span, _anchor);
    final today = DateTime.now();
    final todayKey = DateTime(today.year, today.month, today.day);

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _header(events.length),
      const SizedBox(height: AppSpace.sm),
      _legend(),
      const SizedBox(height: AppSpace.sm),
      Expanded(
        child: _span == CalendarSpan.day
            ? _dayList(byDay[days.first] ?? const [], days.first)
            : _grid(days, byDay, todayKey),
      ),
    ]);
  }

  Widget _header(int count) {
    return Wrap(
      spacing: AppSpace.sm,
      runSpacing: AppSpace.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SegmentedButton<CalendarSpan>(
          segments: [
            for (final s in CalendarSpan.values)
              ButtonSegment(value: s, label: Text(s.label)),
          ],
          selected: {_span},
          showSelectedIcon: false,
          onSelectionChanged: (v) => setState(() => _span = v.first),
        ),
        IconButton(
          tooltip: 'Previous',
          icon: const Icon(Icons.chevron_left),
          onPressed: () =>
              setState(() => _anchor = shiftAnchor(_span, _anchor, -1)),
        ),
        Text(spanTitle(_span, _anchor), style: AppType.h3()),
        IconButton(
          tooltip: 'Next',
          icon: const Icon(Icons.chevron_right),
          onPressed: () =>
              setState(() => _anchor = shiftAnchor(_span, _anchor, 1)),
        ),
        TextButton(
          onPressed: () => setState(() => _anchor = DateTime.now()),
          child: const Text('Today'),
        ),
        Text('$count ${count == 1 ? "event" : "events"} loaded',
            style: AppType.bodySmall(color: AppColors.textTertiary)),
        const InfoHint(
            'One booking puts several events on the calendar — a '
            'departure, each check-in and check-out, every deadline and '
            'every task due date. Cancelled and on-hold bookings show '
            'nothing.'),
      ],
    );
  }

  Widget _legend() {
    return Wrap(spacing: AppSpace.sm, runSpacing: 6, children: [
      for (final k in BookingEventKind.values)
        FilterChip(
          selected: _kinds.contains(k),
          label: Text(k.label),
          avatar: CircleAvatar(
              backgroundColor: _kindColour(k), radius: 6),
          onSelected: (on) => setState(() {
            if (on) {
              _kinds.add(k);
            } else {
              _kinds.remove(k);
            }
          }),
        ),
      if (_kinds.isNotEmpty)
        TextButton(
          onPressed: () => setState(_kinds.clear),
          child: const Text('Show everything'),
        ),
    ]);
  }

  Widget _grid(List<DateTime> days,
      Map<DateTime, List<BookingEvent>> byDay, DateTime todayKey) {
    // Both the week and the month are seven columns; only the number
    // of rows differs. That is what makes them the same grid.
    const columns = 7;
    return LayoutBuilder(builder: (context, box) {
      final rows = (days.length / columns).ceil();
      final cellW = box.maxWidth / columns;
      // A week gets the full height; a month splits it across its rows,
      // never below a height that can show two events and a "+3".
      final cellH = (box.maxHeight - 26) / rows;
      return Column(children: [
        Row(children: [
          for (var i = 0; i < columns; i++)
            SizedBox(
              width: cellW,
              child: Text(kDayNames[i],
                  textAlign: TextAlign.center,
                  style: AppType.eyebrow(color: AppColors.textTertiary)),
            ),
        ]),
        const SizedBox(height: 4),
        Expanded(
          child: SingleChildScrollView(
            child: Column(children: [
              for (var r = 0; r < rows; r++)
                Row(children: [
                  for (var c = 0; c < columns; c++)
                    if (r * columns + c < days.length)
                      SizedBox(
                        width: cellW,
                        height: cellH.clamp(96, 320),
                        child: _cell(
                            days[r * columns + c],
                            byDay[days[r * columns + c]] ?? const [],
                            todayKey),
                      ),
                ]),
            ]),
          ),
        ),
      ]);
    });
  }

  Widget _cell(DateTime day, List<BookingEvent> events, DateTime todayKey) {
    final isToday = day == todayKey;
    final otherMonth = _span == CalendarSpan.month &&
        day.month != DateTime(_anchor.year, _anchor.month).month;
    return Container(
      margin: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: otherMonth ? AppColors.paper : Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(
            color: isToday ? AppColors.gold700 : AppColors.line,
            width: isToday ? 1.6 : 1),
      ),
      padding: const EdgeInsets.all(5),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${day.day}',
            style: AppType.bodySmall(
                    color: otherMonth
                        ? AppColors.textTertiary
                        : (isToday
                            ? AppColors.gold700
                            : AppColors.textSecondary))
                .copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 2),
        Expanded(
          child: events.isEmpty
              ? const SizedBox.shrink()
              : ListView.builder(
                  padding: EdgeInsets.zero,
                  itemCount: events.length,
                  itemBuilder: (context, i) => _chip(events[i]),
                ),
        ),
      ]),
    );
  }

  Widget _chip(BookingEvent e) {
    final colour = _eventColour(e);
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: InkWell(
        onTap: () => showBookingDetail(context, e.bookingNumber),
        child: Tooltip(
          message: '${e.title}\n'
              '${e.customerName} · ${e.bookingNumber}'
              '${e.detail.isEmpty ? '' : '\n${e.detail}'}',
          child: Container(
            width: double.infinity,
            padding:
                const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            decoration: BoxDecoration(
              color: colour.withValues(alpha: e.done ? .05 : .12),
              borderRadius: BorderRadius.circular(3),
              border: Border(left: BorderSide(color: colour, width: 2.4)),
            ),
            child: Text(
              '${e.customerName.isEmpty ? e.bookingNumber : e.customerName}'
              ' · ${e.title}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppType.bodySmall(
                      color: e.done
                          ? AppColors.textTertiary
                          : AppColors.textSecondary)
                  .copyWith(
                      fontSize: 10.5,
                      decoration:
                          e.done ? TextDecoration.lineThrough : null),
            ),
          ),
        ),
      ),
    );
  }

  Widget _dayList(List<BookingEvent> events, DateTime day) {
    if (events.isEmpty) {
      return const EmptyState(
        icon: Icons.event_available_outlined,
        title: 'Nothing on this day',
        message: 'No service starts, no deadline and no task falls here.',
      );
    }
    return ListView.separated(
      itemCount: events.length,
      separatorBuilder: (_, _) => const SizedBox(height: 6),
      itemBuilder: (context, i) {
        final e = events[i];
        final l = e.at.toLocal();
        return AdminPanel(
          child: ListTile(
            leading: Container(
              width: 4,
              height: 42,
              color: _eventColour(e),
            ),
            title: Text(e.title,
                style: AppType.h3().copyWith(
                    fontSize: 14,
                    decoration:
                        e.done ? TextDecoration.lineThrough : null)),
            subtitle: Text([
              '${l.hour.toString().padLeft(2, '0')}:'
                  '${l.minute.toString().padLeft(2, '0')} ${e.tzLabel}',
              if (e.customerName.isNotEmpty) e.customerName,
              e.bookingNumber,
              if (e.detail.isNotEmpty) e.detail,
            ].join(' · '), style: AppType.bodySmall()),
            trailing: StatusPill(e.kind.label, _kindColour(e.kind)),
            onTap: () => showBookingDetail(context, e.bookingNumber),
          ),
        );
      },
    );
  }
}

Color _kindColour(BookingEventKind k) => switch (k) {
      BookingEventKind.serviceStart => AppColors.ink500,
      BookingEventKind.serviceEnd => AppColors.textTertiary,
      BookingEventKind.deadline => AppColors.error,
      BookingEventKind.task => AppColors.gold700,
    };

/// Urgency wins over category: a deadline that has passed and a task
/// that is overdue must not look like the ones that have not.
Color _eventColour(BookingEvent e) =>
    e.tier == AlertTier.critical || e.tier == AlertTier.high
        ? tierColour(e.tier)
        : _kindColour(e.kind);
