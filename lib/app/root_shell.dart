import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import '../features/dynamics/dynamics_screen.dart';
import '../features/home/home_screen.dart';
import '../features/profile/profile_screen.dart';
import '../features/search/search_screen.dart';
import 'app_metrics.dart';
import 'app_motion.dart';

class RootShell extends StatefulWidget {
  const RootShell({super.key});

  @override
  State<RootShell> createState() => _RootShellState();
}

class _RootShellState extends State<RootShell> {
  int _selectedTab = 0;
  final ScrollController _homeScroll = ScrollController();
  final ScrollController _dynamicsScroll = ScrollController();
  final ScrollController _profileScroll = ScrollController();

  @override
  void dispose() {
    _homeScroll.dispose();
    _dynamicsScroll.dispose();
    _profileScroll.dispose();
    super.dispose();
  }

  ScrollController get _activeScroll {
    switch (_selectedTab) {
      case 1:
        return _dynamicsScroll;
      case 2:
        return _profileScroll;
      default:
        return _homeScroll;
    }
  }

  void _openSearch() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const SearchScreen(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = Theme.of(context).colorScheme.primary;
    return GlassScaffold(
      background: AppMetrics.buildBackground(context),
      backgroundColor:
          isDark ? const Color(0xFF000000) : const Color(0xFFF6F7FC),
      edgeFade: true,
      topEdgeFade: false,
      bottomBar: GlassTabBar.minimizable(
        selectedIndex: _selectedTab,
        onTabSelected: (index) {
          if (index == _selectedTab) return;
          HapticFeedback.selectionClick();
          setState(() => _selectedTab = index);
        },
        scrollController: _activeScroll,
        tabs: [
          GlassTab(
            label: '首页',
            icon: const Icon(CupertinoIcons.house),
            activeIcon: Icon(CupertinoIcons.house_fill, color: accent),
          ),
          GlassTab(
            label: '动态',
            icon: const Icon(CupertinoIcons.square_stack_3d_up),
            activeIcon:
                Icon(CupertinoIcons.square_stack_3d_up_fill, color: accent),
          ),
          GlassTab(
            label: '我的',
            icon: const Icon(CupertinoIcons.person),
            activeIcon: Icon(CupertinoIcons.person_fill, color: accent),
          ),
        ],
        trailingButton: GlassTabBarTrailingButton(
          icon: const Icon(CupertinoIcons.search),
          label: '搜索',
          onTap: _openSearch,
        ),
      ),
      body: IndexedStack(
        index: _selectedTab,
        children: [
          _TabTransitionPane(
            active: _selectedTab == 0,
            child: HomeScreen(scrollController: _homeScroll),
          ),
          _TabTransitionPane(
            active: _selectedTab == 1,
            child: DynamicsScreen(scrollController: _dynamicsScroll),
          ),
          _TabTransitionPane(
            active: _selectedTab == 2,
            child: ProfileScreen(scrollController: _profileScroll),
          ),
        ],
      ),
    );
  }
}

class _TabTransitionPane extends StatelessWidget {
  const _TabTransitionPane({required this.active, required this.child});

  final bool active;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: !active,
      child: AnimatedOpacity(
        opacity: active ? 1.0 : 0.0,
        duration: TerebiMotion.fast,
        curve: TerebiMotion.emphasized,
        child: AnimatedScale(
          scale: active ? 1.0 : 0.985,
          duration: TerebiMotion.normal,
          curve: TerebiMotion.smoothOut,
          child: child,
        ),
      ),
    );
  }
}
