import 'package:countdown_days/app/jelly_button.dart';
import 'package:countdown_days/app/liquid_glass.dart';
import 'package:countdown_days/features/pet/application/pet_controller.dart';
import 'package:countdown_days/features/pet/domain/pet_companion.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class PetCompanionSheet extends StatelessWidget {
  const PetCompanionSheet({required this.controller, super.key});

  final PetController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(24, 18, 24, 24),
      child: AnimatedBuilder(
        animation: controller,
        builder: (context, _) {
          final pet = controller.companion;
          return SingleChildScrollView(
            key: const ValueKey('pet-companion-sheet-scroll'),
            child: Column(
              key: const ValueKey('pet-companion-sheet'),
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Icon(Icons.pets_rounded, color: theme.colorScheme.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '电子宠物',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    JellyButton(
                      child: LiquidGlassCapsule(
                        child: TextButton.icon(
                          key: const ValueKey('rename-pet'),
                          style: _transparentButtonStyle(),
                          onPressed: controller.canWrite
                              ? () => _rename(context, pet.name)
                              : null,
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          label: const Text('改名'),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  controller.statusMessage,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                if (controller.loadError != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    key: const ValueKey('pet-storage-error'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.errorContainer.withValues(
                        alpha: 0.72,
                      ),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      controller.loadError!,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onErrorContainer,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                JellyButton(
                  borderRadius: BorderRadius.circular(999),
                  child: LiquidGlassSurface(
                    borderRadius: BorderRadius.circular(999),
                    elevation: 0.8,
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        key: const ValueKey('pet-face'),
                        customBorder: const CircleBorder(),
                        splashColor: Colors.transparent,
                        highlightColor: Colors.transparent,
                        onTap:
                            !controller.canWrite ||
                                !controller.canAfford(PetAction.play)
                            ? null
                            : () => _runCare(context, PetAction.play),
                        child: SizedBox.square(
                          dimension: 126,
                          child: Center(
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 260),
                              transitionBuilder: (child, animation) =>
                                  ScaleTransition(
                                    scale: CurvedAnimation(
                                      parent: animation,
                                      curve: Curves.elasticOut,
                                    ),
                                    child: child,
                                  ),
                              child: Text(
                                pet.energy < 30
                                    ? '😴'
                                    : pet.happiness < 35
                                    ? '🥺'
                                    : '🐣',
                                key: ValueKey(
                                  '${pet.energy}-${pet.happiness}-${pet.lastAction}',
                                ),
                                style: const TextStyle(fontSize: 70),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  pet.name,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  'Lv.${pet.level} · 成长值 ${pet.experience}/${pet.experienceForNextLevel}',
                ),
                const SizedBox(height: 4),
                Text(
                  '🪙 ${pet.coins} 积分',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: const Color(0xFFC58B00),
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 12),
                _PetMeter(
                  label: '心情',
                  value: pet.happiness,
                  icon: Icons.favorite_rounded,
                  color: Colors.pink,
                ),
                const SizedBox(height: 8),
                _PetMeter(
                  label: '精力',
                  value: pet.energy,
                  icon: Icons.bolt_rounded,
                  color: Colors.amber.shade800,
                ),
                const SizedBox(height: 18),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: PetAction.values
                      .map(
                        (action) => JellyButton(
                          child: LiquidGlassCapsule(
                            child: FilledButton.icon(
                              key: ValueKey('pet-action-${action.name}'),
                              style: _transparentButtonStyle(),
                              onPressed:
                                  !controller.canWrite ||
                                      !controller.canAfford(action)
                                  ? null
                                  : () => _runCare(context, action),
                              icon: Icon(switch (action) {
                                PetAction.feed => Icons.restaurant_rounded,
                                PetAction.play => Icons.toys_rounded,
                                PetAction.rest => Icons.bedtime_rounded,
                              }),
                              label: Text(
                                action.coinCost == 0
                                    ? '${action.label} · 免费'
                                    : '${action.label} · ${action.coinCost}积分',
                              ),
                            ),
                          ),
                        ),
                      )
                      .toList(growable: false),
                ),
                const SizedBox(height: 10),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    JellyButton(
                      child: LiquidGlassCapsule(
                        child: TextButton.icon(
                          key: const ValueKey('pet-check-in'),
                          onPressed:
                              !controller.canWrite || !controller.canCheckIn
                              ? null
                              : () => _checkIn(context),
                          icon: const Icon(
                            Icons.calendar_today_rounded,
                            size: 18,
                          ),
                          label: Text(
                            controller.canCheckIn ? '签到 +10' : '今日已签到',
                          ),
                        ),
                      ),
                    ),
                    JellyButton(
                      child: LiquidGlassCapsule(
                        child: TextButton.icon(
                          key: const ValueKey('pet-invite-friend'),
                          onPressed:
                              !controller.canWrite || !controller.canClaimInvite
                              ? null
                              : () => _invite(context),
                          icon: const Icon(
                            Icons.person_add_alt_1_rounded,
                            size: 18,
                          ),
                          label: Text(
                            controller.canClaimInvite ? '邀请 +30' : '邀请已达上限',
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _rename(BuildContext context, String currentName) async {
    final nameController = TextEditingController(text: currentName);
    final result = await showDialog<String>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        child: LiquidGlassSurface(
          borderRadius: BorderRadius.circular(30),
          elevation: 1.2,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '给宠物改名',
                  style: Theme.of(context).textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 18),
                LiquidGlassCapsule(
                  elevation: 0.35,
                  child: TextField(
                    key: const ValueKey('pet-name-input'),
                    controller: nameController,
                    autofocus: true,
                    maxLength: 16,
                    decoration: const InputDecoration(
                      hintText: '输入名字',
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: EdgeInsets.fromLTRB(18, 14, 18, 10),
                    ),
                    onSubmitted: Navigator.of(context).pop,
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    JellyButton(
                      child: LiquidGlassCapsule(
                        child: TextButton(
                          style: _transparentButtonStyle(),
                          onPressed: () => Navigator.of(context).pop(),
                          child: const Text('取消'),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    JellyButton(
                      child: LiquidGlassCapsule(
                        tintColor: Theme.of(context).colorScheme.primary,
                        child: FilledButton(
                          style: _transparentButtonStyle(),
                          onPressed: () =>
                              Navigator.of(context).pop(nameController.text),
                          child: const Text('保存'),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    nameController.dispose();
    if (result == null) {
      return;
    }
    try {
      await controller.rename(result);
    } on Object catch (error) {
      if (context.mounted) {
        _showError(context, error);
      }
    }
  }

  Future<void> _runCare(BuildContext context, PetAction action) async {
    try {
      await controller.careFor(action);
    } on Object catch (error) {
      if (context.mounted) {
        _showError(context, error);
      }
    }
  }

  Future<void> _checkIn(BuildContext context) async {
    try {
      final awarded = await controller.checkIn();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(awarded ? '签到成功，获得 10 积分。' : '今天已经签到过了。')),
        );
      }
    } on Object catch (error) {
      if (context.mounted) {
        _showError(context, error);
      }
    }
  }

  Future<void> _invite(BuildContext context) async {
    try {
      await Clipboard.setData(
        const ClipboardData(text: '来和我一起使用倒数日，陪电子宠物一起等待重要时刻。'),
      );
      final awarded = await controller.claimInviteReward();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(awarded ? '邀请文案已复制，获得 30 积分。' : '今天已经领取过邀请奖励。'),
          ),
        );
      }
    } on Object catch (error) {
      if (context.mounted) {
        _showError(context, error);
      }
    }
  }

  void _showError(BuildContext context, Object error) {
    final message = error is PetStorageUnavailableException
        ? controller.loadError ?? '宠物数据暂时无法保存，请稍后重试。'
        : '操作未保存，请稍后重试。';
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  static ButtonStyle _transparentButtonStyle() {
    return ButtonStyle(
      backgroundColor: const WidgetStatePropertyAll(Colors.transparent),
      shadowColor: const WidgetStatePropertyAll(Colors.transparent),
      surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
    );
  }
}

class _PetMeter extends StatelessWidget {
  const _PetMeter({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final int value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 6),
        SizedBox(width: 34, child: Text(label)),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: value / 100,
              minHeight: 9,
              color: color,
              backgroundColor: color.withValues(alpha: 0.16),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text('$value%'),
      ],
    );
  }
}
