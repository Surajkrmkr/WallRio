import 'dart:async';
import 'dart:math';
import 'dart:ui';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:wallrio/services/storage_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:wallrio/model/export.dart';
import 'package:wallrio/provider/export.dart';
import 'package:wallrio/services/export.dart';
import 'package:wallrio/ui/views/export.dart';
import 'package:wallrio/ui/widgets/export.dart';
import 'macos_featured_wallpaper.dart';
import 'macos_pro_page.dart';
import 'package:wallrio/ui/onboarding/screens/onboarding_screen4.dart'
    show SubscriptionTopAnimatedBanner;

enum MacOSNavTab { desktop4k, categories, favorites, settings }

class MacOSDesktopScaffold extends StatefulWidget {
  const MacOSDesktopScaffold({super.key});

  @override
  State<MacOSDesktopScaffold> createState() => _MacOSDesktopScaffoldState();
}

class _MacOSDesktopScaffoldState extends State<MacOSDesktopScaffold> {
  MacOSNavTab _currentTab = MacOSNavTab.desktop4k;
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  final FocusNode _keyboardFocusNode = FocusNode();
  final ScrollController _scrollController = ScrollController();

  String _searchQuery = '';
  String _selectedFilter = 'All';
  String? _selectedCategory;

  bool _isRotating = false;

  bool get _immersiveHome =>
      _currentTab == MacOSNavTab.desktop4k &&
      _selectedCategory == null &&
      _searchQuery.isEmpty &&
      _selectedFilter == 'All' &&
      MacOSFeaturedWallpaper.candidates(
        context.read<WallRio>().desktopWallList,
      ).isNotEmpty;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final wallRio = Provider.of<WallRio>(context, listen: false);
      if (wallRio.desktopWallList.isEmpty) {
        wallRio.fetchDesktopWallpapers();
      }
      if (UserProfile.plusMember) {
        Provider.of<FavouriteProvider>(
          context,
          listen: false,
        ).getFavouritesFromFirebase();
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    _keyboardFocusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _rotateDesktopWallpaper() async {
    final wallRio = Provider.of<WallRio>(context, listen: false);
    final pool = wallRio.desktopWallList;

    if (pool.isEmpty) {
      ToastWidget.showToast("Loading wallpapers…");
      return;
    }

    setState(() => _isRotating = true);
    final randomWall = pool[Random().nextInt(pool.length)];

    final action = Provider.of<WallActionProvider>(context, listen: false);
    try {
      await MacOSWallpaperPreviewDialog.runWallpaperAction(
        context,
        wall: randomWall,
        action: () => action.applyMacOsWallpaper(context, randomWall.url),
      );
    } finally {
      if (mounted) setState(() => _isRotating = false);
    }
  }

  void _handleGlobalShortcuts(KeyEvent event) {
    if (event is KeyDownEvent) {
      if (HardwareKeyboard.instance.isMetaPressed &&
          event.logicalKey == LogicalKeyboardKey.keyF &&
          _currentTab != MacOSNavTab.settings) {
        _searchFocusNode.requestFocus();
      }
      if (event.logicalKey == LogicalKeyboardKey.escape) {
        _clearSearch();
        _searchFocusNode.unfocus();
      }
    }
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() => _searchQuery = '');
  }

  List<Walls> _getFilteredWalls(List<Walls> input) {
    List<Walls> list = input;

    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.trim().toLowerCase();
      list = list.where((w) {
        return w.name.toLowerCase().contains(q) ||
            w.category.toLowerCase().contains(q) ||
            w.tags.any((t) => t.toLowerCase().contains(q));
      }).toList();
    }

    switch (_selectedFilter) {
      case 'Free':
        list = list.where((w) => !w.isPremium).toList();
        break;
      case 'Pro':
        list = list.where((w) => w.isPremium).toList();
        break;
      case 'AMOLED':
        list = list
            .where(
              (w) =>
                  w.category.toLowerCase().contains('dark') ||
                  w.category.toLowerCase().contains('amoled') ||
                  w.tags.any((t) => t.toLowerCase().contains('dark')),
            )
            .toList();
        break;
      case 'Minimal':
        list = list
            .where(
              (w) =>
                  w.category.toLowerCase().contains('minimal') ||
                  w.tags.any((t) => t.toLowerCase().contains('minimal')),
            )
            .toList();
        break;
      default:
        break;
    }

    return list;
  }

  // ─────────────────────────── BUILD ───────────────────────────

  @override
  Widget build(BuildContext context) {
    context.watch<SubscriptionProvider>();
    context.watch<WallRio>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = context.appColors.accent;

    return KeyboardListener(
      focusNode: _keyboardFocusNode,
      autofocus: true,
      onKeyEvent: _handleGlobalShortcuts,
      child: Scaffold(
        backgroundColor: isDark
            ? const Color(0xFF0D0F10)
            : const Color(0xFFF0F2F5),
        body: Stack(
          children: [
            // Main layout
            Row(
              children: [
                _buildLiquidSidebar(context, isDark, accent),

                // Main Canvas
                Expanded(
                  child: Stack(
                    children: [
                      Positioned.fill(
                        top: _immersiveHome
                            ? 0
                            : (_currentTab == MacOSNavTab.desktop4k ? 124 : 76),
                        child: _buildMainContent(context, isDark),
                      ),
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        child: _buildGlassToolbar(
                          context,
                          _immersiveHome || isDark,
                          accent,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ─────────────────── AMBIENT LIQUID BLOBS ───────────────────

  // ──────────────────── LIQUID GLASS SIDEBAR ──────────────────

  Widget _buildLiquidSidebar(BuildContext context, bool isDark, Color accent) {
    return ClipRRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 40, sigmaY: 40),
        child: Container(
          width: 240,
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF151718).withValues(alpha: 0.85)
                : Colors.white.withValues(alpha: 0.78),
            border: Border(
              right: BorderSide(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : Colors.black.withValues(alpha: 0.06),
                width: 1,
              ),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Space for macOS traffic lights
              const SizedBox(height: 52),

              // ── App Brand with WallRio Icon ──
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    // Actual WallRio icon with liquid glass effect
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.asset(
                          'assets/app_icon/icon_default.webp',
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "WallRio",
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                        ),
                        Container(
                          margin: const EdgeInsets.only(top: 2),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.transparent,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            "DESKTOP",
                            style: TextStyle(
                              fontSize: 8,
                              fontWeight: FontWeight.w900,
                              color: isDark ? Colors.white54 : Colors.black54,
                              letterSpacing: 0,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 28),

              // ── Sidebar Navigation ──
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  children: [
                    _liquidSectionLabel("BROWSE", isDark),
                    _liquidNavItem(
                      icon: Icons.auto_awesome_mosaic_rounded,
                      label: "Desktop Walls",
                      tab: MacOSNavTab.desktop4k,
                      isDark: isDark,
                      accent: accent,
                      badge: "4K",
                    ),
                    const SizedBox(height: 20),
                    _liquidSectionLabel("LIBRARY", isDark),
                    _liquidNavItem(
                      icon: Icons.grid_view_rounded,
                      label: "Categories",
                      tab: MacOSNavTab.categories,
                      isDark: isDark,
                      accent: accent,
                    ),
                    _liquidNavItem(
                      icon: Icons.favorite_rounded,
                      label: "Favorites",
                      tab: MacOSNavTab.favorites,
                      isDark: isDark,
                      accent: accent,
                    ),
                    const SizedBox(height: 20),
                    _liquidSectionLabel("SYSTEM", isDark),
                    _liquidNavItem(
                      icon: Icons.tune_rounded,
                      label: "Settings",
                      tab: MacOSNavTab.settings,
                      isDark: isDark,
                      accent: accent,
                    ),
                  ],
                ),
              ),

              // ── Sidebar Footer ──
              _buildSidebarFooter(isDark, accent),
            ],
          ),
        ),
      ),
    );
  }

  Widget _liquidSectionLabel(String title, bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(left: 12, bottom: 8, top: 4),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.5,
          color: isDark
              ? Colors.white.withValues(alpha: 0.25)
              : Colors.black.withValues(alpha: 0.3),
        ),
      ),
    );
  }

  Widget _liquidNavItem({
    required IconData icon,
    required String label,
    required MacOSNavTab tab,
    required bool isDark,
    required Color accent,
    String? badge,
  }) {
    final isSelected = _currentTab == tab;

    return _LiquidNavButton(
      icon: icon,
      label: label,
      isSelected: isSelected,
      isDark: isDark,
      accent: accent,
      badge: badge,
      onTap: () {
        setState(() {
          _currentTab = tab;
          _selectedCategory = null;
        });
      },
    );
  }

  Widget _buildSidebarFooter(bool isDark, Color accent) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 18),
      child: Column(
        children: [
          // Liquid divider
          Container(
            height: 1,
            margin: const EdgeInsets.only(bottom: 14),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Colors.transparent,
                  accent.withValues(alpha: 0.2),
                  Colors.transparent,
                ],
              ),
            ),
          ),

          // Shuffle button with liquid glass
          SizedBox(
            width: double.infinity,
            height: 40,
            child: OutlinedButton.icon(
              onPressed: _isRotating ? null : _rotateDesktopWallpaper,
              style: OutlinedButton.styleFrom(
                foregroundColor: isDark ? Colors.white70 : Colors.black87,
                textStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
                side: BorderSide(
                  color: (isDark ? Colors.white : Colors.black).withValues(
                    alpha: 0.14,
                  ),
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              icon: _isRotating
                  ? SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: accent,
                      ),
                    )
                  : const Icon(Icons.shuffle_rounded, size: 18),
              label: Text(
                _isRotating ? 'Setting wallpaper...' : 'Shuffle Wallpaper',
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Pro status
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  gradient: UserProfile.plusMember
                      ? const LinearGradient(
                          colors: [Color(0xFFFFB300), Color(0xFFFF8F00)],
                        )
                      : null,
                  color: UserProfile.plusMember
                      ? null
                      : (isDark
                            ? Colors.white10
                            : Colors.black.withValues(alpha: 0.06)),
                ),
                child: Icon(
                  UserProfile.plusMember
                      ? Icons.diamond_rounded
                      : Icons.person_rounded,
                  size: 14,
                  color: UserProfile.plusMember
                      ? Colors.white
                      : (isDark ? Colors.white54 : Colors.black45),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      UserProfile.plusMember ? "WallRio Pro" : "Free Edition",
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: isDark ? Colors.white70 : Colors.black87,
                      ),
                    ),
                    Text(
                      UserProfile.plusMember
                          ? "All walls unlocked"
                          : "Upgrade for premium",
                      style: TextStyle(
                        fontSize: 9,
                        color: isDark ? Colors.white30 : Colors.black38,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ─────────────────── GLASS TOOLBAR ──────────────────────────

  Widget _buildGlassToolbar(BuildContext context, bool isDark, Color accent) {
    return ClipRRect(
      child: BackdropFilter(
        enabled: !_immersiveHome,
        filter: ImageFilter.blur(
          sigmaX: _immersiveHome ? 0 : 30,
          sigmaY: _immersiveHome ? 0 : 30,
        ),
        child: Container(
          key: const ValueKey('macos-toolbar-surface'),
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
          decoration: BoxDecoration(
            color: _immersiveHome
                ? Colors.transparent
                : isDark
                ? const Color(0xFF151718).withValues(alpha: 0.34)
                : Colors.white.withValues(alpha: 0.76),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  // Back button if inside Collection/Category
                  if (_selectedCategory != null) ...[
                    MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        onTap: () => setState(() {
                          _selectedCategory = null;
                        }),
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(
                            Icons.arrow_back_rounded,
                            size: 18,
                            color: accent,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                  ],

                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _getTitle(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _getSubtitle(),
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark ? Colors.white38 : Colors.black45,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Search Bar – liquid glass style
                  if (_currentTab != MacOSNavTab.settings)
                    Container(
                      width: (MediaQuery.sizeOf(context).width * 0.23).clamp(
                        180.0,
                        320.0,
                      ),
                      height: 38,
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.06)
                            : Colors.black.withValues(alpha: 0.04),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.08)
                              : Colors.black.withValues(alpha: 0.08),
                        ),
                      ),
                      child: TextField(
                        controller: _searchController,
                        focusNode: _searchFocusNode,
                        textAlignVertical: TextAlignVertical.center,
                        onChanged: (val) => setState(() => _searchQuery = val),
                        style: TextStyle(
                          fontSize: 13,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                        decoration: InputDecoration(
                          isDense: true,
                          hintText: "Search wallpapers",
                          hintStyle: TextStyle(
                            fontSize: 12,
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.25)
                                : Colors.black.withValues(alpha: 0.3),
                          ),
                          prefixIcon: Icon(
                            Icons.search_rounded,
                            size: 18,
                            color: isDark ? Colors.white38 : Colors.black38,
                          ),
                          prefixIconConstraints: const BoxConstraints.tightFor(
                            width: 36,
                            height: 38,
                          ),
                          suffixIconConstraints: const BoxConstraints.tightFor(
                            width: 36,
                            height: 38,
                          ),
                          suffixIcon: _searchQuery.isNotEmpty
                              ? IconButton(
                                  tooltip: 'Clear search',
                                  onPressed: _clearSearch,
                                  icon: Icon(
                                    Icons.close_rounded,
                                    size: 15,
                                    color: isDark
                                        ? Colors.white38
                                        : Colors.black38,
                                  ),
                                )
                              : null,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    ),
                  const SizedBox(width: 14),

                  // Theme Toggle
                  Consumer<AppThemeManager>(
                    builder: (context, themeMgr, _) {
                      return _glassIconButton(
                        isDark: isDark,
                        icon: isDark
                            ? Icons.light_mode_rounded
                            : Icons.dark_mode_rounded,
                        tooltip: "Toggle Theme",
                        onTap: () {
                          themeMgr.setMode(
                            isDark ? AppThemeMode.light : AppThemeMode.dark,
                          );
                        },
                      );
                    },
                  ),
                  const SizedBox(width: 8),

                  // Refresh
                  _glassIconButton(
                    isDark: isDark,
                    icon: Icons.refresh_rounded,
                    tooltip: "Refresh",
                    onTap: () {
                      Provider.of<WallRio>(
                        context,
                        listen: false,
                      ).fetchDesktopWallpapers();
                    },
                  ),
                ],
              ),

              // Filter pills (only for Desktop 4K tab)
              if (_currentTab == MacOSNavTab.desktop4k) ...[
                const SizedBox(height: 14),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: ['All', 'Free', 'Pro', 'AMOLED', 'Minimal'].map((
                      filter,
                    ) {
                      final isSelected = _selectedFilter == filter;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: _LiquidFilterChip(
                          label: filter,
                          isSelected: isSelected,
                          isDark: isDark,
                          accent: accent,
                          onTap: () => setState(() => _selectedFilter = filter),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _glassIconButton({
    required bool isDark,
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onTap,
      style: IconButton.styleFrom(
        fixedSize: const Size(38, 38),
        backgroundColor: isDark
            ? Colors.white.withValues(alpha: 0.06)
            : Colors.black.withValues(alpha: 0.04),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      icon: Icon(
        icon,
        size: 18,
        color: isDark ? Colors.white70 : Colors.black54,
      ),
    );
  }

  // ──────────────── TITLES & SUBTITLES ────────────────────────

  String _getTitle() {
    if (_selectedCategory != null) return _selectedCategory!;

    switch (_currentTab) {
      case MacOSNavTab.desktop4k:
        return "Desktop Wallpapers";
      case MacOSNavTab.categories:
        return "Categories";
      case MacOSNavTab.favorites:
        return "Favorites";
      case MacOSNavTab.settings:
        return "Settings";
    }
  }

  String _getSubtitle() {
    final wallRio = Provider.of<WallRio>(context);
    if (_selectedCategory != null) {
      final walls = wallRio.categories?[_selectedCategory] ?? [];
      return "${walls.length} wallpapers in $_selectedCategory";
    }

    switch (_currentTab) {
      case MacOSNavTab.desktop4k:
        return "${wallRio.desktopWallList.length} wallpapers for your Mac";
      case MacOSNavTab.categories:
        return "${wallRio.categories?.length ?? 0} desktop categories";
      case MacOSNavTab.favorites:
        return "Your saved wallpapers";
      case MacOSNavTab.settings:
        return "Application preferences";
    }
  }

  // ──────────────── CONTENT SWITCHER ──────────────────────────

  Widget _buildMainContent(BuildContext context, bool isDark) {
    if (_selectedCategory != null) {
      final wallRio = Provider.of<WallRio>(context);
      final raw = wallRio.categories?[_selectedCategory] ?? [];
      final walls = raw.whereType<Walls>().toList();
      return _buildWallpaperGrid(context, walls, isLandscape: true);
    }

    switch (_currentTab) {
      case MacOSNavTab.desktop4k:
        return _buildDesktop4KView(context, isDark);
      case MacOSNavTab.categories:
        return _buildCategoriesView(context, isDark);
      case MacOSNavTab.favorites:
        return _buildFavoritesView(context, isDark);
      case MacOSNavTab.settings:
        return const SettingsPage();
    }
  }

  // ──────────────── DESKTOP 4K VIEW ──────────────────────────

  Widget _buildDesktop4KView(BuildContext context, bool isDark) {
    return Consumer<WallRio>(
      builder: (context, provider, _) {
        if (provider.isLoading && provider.desktopWallList.isEmpty) {
          return Column(
            children: [
              Expanded(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 48,
                        height: 48,
                        child: Image.asset(
                          'assets/app_icon/icon_default.webp',
                          fit: BoxFit.contain,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        "Loading wallpapers…",
                        style: TextStyle(
                          fontSize: 13,
                          color: isDark ? Colors.white38 : Colors.black38,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        }

        final walls = _getFilteredWalls(provider.desktopWallList);
        if (walls.isEmpty) {
          return Column(
            children: [
              Expanded(
                child: _buildEmptyState(
                  icon: Icons.desktop_windows_rounded,
                  title: "No wallpapers found",
                  subtitle: _searchQuery.isNotEmpty || _selectedFilter != 'All'
                      ? 'No matches for the current search and filters.'
                      : 'Wallpapers could not be loaded.',
                  actionLabel:
                      _searchQuery.isNotEmpty || _selectedFilter != 'All'
                      ? 'Clear Filters'
                      : 'Retry',
                  onAction: () {
                    if (_searchQuery.isNotEmpty || _selectedFilter != 'All') {
                      _searchController.clear();
                      setState(() {
                        _searchQuery = '';
                        _selectedFilter = 'All';
                      });
                    } else {
                      provider.fetchDesktopWallpapers();
                    }
                  },
                ),
              ),
            ],
          );
        }

        return _buildWallpaperGrid(
          context,
          walls,
          isLandscape: true,
          showFeatured: _searchQuery.isEmpty && _selectedFilter == 'All',
        );
      },
    );
  }

  // ──────────────── CATEGORIES VIEW ──────────────────────────

  Widget _buildCategoriesView(BuildContext context, bool isDark) {
    final accent = context.appColors.accent;
    return Consumer<WallRio>(
      builder: (context, provider, _) {
        final categories = provider.categories ?? {};
        if (categories.isEmpty) {
          return _buildEmptyState(
            icon: Icons.grid_view_rounded,
            title: "No categories available",
            subtitle: "Categories are loading…",
          );
        }

        final keys = categories.keys.toList();

        return LayoutBuilder(
          builder: (context, constraints) {
            final colCount = (constraints.maxWidth / 250).floor().clamp(2, 6);

            return GridView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.all(28),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: colCount,
                crossAxisSpacing: 18,
                mainAxisSpacing: 18,
                childAspectRatio: 1.5,
              ),
              itemCount: keys.length,
              itemBuilder: (context, index) {
                final categoryName = keys[index];
                final walls = categories[categoryName] ?? [];
                final sampleWall = walls.isNotEmpty ? walls.first : null;

                return _LiquidCategoryCard(
                  categoryName: categoryName,
                  wallCount: walls.length,
                  thumbnailUrl: sampleWall?.thumbnail ?? '',
                  isDark: isDark,
                  accent: accent,
                  onTap: () => setState(() => _selectedCategory = categoryName),
                );
              },
            );
          },
        );
      },
    );
  }

  // ──────────────── FAVORITES VIEW ───────────────────────────

  Widget _buildFavoritesView(BuildContext context, bool isDark) {
    return Consumer<FavouriteProvider>(
      builder: (context, favProvider, _) {
        final favList = favProvider.wallList;
        if (favList.isEmpty) {
          return _buildEmptyState(
            icon: Icons.favorite_border_rounded,
            title: "No favorites yet",
            subtitle: "Hover on wallpapers and tap the heart to save!",
          );
        }

        return _buildWallpaperGrid(context, favList, isLandscape: true);
      },
    );
  }

  // ──────────────── WALLPAPER GRID ───────────────────────────

  Widget _buildWallpaperGrid(
    BuildContext context,
    List<Walls> walls, {
    required bool isLandscape,
    bool showFeatured = false,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final aspectRatio = isLandscape ? 16 / 9 : 0.58;
        final featuredWalls = showFeatured
            ? MacOSFeaturedWallpaper.candidates(walls)
            : <Walls>[];

        return CustomScrollView(
          controller: _scrollController,
          slivers: [
            if (featuredWalls.isNotEmpty) ...[
              SliverToBoxAdapter(
                child: MacOSFeaturedWallpaper(
                  walls: featuredWalls,
                  topInset: 124,
                  backgroundColor:
                      Theme.of(context).brightness == Brightness.dark
                      ? const Color(0xFF0D0F10)
                      : const Color(0xFFF0F2F5),
                  onPreview: (index) => MacOSWallpaperPreviewDialog.show(
                    context,
                    wallList: featuredWalls,
                    initialIndex: index,
                  ),
                  onSetDesktop: (index) {
                    final wall = featuredWalls[index];
                    final action = context.read<WallActionProvider>();
                    MacOSWallpaperPreviewDialog.runWallpaperAction(
                      context,
                      wall: wall,
                      action: () =>
                          action.applyMacOsWallpaper(context, wall.url),
                    );
                  },
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(28, 8, 28, 0),
                sliver: SliverToBoxAdapter(
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Desktop Collection',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Text(
                        '${walls.length} wallpapers',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
            ],
            if (showFeatured && !UserProfile.plusMember)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(28, 20, 28, 0),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Stack(
                      children: [
                        SubscriptionTopAnimatedBanner(
                          allWalls: walls,
                          desktop: true,
                          height: 160,
                        ),
                        Positioned(
                          top: 12,
                          right: 12,
                          child: FilledButton.icon(
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (pageContext) => MacOSProPage(
                                  onClose: () =>
                                      Navigator.of(pageContext).pop(),
                                ),
                              ),
                            ),
                            icon: const Icon(Icons.diamond_outlined, size: 16),
                            label: const Text('Unlock Pro'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            SliverPadding(
              padding: const EdgeInsets.all(28),
              sliver: SliverGrid.builder(
                gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: isLandscape ? 320 : 240,
                  crossAxisSpacing: 18,
                  mainAxisSpacing: 18,
                  childAspectRatio: aspectRatio,
                ),
                itemCount: walls.length,
                itemBuilder: (context, index) {
                  final wall = walls[index];
                  return MacOSWallpaperCard(
                    wall: wall,
                    isLandscape: isLandscape,
                    onTap: () {
                      MacOSWallpaperPreviewDialog.show(
                        context,
                        wallList: walls,
                        initialIndex: index,
                      );
                    },
                    onSetDesktop: () {
                      final action = Provider.of<WallActionProvider>(
                        context,
                        listen: false,
                      );
                      MacOSWallpaperPreviewDialog.runWallpaperAction(
                        context,
                        wall: wall,
                        action: () =>
                            action.applyMacOsWallpaper(context, wall.url),
                      );
                    },
                    onDownload: () {
                      final action = Provider.of<WallActionProvider>(
                        context,
                        listen: false,
                      );
                      MacOSWallpaperPreviewDialog.runWallpaperAction(
                        context,
                        wall: wall,
                        action: () => action.saveMacOsWallpaper(
                          context,
                          wall.url,
                          "${wall.name}_${wall.id}",
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  // ──────────────── EMPTY STATE ──────────────────────────────

  Widget _buildEmptyState({
    required IconData icon,
    required String title,
    required String subtitle,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // WallRio icon in empty state
          Container(
            width: 64,
            height: 64,
            margin: const EdgeInsets.only(bottom: 20),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: context.appColors.accent.withValues(alpha: 0.15),
                  blurRadius: 20,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Image.asset(
                'assets/app_icon/icon_default.webp',
                fit: BoxFit.cover,
              ),
            ),
          ),
          Icon(
            icon,
            size: 40,
            color: isDark
                ? Colors.white.withValues(alpha: 0.15)
                : Colors.black.withValues(alpha: 0.15),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white70 : Colors.black87,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              color: isDark ? Colors.white38 : Colors.black45,
            ),
          ),
          if (onAction != null) ...[
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: onAction,
              icon: const Icon(Icons.refresh_rounded),
              label: Text(actionLabel ?? 'Retry'),
            ),
          ],
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════
// LIQUID SUB-WIDGETS
// ═══════════════════════════════════════════════════════════════

/// Sidebar navigation item with liquid hover/selection effects
class _LiquidNavButton extends StatefulWidget {
  final IconData icon;
  final String label;
  final bool isSelected;
  final bool isDark;
  final Color accent;
  final String? badge;
  final VoidCallback onTap;

  const _LiquidNavButton({
    required this.icon,
    required this.label,
    required this.isSelected,
    required this.isDark,
    required this.accent,
    required this.onTap,
    this.badge,
  });

  @override
  State<_LiquidNavButton> createState() => _LiquidNavButtonState();
}

class _LiquidNavButtonState extends State<_LiquidNavButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final active = widget.isSelected;
    final hoverOrActive = active || _hovered;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          margin: const EdgeInsets.only(bottom: 3),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: hoverOrActive
                ? (widget.isDark ? Colors.white : Colors.black).withValues(
                    alpha: active ? 0.08 : 0.04,
                  )
                : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              AnimatedScale(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutBack,
                scale: _hovered ? 1.12 : 1,
                child: SizedBox(
                  width: 28,
                  height: 28,
                  child: Icon(
                    widget.icon,
                    size: 16,
                    color: active
                        ? (widget.isDark ? Colors.white : Colors.black87)
                        : (_hovered
                              ? (widget.isDark ? Colors.white : Colors.black87)
                              : (widget.isDark
                                    ? Colors.white54
                                    : Colors.black54)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                    color: widget.isDark ? Colors.white : Colors.black87,
                    letterSpacing: 0,
                  ),
                ),
              ),
              if (widget.badge != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        widget.accent,
                        widget.accent.withValues(alpha: 0.7),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(6),
                    boxShadow: [
                      BoxShadow(
                        color: widget.accent.withValues(alpha: 0.3),
                        blurRadius: 6,
                      ),
                    ],
                  ),
                  child: Text(
                    widget.badge!,
                    style: const TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Liquid glass filter chip for toolbar
class _LiquidFilterChip extends StatefulWidget {
  final String label;
  final bool isSelected;
  final bool isDark;
  final Color accent;
  final VoidCallback onTap;

  const _LiquidFilterChip({
    required this.label,
    required this.isSelected,
    required this.isDark,
    required this.accent,
    required this.onTap,
  });

  @override
  State<_LiquidFilterChip> createState() => _LiquidFilterChipState();
}

class _LiquidFilterChipState extends State<_LiquidFilterChip> {
  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(widget.label),
      selected: widget.isSelected,
      onSelected: (_) => widget.onTap(),
      showCheckmark: false,
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      backgroundColor: Colors.transparent,
      selectedColor: widget.isDark ? Colors.white : const Color(0xFF202326),
      side: BorderSide(
        color: (widget.isDark ? Colors.white : Colors.black).withValues(
          alpha: widget.isSelected ? 0 : 0.12,
        ),
      ),
      labelStyle: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: widget.isSelected
            ? (widget.isDark ? Colors.black : Colors.white)
            : (widget.isDark ? Colors.white70 : Colors.black87),
      ),
    );
  }
}

/// Liquid Category Card with frosted label
class _LiquidCategoryCard extends StatefulWidget {
  final String categoryName;
  final int wallCount;
  final String thumbnailUrl;
  final bool isDark;
  final Color accent;
  final VoidCallback onTap;

  const _LiquidCategoryCard({
    required this.categoryName,
    required this.wallCount,
    required this.thumbnailUrl,
    required this.isDark,
    required this.accent,
    required this.onTap,
  });

  @override
  State<_LiquidCategoryCard> createState() => _LiquidCategoryCardState();
}

class _LiquidCategoryCardState extends State<_LiquidCategoryCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          transform: Matrix4.diagonal3Values(
            _hovered ? 1.03 : 1.0,
            _hovered ? 1.03 : 1.0,
            1.0,
          ),
          transformAlignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: _hovered
                  ? widget.accent.withValues(alpha: 0.5)
                  : (widget.isDark
                        ? Colors.white.withValues(alpha: 0.08)
                        : Colors.black.withValues(alpha: 0.06)),
              width: _hovered ? 1.5 : 1,
            ),
            boxShadow: [
              BoxShadow(
                color: _hovered
                    ? widget.accent.withValues(alpha: 0.2)
                    : Colors.black.withValues(
                        alpha: widget.isDark ? 0.25 : 0.05,
                      ),
                blurRadius: _hovered ? 16 : 6,
                offset: Offset(0, _hovered ? 6 : 2),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(17),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (widget.thumbnailUrl.isNotEmpty)
                  CachedNetworkImage(
                    cacheManager: WallCacheManager.instance,
                    imageUrl: widget.thumbnailUrl,
                    fit: BoxFit.cover,
                  ),
                // Liquid glass overlay
                Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Colors.black.withValues(alpha: 0.25),
                        Colors.black.withValues(alpha: 0.55),
                      ],
                    ),
                  ),
                ),
                // Centered frosted label
                Center(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.25),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.15),
                          ),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              widget.categoryName,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.2,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              "${widget.wallCount} wallpapers",
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.7),
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
