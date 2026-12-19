import 'package:flutter/material.dart';
import 'package:glance_app/features/history/presentation/pages/history_page.dart';
import 'package:glance_app/features/home/presentation/pages/home_page.dart';
import 'package:glance_app/features/home/presentation/widgets/bottom_nav_bar.dart';
import 'package:glance_app/features/profile/presentation/pages/profile_page.dart';

class MainShellPage extends StatefulWidget {
  const MainShellPage({super.key});

  @override
  State<MainShellPage> createState() => _MainShellPageState();
}

class _MainShellPageState extends State<MainShellPage> {
  int _index = 0;

  static const _items = [
    GlassNavItem(icon: Icons.dashboard_outlined, selectedIcon: Icons.dashboard_rounded, label: 'Home'),
    GlassNavItem(icon: Icons.history_rounded, selectedIcon: Icons.history_rounded, label: 'History'),
    GlassNavItem(icon: Icons.person_outline, selectedIcon: Icons.person_rounded, label: 'Profile'),
  ];

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomePage(onSeeAll: () => setState(() => _index = 1)),
      const HistoryPage(),
      const ProfilePage(),
    ];
    return Scaffold(
      extendBody: true,
      body: IndexedStack(index: _index, children: pages),
      bottomNavigationBar: GlassNavBar(
        items: _items,
        selectedIndex: _index,
        onSelected: (i) => setState(() => _index = i),
      ),
    );
  }
}
