/// Activity. Payments and Bitcoin transactions from the node,
/// newest first, with simple filters when the feature is on.
library;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../core/app_controller.dart';
import '../core/money.dart';
import '../theme/ant_theme.dart';
import '../widgets/common.dart';

class ActivityScreen extends StatefulWidget {
  const ActivityScreen({super.key, required this.controller});

  final AppController controller;

  @override
  State<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends State<ActivityScreen> {
  String _filter = 'All';

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        var items = controller.activityItems;
        if (_filter == 'Received') {
          items = items.where((item) => item.amountSats >= 0).toList();
        } else if (_filter == 'Sent') {
          items = items.where((item) => item.amountSats < 0).toList();
        }
        return RefreshIndicator(
          color: context.ant.text,
          backgroundColor: context.ant.card,
          onRefresh: controller.refreshNode,
          child: ListView(
            padding: const EdgeInsets.only(bottom: 120),
            children: [
              const ScreenHeader(
                title: 'Activity',
                subtitle: 'Payments and Bitcoin transactions',
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(pagePad, 18, pagePad, 0),
                child: Row(
                  children: [
                    for (final filter in ['All', 'Received', 'Sent']) ...[
                      GestureDetector(
                        onTap: () => setState(() => _filter = filter),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 11,
                          ),
                          decoration: BoxDecoration(
                            color: _filter == filter
                                ? context.ant.primaryFill
                                : context.ant.secondaryFill,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            filter,
                            style: TextStyle(
                              color: _filter == filter
                                  ? context.ant.primaryText
                                  : context.ant.text,
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 18),
              if (controller.nodeLoading && items.isEmpty) ...[
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: pagePad),
                  child: SkeletonCard(height: 110),
                ),
                const SizedBox(height: 14),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: pagePad),
                  child: SkeletonCard(height: 110),
                ),
              ] else if (controller.nodeError != null && items.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: pagePad),
                  child: ErrorState(
                    message: controller.nodeError!,
                    onRetry: controller.refreshNode,
                  ),
                )
              else if (items.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: pagePad),
                  child: EmptyState(
                    icon: CupertinoIcons.chart_bar,
                    title: 'No activity yet',
                    body: 'Received and sent Bitcoin will appear here.',
                  ),
                )
              else
                for (final item in items)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(pagePad, 0, pagePad, 14),
                    child: AntCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 22,
                        vertical: 8,
                      ),
                      child: ListRow(
                        icon: item.isChannelEvent
                            ? CupertinoIcons.link
                            : item.amountSats >= 0
                                ? CupertinoIcons.arrow_down_left
                                : CupertinoIcons.arrow_up_right,
                        title: item.title,
                        subtitle: '${_when(item.time)}  ·  ${item.status}',
                        trailing: Text(
                          formatSignedBtc(item.amountSats, withUnit: true),
                          style: TextStyle(
                            color: context.ant.text,
                            fontSize: 16.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
            ],
          ),
        );
      },
    );
  }

  String _when(DateTime time) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(time.year, time.month, time.day);
    final hour = time.hour % 12 == 0 ? 12 : time.hour % 12;
    final minute = time.minute.toString().padLeft(2, '0');
    final suffix = time.hour >= 12 ? 'PM' : 'AM';
    final clock = '$hour:$minute $suffix';
    if (day == today) return 'Today, $clock';
    if (day == today.subtract(const Duration(days: 1))) {
      return 'Yesterday, $clock';
    }
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    if (today.difference(day).inDays < 7) {
      return '${days[time.weekday - 1]}, $clock';
    }
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[time.month - 1]} ${time.day}, $clock';
  }
}
