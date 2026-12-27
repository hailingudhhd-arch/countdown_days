import 'package:countdown_days/app/jelly_button.dart';
import 'package:countdown_days/app/liquid_glass.dart';
import 'package:countdown_days/features/pet/application/pet_controller.dart';
import 'package:countdown_days/features/pet/domain/pet_companion.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// A real, interactive desktop pet surface.
///
/// It is hosted as a transparent route so it floats over the countdown page,
/// while the header drag handle keeps the position under the user's control.
/// No unlimited feeding loop is exposed: actions consume the companion's
/// persisted coins and rewards have explicit daily/total limits.
class PetDesktopOverlay extends StatefulWidget {
  const PetDesktopOverlay({
    required this.controller,
    required this.onClose,
    super.key,
  });

  final PetController controller;
  final VoidCallback onClose;

  @override
  State<PetDesktopOverlay> createState() => _PetDesktopOverlayState();
}

class _PetDesktopOverlayState extends State<PetDesktopOverlay> {
  static const _panelWidth = 310.0;
  static const _panelHeight = 438.0;
  Offset _position = const Offset(24, 76);

  void _move(DragUpdateDetails details, BoxConstraints constraints) {
    final maxX = (constraints.maxWidth - _panelWidth - 8).clamp(
      8.0,
      double.infinity,
    );
    final maxY = (constraints.maxHeight - _panelHeight - 8).clamp(
      8.0,
      double.infinity,
    );
    setState(() {
      _position = Offset(
        (_position.dx + details.delta.dx).clamp(8.0, maxX).toDouble(),
        (_position.dy + details.delta.dy).clamp(8.0, maxY).toDouble(),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final maxX = (constraints.maxWidth - _panelWidth - 8).clamp(
            8.0,
            double.infinity,
          );
          final maxY = (constraints.maxHeight - _panelHeight - 8).clamp(
            8.0,
            double.infinity,
          );
          final left = _position.dx.clamp(8.0, maxX).toDouble();
          final top = _position.dy.clamp(8.0, maxY).toDouble();
          return Stack(
            key: const ValueKey('pet-companion-sheet'),
            children: [
              Positioned(
                left: left,
                top: top,
                width: _panelWidth,
                child: _buildPanel(context, constraints),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildPanel(BuildContext context, BoxConstraints constraints) {
    final theme = Theme.of(context);
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final pet = widget.controller.companion;
        return LiquidGlassSurface(
          key: const ValueKey('pet-desktop-overlay'),
          borderRadius: BorderRadius.circular(30),
          elevation: 1.2,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                GestureDetector(
                  key: const ValueKey('pet-drag-handle'),
                  behavior: HitTestBehavior.opaque,
                  onPanUpdate: (details) => _move(details, constraints),
                  child: Row(
                    children: [
                      Icon(
                        Icons.pets_rounded,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '电子宠物',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      IconButton(
                        key: const ValueKey('close-pet-desktop'),
                        tooltip: '关闭电子宠物',
                        onPressed: widget.onClose,
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                _CoinPill(coins: pet.coins, level: pet.level),
                if (widget.controller.loadError != null) ...[
                  const SizedBox(height: 8),
                  Container(
                    key: const ValueKey('pet-storage-error-desktop'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.errorContainer.withValues(
                        alpha: 0.72,
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      widget.controller.loadError!,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onErrorContainer,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                JellyButton(
                  borderRadius: BorderRadius.circular(999),
                  child: LiquidGlassSurface(
                    borderRadius: BorderRadius.circular(999),
                    elevation: 0.7,
                    child: InkWell(
                      key: const ValueKey('pet-face'),
                      customBorder: const CircleBorder(),
                      onTap:
                          !widget.controller.canWrite ||
                              !widget.controller.canAfford(PetAction.play)
                          ? null
                          : () => _care(PetAction.play),
                      child: SizedBox.square(
                        dimension: 116,
                        child: Center(
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 260),
                            child: Text(
                              _petEmoji(pet),
                              key: ValueKey(
                                '${pet.energy}-${pet.happiness}-${pet.lastAction}',
                              ),
                              style: const TextStyle(fontSize: 68),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      pet.name,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    IconButton(
                      key: const ValueKey('rename-pet-desktop'),
                      tooltip: '改名',
                      onPressed: widget.controller.canWrite
                          ? () => _rename(context, pet.name)
                          : null,
                      icon: const Icon(Icons.edit_outlined, size: 17),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  widget.controller.statusMessage,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 9),
                _MiniMeter(
                  label: '心情',
                  value: pet.happiness,
                  color: Colors.pink,
                ),
                const SizedBox(height: 5),
                _MiniMeter(
                  label: '精力',
                  value: pet.energy,
                  color: Colors.amber.shade800,
                ),
                const SizedBox(height: 11),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _actionButton(PetAction.feed, pet),
                    _actionButton(PetAction.play, pet),
                    _actionButton(PetAction.rest, pet),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _rewardButton(
                        key: const ValueKey('pet-check-in'),
                        icon: Icons.calendar_today_rounded,
                        label: widget.controller.canCheckIn
                            ? '签到 +10'
                            : '今日已签到',
                        enabled:
                            widget.controller.canWrite &&
                            widget.controller.canCheckIn,
                        onPressed: _checkIn,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _rewardButton(
                        key: const ValueKey('pet-invite-friend'),
                        icon: Icons.person_add_alt_1_rounded,
                        label: widget.controller.canClaimInvite
                            ? '邀请 +30'
                            : '邀请已达上限',
                        enabled:
                            widget.controller.canWrite &&
                            widget.controller.canClaimInvite,
                        onPressed: _invite,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _actionButton(PetAction action, PetCompanion pet) {
    final enabled =
        widget.controller.canWrite && widget.controller.canAfford(action);
    final cost = action.coinCost == 0 ? '免费' : '${action.coinCost}积分';
    return JellyButton(
      child: LiquidGlassCapsule(
        child: TextButton.icon(
          key: ValueKey('pet-action-${action.name}'),
          onPressed: enabled ? () => _care(action) : null,
          icon: Icon(switch (action) {
            PetAction.feed => Icons.restaurant_rounded,
            PetAction.play => Icons.toys_rounded,
            PetAction.rest => Icons.bedtime_rounded,
          }, size: 16),
          label: Text('${action.label} · $cost'),
        ),
      ),
    );
  }

  Widget _rewardButton({
    required Key key,
    required IconData icon,
    required String label,
    required bool enabled,
    required VoidCallback onPressed,
  }) {
    return JellyButton(
      child: LiquidGlassCapsule(
        child: TextButton.icon(
          key: key,
          onPressed: enabled ? onPressed : null,
          icon: Icon(icon, size: 15),
          label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      ),
    );
  }

  Future<void> _care(PetAction action) async {
    try {
      await widget.controller.careFor(action);
    } on PetInsufficientCoinsException {
      _message('积分不足：请先签到、邀请好友或创建倒数日。');
    } on PetStorageUnavailableException {
      _message(widget.controller.loadError ?? '宠物数据暂时无法保存，请稍后重试。');
    } on Object {
      _message('宠物操作没有保存成功，请重试。');
    }
  }

  Future<void> _checkIn() async {
    try {
      final awarded = await widget.controller.checkIn();
      _message(awarded ? '签到成功，获得 10 积分。' : '今天已经签到过了。');
    } on Object catch (error) {
      _message(_errorMessage(error));
    }
  }

  Future<void> _invite() async {
    try {
      await Clipboard.setData(
        const ClipboardData(text: '来和我一起使用倒数日，陪电子宠物一起等待重要时刻。'),
      );
      final awarded = await widget.controller.claimInviteReward();
      _message(awarded ? '邀请文案已复制，获得 30 积分。' : '今天已经领取过邀请奖励。');
    } on Object catch (error) {
      _message(_errorMessage(error));
    }
  }

  Future<void> _rename(BuildContext context, String currentName) async {
    final input = TextEditingController(text: currentName);
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('给宠物改名'),
        content: TextField(
          key: const ValueKey('pet-name-input-desktop'),
          controller: input,
          autofocus: true,
          maxLength: 16,
          onSubmitted: Navigator.of(dialogContext).pop,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(input.text),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    input.dispose();
    if (result == null) {
      return;
    }
    try {
      await widget.controller.rename(result);
    } on Object catch (error) {
      _message(_errorMessage(error));
    }
  }

  String _errorMessage(Object error) {
    return error is PetStorageUnavailableException
        ? widget.controller.loadError ?? '宠物数据暂时无法保存，请稍后重试。'
        : '宠物操作没有保存成功，请重试。';
  }

  void _message(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  static String _petEmoji(PetCompanion pet) {
    if (pet.energy < 30) return '😴';
    if (pet.happiness < 35) return '🥺';
    return '🐣';
  }
}

class _CoinPill extends StatelessWidget {
  const _CoinPill({required this.coins, required this.level});

  final int coins;
  final int level;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(
          Icons.monetization_on_rounded,
          size: 18,
          color: Color(0xFFC58B00),
        ),
        const SizedBox(width: 5),
        Text(
          '$coins 积分  ·  Lv.$level',
          style: Theme.of(context).textTheme.labelLarge,
        ),
      ],
    );
  }
}

class _MiniMeter extends StatelessWidget {
  const _MiniMeter({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 34,
          child: Text(label, style: Theme.of(context).textTheme.labelSmall),
        ),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: value / 100,
              minHeight: 7,
              color: color,
              backgroundColor: color.withValues(alpha: 0.16),
            ),
          ),
        ),
        const SizedBox(width: 6),
        SizedBox(
          width: 30,
          child: Text(
            '$value%',
            textAlign: TextAlign.right,
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ),
      ],
    );
  }
}
