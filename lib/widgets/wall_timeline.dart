import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../models/photo_history.dart';
import '../theme/app_colors.dart';

/// The set's history as a strip to scroll through: one tick per [events]
/// (each time a photo changed, oldest first), grouped under their half
/// year ("Jul–Dec 2026"), with previous/next buttons. Tapping a tick picks
/// it; the picked one is kept in view.
class WallTimeline extends StatefulWidget {
  const WallTimeline({
    super.key,
    required this.events,
    required this.selected,
    required this.onSelected,
  });

  final List<WallEvent> events;

  /// The index in [events] of the change shown.
  final int selected;
  final ValueChanged<int> onSelected;

  @override
  State<WallTimeline> createState() => _WallTimelineState();
}

class _WallTimelineState extends State<WallTimeline> {
  final _selectedKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _reveal(animate: false);
  }

  @override
  void didUpdateWidget(WallTimeline oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selected != widget.selected) _reveal(animate: true);
  }

  /// Scrolls the picked tick into the middle, once it's laid out.
  void _reveal({required bool animate}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _selectedKey.currentContext;
      if (target == null || !mounted) return;
      Scrollable.ensureVisible(
        target,
        alignment: 0.5,
        duration: animate ? const Duration(milliseconds: 200) : Duration.zero,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final events = widget.events;
    final selected = widget.selected;

    // Consecutive events of the same half year, by index.
    final semesters = <(DateTime, List<int>)>[];
    for (var i = 0; i < events.length; i++) {
      final semester = semesterOf(events[i].time);
      if (semesters.isEmpty || semesters.last.$1 != semester) semesters.add((semester, []));
      semesters.last.$2.add(i);
    }

    return Row(
      children: [
        IconButton(
          tooltip: MaterialLocalizations.of(context).previousPageTooltip,
          onPressed: selected > 0 ? () => widget.onSelected(selected - 1) : null,
          icon: const Icon(Icons.chevron_left),
        ),
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (semester, indices) in semesters)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    decoration: const BoxDecoration(
                      border: Border(left: BorderSide(color: AppColors.lilac)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(left: 4, bottom: 4),
                          child: Text(
                            l10n.semesterLabel(semester),
                            style: Theme.of(context).textTheme.labelMedium,
                          ),
                        ),
                        Row(
                          children: [
                            for (final i in indices)
                              _Tick(
                                key: i == selected ? _selectedKey : ValueKey('event-$i'),
                                label: l10n.shortDate(events[i].time),
                                selected: i == selected,
                                onTap: () => widget.onSelected(i),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        IconButton(
          tooltip: MaterialLocalizations.of(context).nextPageTooltip,
          onPressed: selected < events.length - 1 ? () => widget.onSelected(selected + 1) : null,
          icon: const Icon(Icons.chevron_right),
        ),
      ],
    );
  }
}

/// One change: a dot and its day.
class _Tick extends StatelessWidget {
  const _Tick({super.key, required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          constraints: const BoxConstraints(minWidth: 56, minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Room for the picked (larger) dot, so ticks don't shift.
              SizedBox(
                height: 14,
                child: Center(
                  child: Container(
                    width: selected ? 14 : 10,
                    height: selected ? 14 : 10,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: selected ? AppColors.amber : AppColors.navy,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      fontWeight: selected ? FontWeight.w700 : null,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
