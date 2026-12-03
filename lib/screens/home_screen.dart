import 'package:material_ui/material_ui.dart';
import '../services/github_updater.dart';
import '../state/app_state.dart';
import '../widgets/liquid_glass.dart';
import 'characters_screen.dart';
import 'settings_screen.dart';
import 'world_info_screen.dart';

class HomeScreen extends StatefulWidget {
  final AppState appState;

  const HomeScreen({super.key, required this.appState});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tabIndex = 0;

  @override
  void initState() {
    super.initState();
    _scheduleAutoUpdateCheck();
  }

  Future<void> _scheduleAutoUpdateCheck() async {
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    if (!mounted) return;
    final s = widget.appState.settings;
    if (!s.autoCheckUpdate || s.githubRepo.trim().isEmpty) return;

    try {
      final info = await GithubUpdater.fetchLatestRelease(s.githubRepo);
      if (!mounted) return;
      final hasUpdate =
          GithubUpdater.isNewer(info.tagName, GithubUpdater.currentVersion);
      if (!hasUpdate) return;
      if (s.ignoredUpdateTag == info.tagName) return;

      await GithubUpdater.showUpdateDialog(
        context,
        info: info,
        hasUpdate: true,
        onIgnoreVersion: () {
          widget.appState.updateSettings(
            widget.appState.settings.copyWith(ignoredUpdateTag: info.tagName),
          );
        },
      );
    } catch (_) {
      // 启动静默检查失败时不打扰用户
    }
  }

  static const _tabs = [
    (icon: Icons.auto_stories_outlined, activeIcon: Icons.auto_stories_rounded, label: '角色'),
    (icon: Icons.menu_book_outlined, activeIcon: Icons.menu_book_rounded, label: '世界书'),
    (icon: Icons.tune_outlined, activeIcon: Icons.tune_rounded, label: '设置'),
  ];

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.appState,
      builder: (context, _) {
        final magic = widget.appState.magicTheme;
        final pages = [
          CharactersScreen(appState: widget.appState),
          WorldInfoScreen(appState: widget.appState),
          SettingsScreen(appState: widget.appState),
        ];

        return Scaffold(
          backgroundColor: Colors.transparent,
          extendBody: true,
          body: AnimatedSwitcher(
            duration: const Duration(milliseconds: 240),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            child: KeyedSubtree(
              key: ValueKey(_tabIndex),
              child: pages[_tabIndex],
            ),
          ),
          bottomNavigationBar: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: LiquidGlass(
                theme: magic,
                borderRadius: BorderRadius.circular(28),
                blur: 20,
                opacity: magic.isLight ? 0.36 : 0.14,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    for (var i = 0; i < _tabs.length; i++)
                      _buildNavItem(
                        index: i,
                        icon: _tabs[i].icon,
                        activeIcon: _tabs[i].activeIcon,
                        label: _tabs[i].label,
                        selected: _tabIndex == i,
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildNavItem({
    required int index,
    required IconData icon,
    required IconData activeIcon,
    required String label,
    required bool selected,
  }) {
    final magic = widget.appState.magicTheme;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _tabIndex = index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            color: selected
                ? magic.accentGold.withValues(alpha: magic.isLight ? 0.24 : 0.20)
                : Colors.transparent,
            border: selected
                ? Border.all(
                    color: magic.accentGold.withValues(alpha: 0.45),
                    width: 0.9,
                  )
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                selected ? activeIcon : icon,
                size: 20,
                color: selected ? magic.accentGold : magic.textSecondary,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? magic.textPrimary : magic.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
