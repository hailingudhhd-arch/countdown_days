import 'package:flutter/material.dart';

/// A lightweight, dismissible first-run explanation shown once per install.
///
/// It intentionally carries no form or permission request of its own: users
/// can skip immediately, and finishing it only records the local preference.
class FirstRunOnboarding extends StatefulWidget {
  const FirstRunOnboarding({required this.onCompleted, super.key});

  /// Called after the user finishes or skips the guide. The callback may be
  /// async; the overlay closes immediately and persistence is best effort.
  final Future<void> Function() onCompleted;

  @override
  State<FirstRunOnboarding> createState() => _FirstRunOnboardingState();
}

class _FirstRunOnboardingState extends State<FirstRunOnboarding> {
  static const _pages = <_OnboardingPageData>[
    _OnboardingPageData(
      icon: Icons.event_available_rounded,
      title: '重要日子，一眼记住',
      body: '倒数日会在首页清楚显示还剩多少天。你可以新建生日、纪念日、考试、旅行等事件，也可以切换为全天或精确到时分秒的时间。',
    ),
    _OnboardingPageData(
      icon: Icons.lock_rounded,
      title: '数据保存在你的设备上',
      body: '事件、封面和声音保存在系统应用数据目录，不需要账号，也不会自动上传云端。导入和完整备份只有在你主动操作时才会发生。',
    ),
    _OnboardingPageData(
      icon: Icons.tips_and_updates_rounded,
      title: '从一条倒数日开始',
      body: '首次启动会创建一条可删除的“新年”示例。Android 为了在到期时提醒你，会请求通知权限；所有系统动效都会尊重“减少动画”设置。',
    ),
  ];

  final PageController _pageController = PageController();
  int _page = 0;
  bool _finishing = false;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    if (_finishing) {
      return;
    }
    _finishing = true;
    try {
      await widget.onCompleted();
    } on Object {
      // A failed preference write must never trap the user in onboarding.
    }
  }

  void _next() {
    if (_page >= _pages.length - 1) {
      _finish();
      return;
    }
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (reduceMotion) {
      _pageController.jumpToPage(_page + 1);
      return;
    }
    _pageController.animateToPage(
      _page + 1,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final isLast = _page == _pages.length - 1;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: '倒数日首次启动引导',
      child: Material(
        key: const ValueKey('first-run-onboarding'),
        color: theme.colorScheme.surface,
        child: SafeArea(
          child: Column(
            children: <Widget>[
              Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: TextButton(
                    key: const ValueKey('onboarding-skip'),
                    onPressed: _finishing ? null : _finish,
                    child: const Text('跳过'),
                  ),
                ),
              ),
              Expanded(
                child: PageView.builder(
                  controller: _pageController,
                  physics: reduceMotion
                      ? const NeverScrollableScrollPhysics()
                      : const ClampingScrollPhysics(),
                  itemCount: _pages.length,
                  onPageChanged: (page) => setState(() => _page = page),
                  itemBuilder: (context, index) => _OnboardingPage(
                    key: ValueKey('onboarding-page-$index'),
                    data: _pages[index],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
                child: Column(
                  children: <Widget>[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        for (var index = 0; index < _pages.length; index++)
                          AnimatedContainer(
                            duration: reduceMotion
                                ? Duration.zero
                                : const Duration(milliseconds: 180),
                            margin: const EdgeInsets.symmetric(horizontal: 4),
                            width: index == _page ? 22 : 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: index == _page
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.outlineVariant,
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        key: const ValueKey('onboarding-next'),
                        onPressed: _finishing ? null : _next,
                        child: Text(isLast ? '开始使用' : '下一步'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OnboardingPageData {
  const _OnboardingPageData({
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;
}

class _OnboardingPage extends StatelessWidget {
  const _OnboardingPage({required this.data, super.key});

  final _OnboardingPageData data;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 12),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight - 24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                ExcludeSemantics(
                  child: Container(
                    width: 92,
                    height: 92,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      data.icon,
                      size: 44,
                      color: theme.colorScheme.onPrimaryContainer,
                    ),
                  ),
                ),
                const SizedBox(height: 28),
                Semantics(
                  header: true,
                  child: Text(
                    data.title,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  data.body,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge?.copyWith(height: 1.55),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
