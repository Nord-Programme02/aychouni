import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:screen_retriever/screen_retriever.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:window_manager/window_manager.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'theme/app_theme.dart';
import 'screens/home_screen.dart';
import 'screens/products_screen.dart';
import 'screens/debts_screen.dart';
import 'services/database_service.dart';
import 'services/audio_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize SQLite FFI for Windows
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  // Initialize date formatting for Arabic
  await initializeDateFormatting('ar', null);

  // Initialize window manager
  await windowManager.ensureInitialized();

  Size initialWindowSize = const Size(1280, 800);
  try {
    final display = await screenRetriever.getPrimaryDisplay();
    final maxW = (display.visibleSize?.width ?? display.size.width) - 40;
    final maxH = (display.visibleSize?.height ?? display.size.height) - 80;
    initialWindowSize = Size(
      initialWindowSize.width.clamp(1024.0, maxW >= 1024.0 ? maxW : 1024.0),
      initialWindowSize.height.clamp(600.0, maxH >= 600.0 ? maxH : 600.0),
    );
  } catch (_) {}

  WindowOptions windowOptions = WindowOptions(
    size: initialWindowSize,
    minimumSize: const Size(1024, 600),
    center: true,
    backgroundColor: Colors.transparent,
    titleBarStyle: TitleBarStyle.hidden,
    title: 'محل عيشوني',
  );

  windowManager.waitUntilReadyToShow(windowOptions, () async {
    await windowManager.show();
    await windowManager.focus();
  });

  // Pre-initialize database and ensure it connects
  try {
    await DatabaseService.instance.database;
  } catch (e) {
    debugPrint('Database pre-init notice: $e');
  }

  runApp(const AychouniApp());
}

class AychouniApp extends StatefulWidget {
  const AychouniApp({super.key});

  @override
  State<AychouniApp> createState() => _AychouniAppState();
}

class _AychouniAppState extends State<AychouniApp> {
  final ThemeProvider _themeProvider = ThemeProvider();

  ThemeProvider get themeProvider => _themeProvider;

  void toggleTheme() {
    setState(() {
      _themeProvider.toggleTheme();
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'محل عيشوني',
      debugShowCheckedModeBanner: false,
      theme: _themeProvider.currentTheme,
      locale: const Locale('ar'),
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [
        Locale('ar'),
        Locale('fr'),
        Locale('en'),
      ],
      builder: (context, child) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: child!,
        );
      },
      home: MainShell(themeProvider: _themeProvider, onToggleTheme: toggleTheme),
    );
  }
}

class MainShell extends StatefulWidget {
  final ThemeProvider themeProvider;
  final VoidCallback onToggleTheme;

  const MainShell({super.key, required this.themeProvider, required this.onToggleTheme});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _selectedIndex = 0;
  bool _isMaximized = false;
  Rect? _savedNormalBounds;
  int _urgentExpiryCount = 0;

  late final List<_NavItem> _navItems;

  bool get _isDark => widget.themeProvider.isDarkMode;

  @override
  void initState() {
    super.initState();
    _checkMaximizedState();
    _loadUrgentExpiryCount();
    _navItems = [
      _NavItem(
        icon: Icons.home_outlined,
        selectedIcon: Icons.home_rounded,
        label: 'الرئيسية',
        builder: () => HomeScreen(isDark: _isDark),
      ),
      _NavItem(
        icon: Icons.inventory_2_outlined,
        selectedIcon: Icons.inventory_2_rounded,
        label: 'المنتجات',
        builder: () => ProductsScreen(isDark: _isDark),
      ),
      _NavItem(
        icon: Icons.account_balance_wallet_outlined,
        selectedIcon: Icons.account_balance_wallet_rounded,
        label: 'الديون',
        builder: () => DebtsScreen(isDark: _isDark),
      ),
    ];
  }

  void _loadUrgentExpiryCount() async {
    try {
      final counts = await DatabaseService.instance.getExpirySummaryCounts();
      final urgent = (counts['expired'] ?? 0) + (counts['critical3'] ?? 0) + (counts['warning5'] ?? 0) + (counts['attention8'] ?? 0);
      if (mounted) setState(() => _urgentExpiryCount = urgent);
    } catch (_) {}
  }

  void _checkMaximizedState() async {
    final max = await windowManager.isMaximized();
    if (mounted) setState(() => _isMaximized = max);
  }

  Future<void> _toggleMaximize() async {
    if (Platform.isLinux) {
      if (_isMaximized) {
        if (await windowManager.isMaximized()) {
          await windowManager.unmaximize();
        }
        final restore = _savedNormalBounds ?? const Rect.fromLTWH(40, 40, 1280, 720);
        await windowManager.setBounds(restore);
        if (mounted) setState(() => _isMaximized = false);
      } else {
        _savedNormalBounds = await windowManager.getBounds();
        final display = await screenRetriever.getPrimaryDisplay();
        final pos = display.visiblePosition ?? Offset.zero;
        final visSize = display.visibleSize ?? display.size;
        // Keep space for the desktop bottom panel (e.g. XFCE intellihide panel + OSK)
        // so maximizing does not trigger fullscreen-layer behavior or hide the bottom bar.
        final bool panelHiddenInWorkArea = visSize.height >= display.size.height - 10;
        final double bottomMargin = panelHiddenInWorkArea ? 44.0 : 4.0;
        final double targetHeight = (visSize.height - bottomMargin).clamp(600.0, display.size.height);
        await windowManager.setBounds(
          Rect.fromLTWH(pos.dx, pos.dy, visSize.width, targetHeight),
        );
        if (mounted) setState(() => _isMaximized = true);
      }
      return;
    }

    if (await windowManager.isMaximized()) {
      await windowManager.unmaximize();
      if (mounted) setState(() => _isMaximized = false);
    } else {
      await windowManager.maximize();
      if (mounted) setState(() => _isMaximized = true);
    }
  }

  List<_NavItem> get _visibleNavItems => _navItems;

  @override
  void dispose() {
    AudioService.instance.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final visibleItems = _visibleNavItems;
    if (_selectedIndex >= visibleItems.length) {
      _selectedIndex = 0;
    }

    return Scaffold(
      backgroundColor: AppTheme.getPrimaryDark(_isDark),
      body: Column(
        children: [
          _buildTitleBar(),
          Expanded(
            child: Row(
              children: [
                _buildNavRail(visibleItems),
                Expanded(
                  child: KeyedSubtree(
                    key: ValueKey('screen_${visibleItems[_selectedIndex].label}_$_isDark'),
                    child: visibleItems[_selectedIndex].builder(),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTitleBar() {
    return GestureDetector(
      onPanStart: (_) => windowManager.startDragging(),
      onDoubleTap: _toggleMaximize,
      child: Container(
        height: 42,
        color: AppTheme.getPrimaryMid(_isDark),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          children: [
            // Prominent Window Caption Buttons (Close, Maximize, Minimize)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _WindowCaptionButton(
                  icon: Icons.close_rounded,
                  tooltip: 'إغلاق البرنامج',
                  isClose: true,
                  isDark: _isDark,
                  onPressed: () => windowManager.close(),
                ),
                const SizedBox(width: 4),
                _WindowCaptionButton(
                  icon: _isMaximized ? Icons.filter_none_rounded : Icons.crop_square_rounded,
                  tooltip: _isMaximized ? 'استعادة الحجم' : 'تكبير النافذة',
                  isDark: _isDark,
                  onPressed: _toggleMaximize,
                ),
                const SizedBox(width: 4),
                _WindowCaptionButton(
                  icon: Icons.remove_rounded,
                  tooltip: 'تصغير النافذة',
                  isDark: _isDark,
                  onPressed: () => windowManager.minimize(),
                ),
              ],
            ),
            const SizedBox(width: 16),
            const Spacer(),
            // Title & Store Brand
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(5),
                  child: Image.asset(
                    'assets/app_icon.png',
                    width: 22,
                    height: 22,
                    errorBuilder: (context, error, stackTrace) => Icon(
                      Icons.storefront,
                      size: 18,
                      color: _isDark ? AppTheme.accentGreen : const Color(0xFF00C853),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  'محل عيشوني - نظام إدارة المبيعات والمخزن والديون',
                  style: GoogleFonts.cairo(
                    color: AppTheme.getTextPrimary(_isDark),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const Spacer(),
            // Settings button - opens settings dialog
            IconButton(
              icon: Icon(Icons.settings_outlined, color: AppTheme.getTextSecondary(_isDark), size: 20),
              tooltip: 'الإعدادات',
              onPressed: _showSettingsDialog,
            ),
          ],
        ),
      ),
    );
  }

  void _showSettingsDialog() {
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => Dialog(
          backgroundColor: AppTheme.getCardDark(_isDark),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          child: Container(
            width: 460,
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppTheme.accentBlue.withAlpha(20),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppTheme.accentBlue.withAlpha(50)),
                      ),
                      child: const Icon(Icons.settings_rounded, color: AppTheme.accentBlue, size: 26),
                    ),
                    const SizedBox(width: 14),
                    Text(
                      'إعدادات البرنامج',
                      style: GoogleFonts.cairo(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.getTextPrimary(_isDark),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                // Dark Mode Toggle
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: AppTheme.getPrimaryDark(_isDark),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppTheme.getTextMuted(_isDark).withAlpha(40)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: (_isDark ? AppTheme.accentGold : AppTheme.accentBlue).withAlpha(20),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          _isDark ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
                          color: _isDark ? AppTheme.accentGold : AppTheme.accentBlue,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'المظهر',
                              style: GoogleFonts.cairo(
                                color: AppTheme.getTextPrimary(_isDark),
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                            ),
                            Text(
                              _isDark ? 'الوضع الداكن مفعّل' : 'الوضع الفاتح مفعّل',
                              style: GoogleFonts.cairo(
                                color: AppTheme.getTextMuted(_isDark),
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Switch(
                        value: _isDark,
                        onChanged: (val) {
                          widget.onToggleTheme();
                          setDialogState(() {});
                        },
                        activeThumbColor: AppTheme.accentGold,
                        activeTrackColor: AppTheme.accentGold.withAlpha(60),
                        inactiveThumbColor: AppTheme.accentBlue,
                        inactiveTrackColor: AppTheme.accentBlue.withAlpha(60),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 24),

                // Close Button
                Align(
                  alignment: Alignment.centerLeft,
                  child: ElevatedButton.icon(
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.check_rounded),
                    label: Text('تم', style: GoogleFonts.cairo(fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNavRail(List<_NavItem> items) {
    final accentColor = _isDark ? AppTheme.accentGreen : const Color(0xFF00C853);

    return Container(
      width: 84,
      decoration: BoxDecoration(
        color: AppTheme.getPrimaryMid(_isDark),
        border: Border(
          left: BorderSide(color: AppTheme.getTextMuted(_isDark).withAlpha(25)),
        ),
      ),
      child: Column(
        children: [
          const SizedBox(height: 16),
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: accentColor.withAlpha(20),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: accentColor.withAlpha(50)),
            ),
            padding: const EdgeInsets.all(4),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset(
                'assets/app_icon.png',
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => Icon(Icons.point_of_sale_rounded, color: accentColor, size: 26),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Divider(color: AppTheme.getTextMuted(_isDark).withAlpha(30), indent: 14, endIndent: 14),
          const SizedBox(height: 8),
          ...items.asMap().entries.map((entry) {
            final index = entry.key;
            final item = entry.value;
            final isSelected = _selectedIndex == index;

            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
              child: Tooltip(
                message: item.label,
                child: InkWell(
                  onTap: () {
                    setState(() => _selectedIndex = index);
                    _loadUrgentExpiryCount();
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: isSelected ? accentColor.withAlpha(20) : Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                      border: isSelected
                          ? Border.all(color: accentColor.withAlpha(60), width: 1.5)
                          : null,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Stack(
                          clipBehavior: Clip.none,
                          alignment: Alignment.center,
                          children: [
                            Icon(
                              isSelected ? item.selectedIcon : item.icon,
                              color: isSelected ? accentColor : AppTheme.getTextMuted(_isDark),
                              size: 26,
                            ),
                            if (item.label == 'المنتجات' && _urgentExpiryCount > 0)
                              Positioned(
                                top: -4,
                                right: -8,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: AppTheme.accentRed,
                                    borderRadius: BorderRadius.circular(10),
                                    boxShadow: [
                                      BoxShadow(color: AppTheme.accentRed.withAlpha(120), blurRadius: 4),
                                    ],
                                  ),
                                  constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                                  child: Text(
                                    _urgentExpiryCount > 99 ? '99+' : '$_urgentExpiryCount',
                                    style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          item.label,
                          style: GoogleFonts.cairo(
                            color: isSelected ? accentColor : AppTheme.getTextMuted(_isDark),
                            fontSize: 11,
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),
          const Spacer(),
          // Audio Mute/Unmute & Status
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Tooltip(
              message: AudioService.instance.isEnabled ? 'الأذكار مفعلة (انقر للكتم)' : 'الأذكار مكتومة (انقر للتشغيل)',
              child: IconButton(
                icon: Icon(
                  AudioService.instance.isEnabled
                      ? Icons.volume_up_rounded
                      : Icons.volume_off_rounded,
                  color: AudioService.instance.isEnabled
                      ? AppTheme.accentGold
                      : AppTheme.getTextMuted(_isDark),
                  size: 24,
                ),
                onPressed: () {
                  setState(() {
                    AudioService.instance.toggle();
                  });
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NavItem {
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final Widget Function() builder;

  _NavItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.builder,
  });
}

class _WindowCaptionButton extends StatefulWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final bool isClose;
  final bool isDark;

  const _WindowCaptionButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.isClose = false,
    required this.isDark,
  });

  @override
  State<_WindowCaptionButton> createState() => _WindowCaptionButtonState();
}

class _WindowCaptionButtonState extends State<_WindowCaptionButton> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    Color bg;
    Color iconColor;

    if (widget.isClose) {
      bg = _isHovered ? const Color(0xFFE81123) : Colors.red.withAlpha(30);
      iconColor = _isHovered ? Colors.white : Colors.redAccent;
    } else {
      bg = _isHovered
          ? (widget.isDark ? Colors.white.withAlpha(30) : Colors.black.withAlpha(15))
          : AppTheme.getCardDark(widget.isDark);
      iconColor = _isHovered
          ? (widget.isDark ? Colors.white : Colors.black87)
          : AppTheme.getTextSecondary(widget.isDark);
    }

    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _isHovered = true),
        onExit: (_) => setState(() => _isHovered = false),
        child: GestureDetector(
          onTap: widget.onPressed,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: 44,
            height: 32,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: widget.isClose
                    ? Colors.red.withAlpha(60)
                    : AppTheme.getTextMuted(widget.isDark).withAlpha(40),
                width: 1,
              ),
            ),
            child: Icon(
              widget.icon,
              size: 16,
              color: iconColor,
            ),
          ),
        ),
      ),
    );
  }
}
