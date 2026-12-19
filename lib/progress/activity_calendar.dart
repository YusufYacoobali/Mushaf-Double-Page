import 'package:flutter/material.dart';

/// Dates are local calendar days stored at UTC midnight to avoid DST shifts.
/// The reader and audio both contribute a day, deduplicated by JourneyStore.
class ActivityCalendar extends StatelessWidget {
  const ActivityCalendar({
    super.key,
    required this.dates,
    required this.logged,
    required this.onSelect,
    required this.today,
    required this.month,
    required this.onMonthChanged,
  });

  final Set<DateTime> dates, logged;
  final ValueChanged<DateTime>? onSelect;
  final DateTime today;
  final DateTime month;
  final ValueChanged<DateTime> onMonthChanged;

  static const _gold = Color(0xffefd39e);
  static const _ink = Color(0xff143932);

  @override
  Widget build(BuildContext context) {
    final material = MaterialLocalizations.of(context);
    final days = DateUtils.getDaysInMonth(month.year, month.month);
    final start = material.firstDayOfWeekIndex;
    final offset = (month.weekday - start) % 7;
    final active = [
      for (int i = 1; i <= days; i++)
        if (dates.contains(DateTime.utc(month.year, month.month, i))) i,
    ];
    final count = active.length;
    final heading = material.formatMonthYear(month);
    final marked = logged
        .where((date) => DateUtils.isSameMonth(date, month))
        .length;
    final next = DateTime.utc(month.year, month.month + 1);
    final previous = DateTime.utc(month.year, month.month - 1);
    final smaller = MediaQuery.textScalerOf(context).scale(16) > 20;
    final compact = MediaQuery.sizeOf(context).height < 480;
    final todayInMonth = DateUtils.isSameMonth(today, month);
    final summary = count == 0
        ? (marked == 0
              ? 'No activity recorded'
              : 'No reader or listening activity')
        : '$count active ${count == 1 ? 'day' : 'days'}';
    final titles = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          heading,
          style: const TextStyle(
            fontSize: 23,
            letterSpacing: -.6,
            fontWeight: FontWeight.w600,
            color: Color(0xfffffbf2),
          ),
        ),
        const SizedBox(height: 5),
        Row(
          children: [
            const DecoratedBox(
              decoration: BoxDecoration(shape: BoxShape.circle, color: _gold),
              child: SizedBox.square(dimension: 9),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                summary,
                style: const TextStyle(
                  fontSize: 14,
                  color: _gold,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ],
    );
    final controls = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (icon, label, date, enabled) in [
          (
            Icons.chevron_left_rounded,
            'Previous month',
            previous,
            dates.any((date) => date.isBefore(month)) ||
                logged.any((date) => date.isBefore(month)),
          ),
          (
            Icons.chevron_right_rounded,
            'Next month',
            next,
            !next.isAfter(today),
          ),
        ])
          IconButton(
            style: IconButton.styleFrom(
              backgroundColor: Colors.white.withValues(alpha: .11),
              foregroundColor: Colors.white,
              disabledForegroundColor: Colors.white54,
              disabledBackgroundColor: Colors.white.withValues(alpha: .05),
              minimumSize: const Size.square(42),
            ),
            tooltip: label,
            onPressed: enabled ? () => onMonthChanged(date) : null,
            icon: Icon(icon),
          ),
      ],
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xff246153), _ink],
        ),
        border: Border.all(color: const Color(0x556b977a)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x3211372d),
            blurRadius: 16,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          15,
          compact ? 13 : 20,
          15,
          compact ? 13 : 18,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 5),
              child: smaller
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [titles, controls],
                    )
                  : Row(
                      children: [
                        Expanded(child: titles),
                        controls,
                      ],
                    ),
            ),
            SizedBox(height: compact ? 9 : 16),
            Semantics(
              liveRegion: true,
              label: active.isEmpty
                  ? '$heading. $summary.'
                  : '$heading. Active dates, ${active.join(', ')}.',
              container: true,
              child: Column(
                children: [
                  ExcludeSemantics(
                    child: Row(
                      children: [
                        for (int i = 0; i < 7; i++)
                          Expanded(
                            child: Text(
                              material.narrowWeekdays[(start + i) % 7],
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Color(0xffbed4ca),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  for (int day = 1 - offset; day <= days; day += 7)
                    Row(
                      children: [
                        for (int d = day; d < day + 7; d++)
                          Expanded(
                            child: d < 1 || d > days
                                ? const SizedBox.shrink()
                                : _date(
                                    context,
                                    d,
                                    active.contains(d),
                                    todayInMonth && d == today.day,
                                    todayInMonth && d > today.day,
                                    compact,
                                  ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
            if (!todayInMonth || marked > 0 || onSelect != null)
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (marked > 0 || onSelect != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(6, 10, 0, 4),
                      child: Text(
                        marked > 0
                            ? '●   Passages logged on $marked ${marked == 1 ? 'day' : 'days'}'
                            : 'Tap a date to log your reading',
                        style: const TextStyle(
                          fontSize: 13,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  if (!todayInMonth)
                    TextButton(
                      style: TextButton.styleFrom(foregroundColor: _gold),
                      onPressed: () =>
                          onMonthChanged(DateTime.utc(today.year, today.month)),
                      child: const Text('Today'),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _date(
    BuildContext context,
    int number,
    bool active,
    bool current,
    bool future,
    bool compact,
  ) {
    final size = compact ? 30.0 : 35.0;
    final date = DateTime.utc(month.year, month.month, number);
    final hasLog = logged.contains(date);
    final label = MaterialLocalizations.of(context).formatFullDate(date);
    final enabled = onSelect != null && !future;
    return Semantics(
      label: [
        label,
        if (current) 'Today',
        if (active) 'Active',
        if (hasLog) 'Passages logged',
      ].join(', '),
      button: enabled,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? () => onSelect!(date) : null,
        child: ExcludeSemantics(
          child: Center(
            child: Container(
              alignment: Alignment.center,
              margin: const EdgeInsets.symmetric(vertical: 3),
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: active ? _gold : (current ? _ink : null),
                boxShadow: current
                    ? const [BoxShadow(color: Colors.white, spreadRadius: 2)]
                    : null,
                border: current ? Border.all(color: _ink, width: 2) : null,
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Padding(
                    padding: EdgeInsets.only(bottom: hasLog ? 7 : 0),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '$number',
                        style: TextStyle(
                          fontSize: 14,
                          height: 1,
                          fontWeight: active
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: active
                              ? _ink
                              : future
                              ? const Color(0xff9bb6ac)
                              : Colors.white,
                        ),
                      ),
                    ),
                  ),
                  if (hasLog)
                    Positioned(
                      bottom: 0,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: active ? _ink : Colors.white,
                        ),
                        child: const SizedBox.square(dimension: 4),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
