/// Home. Balance and Send and Receive at the front, then the
/// sections in the order the signed feature config allows: banner,
/// feature cards, education, channels and activity preview. Balance
/// and actions can move but can never be hidden. Config can never
/// hide money and never touches a money screen.
library;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../core/app_controller.dart';
import '../core/money.dart';
import '../services/feature_host.dart';
import '../theme/ant_theme.dart';
import '../widgets/common.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.controller,
    required this.onSend,
    required this.onReceive,
    required this.onOpenTab,
    required this.onOpenScreen,
    required this.onNodeSetup,
  });

  final AppController controller;
  final VoidCallback onSend;
  final VoidCallback onReceive;
  final ValueChanged<int> onOpenTab;
  final ValueChanged<String> onOpenScreen;
  final VoidCallback onNodeSetup;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final sections = controller.features.homeSections;
        return RefreshIndicator(
          color: context.ant.text,
          backgroundColor: context.ant.card,
          onRefresh: () async {
            await controller.refreshPrice();
            await controller.refreshNode();
          },
          child: ListView(
            padding: const EdgeInsets.only(bottom: 120),
            children: [
              _topBar(context),
              for (final section in sections) _section(context, section),
            ],
          ),
        );
      },
    );
  }

  Widget _section(BuildContext context, String section) {
    switch (section) {
      case 'balance':
        return _balance(context);
      case 'actions':
        return _actions(context);
      case 'banner':
        return _banner(context);
      case 'features':
        return _featureCards(context);
      case 'education':
        return _educationCards(context);
      case 'channels':
        return _walletChannels(context);
      case 'activityPreview':
        return _recentActivity(context);
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _topBar(BuildContext context) {
    final colors = context.ant;
    final info = controller.nodeInfo;
    final network = info == null
        ? 'Mainnet'
        : info.isMainnet
            ? 'Mainnet'
            : 'Network';
    return Padding(
      padding: const EdgeInsets.fromLTRB(pagePad, 18, pagePad, 6),
      child: Row(
        children: [
          Text(
            controller.features.effectiveCopy.homeTitle,
            style: TextStyle(
              color: colors.text,
              fontSize: 30,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              controller.features.effectiveCopy.homeSubtitle,
              style: TextStyle(color: colors.quiet, fontSize: 16),
            ),
          ),
          QuietPill(label: network),
        ],
      ),
    );
  }

  Widget _balance(BuildContext context) {
    final colors = context.ant;
    final total = controller.totalSats;
    final price = controller.price;

    return Padding(
      padding: const EdgeInsets.fromLTRB(pagePad, 26, pagePad, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Total balance',
            style: TextStyle(
              color: colors.quiet,
              fontSize: 17,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          if (total == null && controller.nodeLoading)
            const SkeletonCard(height: 84)
          else if (total == null)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  controller.hasNode
                      ? 'Node not answering'
                      : 'Connect your node',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  controller.hasNode
                      ? controller.nodeError ??
                          'Your balance appears here once the node answers.'
                      : 'ANT on this phone works with your own ANT node. '
                          'Connect it to see your balance and move Bitcoin.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 16),
                PillButton(
                  label:
                      controller.hasNode ? 'Node connection' : 'Connect node',
                  onPressed: onNodeSetup,
                ),
              ],
            )
          else ...[
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                '${formatBtc(total)} BTC',
                style: Theme.of(context).textTheme.displayLarge,
              ),
            ),
            const SizedBox(height: 10),
            if (price != null && price.hasAny) ...[
              Text(
                [
                  if (price.usd != null) formatFiat(total, price.usd!, 'USD'),
                  if (price.ngn != null) formatFiat(total, price.ngn!, 'NGN'),
                ].join('  ·  '),
                style: TextStyle(color: colors.quiet, fontSize: 18),
              ),
              const SizedBox(height: 5),
              Text(
                _priceLine(price),
                style: TextStyle(color: colors.quiet, fontSize: 15.5),
              ),
            ] else
              Text(
                controller.priceLoading
                    ? 'Loading price'
                    : 'Price unavailable right now',
                style: TextStyle(color: colors.quiet, fontSize: 16),
              ),
          ],
        ],
      ),
    );
  }

  String _priceLine(dynamic price) {
    final parts = <String>[];
    if (price.usd != null) parts.add('BTC ${formatPrice(price.usd!, 'USD')}');
    if (price.change24hUsd != null) {
      final change = price.change24hUsd as double;
      final sign = change >= 0 ? '+' : '';
      parts.add('$sign${change.toStringAsFixed(1)}% today');
    }
    if (price.fromCache || price.isStale) {
      final at = price.fetchedAt as DateTime;
      final hh = at.hour.toString().padLeft(2, '0');
      final mm = at.minute.toString().padLeft(2, '0');
      parts.add('price from $hh:$mm');
    }
    return parts.join('  ·  ');
  }

  Widget _actions(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(pagePad, 26, pagePad, 0),
      child: Row(
        children: [
          Expanded(
            child: PillButton(
              label: 'Send',
              icon: CupertinoIcons.arrow_up_right,
              onPressed: onSend,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: PillButton(
              label: 'Receive',
              icon: CupertinoIcons.arrow_down_left,
              primary: false,
              onPressed: onReceive,
            ),
          ),
        ],
      ),
    );
  }

  Widget _walletChannels(BuildContext context) {
    final colors = context.ant;
    final info = controller.nodeInfo;
    return Padding(
      padding: const EdgeInsets.fromLTRB(pagePad, 18, pagePad, 0),
      child: AntCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: _miniBalance(
                    context,
                    'Bitcoin wallet',
                    controller.walletSats,
                  ),
                ),
                Expanded(
                  child: _miniBalance(
                    context,
                    'Channels',
                    controller.channelSats,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              info == null
                  ? 'Peers and sync appear once the node answers'
                  : '${info.numPeers} ${info.numPeers == 1 ? 'peer' : 'peers'} connected'
                      '  ·  ${info.syncedToChain ? 'Synced' : 'Syncing'}',
              style: TextStyle(color: colors.quiet, fontSize: 15.5),
            ),
          ],
        ),
      ),
    );
  }

  Widget _miniBalance(BuildContext context, String label, int? sats) {
    final colors = context.ant;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: colors.quiet,
            fontSize: 15.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            sats == null ? 'BTC' : '${formatBtc(sats)} BTC',
            style: TextStyle(
              color: colors.text,
              fontSize: 25,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
            ),
          ),
        ),
      ],
    );
  }

  Widget _banner(BuildContext context) {
    final banner = controller.features.banner;
    final cards = controller.features.bannerCards;
    if (!banner.visible && cards.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(pagePad, 18, pagePad, 0),
      child: Column(
        children: [
          if (banner.visible)
            AntCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    banner.title,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    banner.body,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
          for (final card in cards) ...[
            if (banner.visible || card != cards.first)
              const SizedBox(height: 14),
            _featureCard(context, card),
          ],
        ],
      ),
    );
  }

  Widget _featureCards(BuildContext context) =>
      _cardList(context, controller.features.cards);

  Widget _educationCards(BuildContext context) =>
      _cardList(context, controller.features.educationCards);

  Widget _cardList(BuildContext context, List<FeatureCard> cards) {
    if (cards.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(pagePad, 18, pagePad, 0),
      child: Column(
        children: [
          for (final card in cards) ...[
            if (card != cards.first) const SizedBox(height: 14),
            _featureCard(context, card),
          ],
        ],
      ),
    );
  }

  Widget _featureCard(BuildContext context, FeatureCard card) {
    final tappable = card.enabled && card.action != 'none';
    return AntCard(
      child: ListRow(
        icon: _cardIcon(card.icon),
        title: card.title,
        subtitle: card.body.isEmpty ? null : card.body,
        showChevron: tappable,
        onTap: tappable ? () => onOpenScreen(card.action) : null,
      ),
    );
  }

  IconData _cardIcon(String icon) {
    switch (icon) {
      case 'send':
        return CupertinoIcons.arrow_up_right;
      case 'receive':
        return CupertinoIcons.arrow_down_left;
      case 'activity':
        return CupertinoIcons.chart_bar;
      case 'addresses':
        return CupertinoIcons.creditcard;
      case 'channels':
        return CupertinoIcons.link;
      case 'advanced':
        return CupertinoIcons.slider_horizontal_3;
      case 'settings':
        return CupertinoIcons.gear;
      case 'backup':
        return CupertinoIcons.lock_shield;
      case 'watchtower':
        return CupertinoIcons.eye;
      case 'peers':
        return CupertinoIcons.person_2;
      case 'help':
        return CupertinoIcons.question_circle;
      case 'shield':
        return CupertinoIcons.shield;
      case 'bolt':
        return CupertinoIcons.bolt;
      case 'book':
        return CupertinoIcons.book;
      case 'bell':
        return CupertinoIcons.bell;
      default:
        return CupertinoIcons.star;
    }
  }

  Widget _recentActivity(BuildContext context) {
    final items = controller.activityItems.take(3).toList();
    return Padding(
      padding: const EdgeInsets.fromLTRB(pagePad, 28, pagePad, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Recent activity',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              GestureDetector(
                onTap: () => onOpenTab(1),
                child: Text(
                  'See all',
                  style: TextStyle(color: context.ant.quiet, fontSize: 15.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (controller.nodeLoading && items.isEmpty)
            const SkeletonCard(height: 150)
          else if (items.isEmpty)
            const EmptyState(
              icon: CupertinoIcons.chart_bar,
              title: 'No activity yet',
              body: 'Payments and Bitcoin transactions will appear here.',
            )
          else
            AntCard(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 8),
              child: Column(
                children: [
                  for (final item in items)
                    ListRow(
                      icon: item.amountSats >= 0
                          ? CupertinoIcons.arrow_down_left
                          : CupertinoIcons.arrow_up_right,
                      title: item.title,
                      subtitle: '${_when(item.time)}  ·  ${item.status}',
                      trailing: Text(
                        formatSignedBtc(item.amountSats),
                        style: TextStyle(
                          color: context.ant.text,
                          fontSize: 16.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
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
