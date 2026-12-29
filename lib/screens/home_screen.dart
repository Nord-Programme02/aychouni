import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:google_fonts/google_fonts.dart';
import '../theme/app_theme.dart';
import '../services/database_service.dart';
import '../services/audio_service.dart';

class HomeScreen extends StatefulWidget {
  final bool isDark;
  const HomeScreen({super.key, required this.isDark});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with TickerProviderStateMixin {
  final DatabaseService _db = DatabaseService.instance;
  final AudioService _audio = AudioService.instance;

  // Hidden text controller for barcode scanner input
  final FocusNode _hiddenFocusNode = FocusNode();
  final TextEditingController _hiddenBarcodeController = TextEditingController();

  String _currentTime = '';
  String _currentDate = '';
  String _currentDhikr = '';
  int _productCount = 0;
  bool _isDbConnected = false;

  Timer? _clockTimer;
  Timer? _clearTimer;

  // Product display data
  Map<String, dynamic>? _currentProduct;
  bool _showProduct = false;
  String _lastScannedBarcode = '';

  // Buffer for barcode scanner raw key events
  String _barcodeBuffer = '';
  Timer? _barcodeBufferTimer;

  // Animation controllers
  late AnimationController _priceAnimController;
  late Animation<double> _priceScaleAnim;
  late AnimationController _dhikrAnimController;
  late Animation<double> _dhikrFadeAnim;
  late AnimationController _pulseController;
  late Animation<double> _pulseAnim;

  // Idle animation controllers
  late AnimationController _floatController1;
  late AnimationController _floatController2;
  late AnimationController _floatController3;
  late AnimationController _scanLineController;
  late Animation<double> _float1;
  late Animation<double> _float2;
  late Animation<double> _float3;
  late Animation<double> _scanLineAnim;

  bool get _isDark => widget.isDark;

  @override
  void initState() {
    super.initState();
    _initAnimations();
    _initIdleAnimations();
    _startClock();
    _startAdhkar();
    _updateTime();
    _checkDatabase();

    HardwareKeyboard.instance.addHandler(_handleGlobalKeyEvent);

    // Keep hidden focus for scanner
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _hiddenFocusNode.requestFocus();
    });
  }

  bool _handleGlobalKeyEvent(KeyEvent event) {
    if (event is KeyDownEvent) {
      if (event.logicalKey == LogicalKeyboardKey.escape) {
        if (_showProduct) {
          setState(() {
            _showProduct = false;
            _currentProduct = null;
          });
          _hiddenBarcodeController.clear();
          _barcodeBuffer = '';
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _hiddenFocusNode.requestFocus();
          });
          return true;
        }
      }

      // Accumulate barcode scanner characters
      if (event.logicalKey == LogicalKeyboardKey.enter) {
        // Enter key = end of barcode scan
        final text = _barcodeBuffer.trim();
        if (text.isNotEmpty) {
          _onBarcodeScanned(text);
          _barcodeBuffer = '';
          _barcodeBufferTimer?.cancel();
          return true;
        }
        // Also check hidden controller
        final ctrlText = _hiddenBarcodeController.text.trim();
        if (ctrlText.isNotEmpty) {
          _onBarcodeScanned(ctrlText);
          _hiddenBarcodeController.clear();
          return true;
        }
      } else if (event.character != null && event.character!.isNotEmpty && event.character!.trim().isNotEmpty) {
        // Barcode scanners type rapidly - collect chars
        if (!_hiddenFocusNode.hasFocus) {
          _barcodeBuffer += event.character!;
          _barcodeBufferTimer?.cancel();
          _barcodeBufferTimer = Timer(const Duration(milliseconds: 100), () {
            // If no Enter comes within 100ms, it was not a scanner
            // Keep buffer for potential manual entry
          });
          return true;
        }
      }
    }
    return false;
  }

  void _checkDatabase() async {
    final count = await _db.getProductCount();
    if (mounted) {
      setState(() {
        _productCount = count;
        _isDbConnected = count > 0;
      });
    }
  }

  void _initAnimations() {
    _priceAnimController = AnimationController(
      duration: const Duration(milliseconds: 500),
      vsync: this,
    );
    _priceScaleAnim = Tween<double>(begin: 0.88, end: 1.0).animate(
      CurvedAnimation(parent: _priceAnimController, curve: Curves.easeOutBack),
    );

    _dhikrAnimController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );
    _dhikrFadeAnim = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _dhikrAnimController, curve: Curves.easeInOut),
    );

    _pulseController = AnimationController(
      duration: const Duration(milliseconds: 1500),
      vsync: this,
    )..repeat(reverse: true);
    _pulseAnim = Tween<double>(begin: 0.85, end: 1.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
  }

  void _initIdleAnimations() {
    _floatController1 = AnimationController(
      duration: const Duration(seconds: 4),
      vsync: this,
    )..repeat(reverse: true);
    _float1 = Tween<double>(begin: -12, end: 12).animate(
      CurvedAnimation(parent: _floatController1, curve: Curves.easeInOut),
    );

    _floatController2 = AnimationController(
      duration: const Duration(seconds: 5),
      vsync: this,
    )..repeat(reverse: true);
    _float2 = Tween<double>(begin: -16, end: 10).animate(
      CurvedAnimation(parent: _floatController2, curve: Curves.easeInOut),
    );

    _floatController3 = AnimationController(
      duration: const Duration(seconds: 3),
      vsync: this,
    )..repeat(reverse: true);
    _float3 = Tween<double>(begin: -8, end: 14).animate(
      CurvedAnimation(parent: _floatController3, curve: Curves.easeInOut),
    );

    _scanLineController = AnimationController(
      duration: const Duration(seconds: 3),
      vsync: this,
    )..repeat();
    _scanLineAnim = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _scanLineController, curve: Curves.easeInOut),
    );
  }

  void _startClock() {
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _updateTime();
    });
  }

  void _updateTime() {
    final now = DateTime.now();
    if (mounted) {
      setState(() {
        _currentTime = DateFormat('HH:mm:ss').format(now);
        _currentDate = DateFormat('EEEE, dd MMMM yyyy', 'ar').format(now);
      });
    }
  }

  void _startAdhkar() {
    _currentDhikr = AudioService.adhkar[0]['display']!;
    _dhikrAnimController.forward();
    _audio.startPeriodicAdhkar(
      onDhikrChanged: (dhikr) {
        if (!mounted) return;
        _dhikrAnimController.reverse().then((_) {
          if (!mounted) return;
          setState(() => _currentDhikr = dhikr);
          _dhikrAnimController.forward();
        });
      },
    );
  }

  void _onBarcodeScanned(String barcode) async {
    final code = barcode.trim();
    if (code.isEmpty) return;

    _lastScannedBarcode = code;
    final product = await _db.getProductByBarcode(code);

    if (!mounted) return;
    setState(() {
      _currentProduct = product;
      _showProduct = true;
    });

    _priceAnimController.reset();
    _priceAnimController.forward();

    // Clear product display after 25 seconds
    _clearTimer?.cancel();
    _clearTimer = Timer(const Duration(seconds: 25), () {
      if (mounted) {
        setState(() {
          _showProduct = false;
          _currentProduct = null;
        });
      }
    });

    _hiddenBarcodeController.clear();
    _barcodeBuffer = '';
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _hiddenFocusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleGlobalKeyEvent);
    _clockTimer?.cancel();
    _clearTimer?.cancel();
    _barcodeBufferTimer?.cancel();
    _priceAnimController.dispose();
    _dhikrAnimController.dispose();
    _pulseController.dispose();
    _floatController1.dispose();
    _floatController2.dispose();
    _floatController3.dispose();
    _scanLineController.dispose();
    _hiddenFocusNode.dispose();
    _hiddenBarcodeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () {
          _hiddenFocusNode.requestFocus();
        },
        child: Stack(
          children: [
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: _isDark
                      ? [AppTheme.primaryDark, const Color(0xFF0A1628), AppTheme.primaryDark]
                      : [AppTheme.primaryLight, const Color(0xFFE8ECF1), AppTheme.primaryLight],
                ),
              ),
              child: Column(
                children: [
                  _buildHeader(),
                  Expanded(
                    child: _showProduct ? _buildProductDisplay() : _buildWaitingScreen(),
                  ),
                  _buildAdhkarBar(),
                ],
              ),
            ),
            // Hidden input for barcode scanner
            Positioned(
              left: -9999,
              top: -9999,
              child: SizedBox(
                width: 1,
                height: 1,
                child: TextField(
                  controller: _hiddenBarcodeController,
                  focusNode: _hiddenFocusNode,
                  autofocus: true,
                  onSubmitted: (value) {
                    _onBarcodeScanned(value);
                    _hiddenBarcodeController.clear();
                    _hiddenFocusNode.requestFocus();
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final accentColor = _isDark ? AppTheme.accentGreenLight : const Color(0xFF00C853);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      decoration: BoxDecoration(
        color: AppTheme.getPrimaryMid(_isDark).withAlpha(220),
        border: Border(
          bottom: BorderSide(color: accentColor.withAlpha(40)),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: accentColor.withAlpha(20),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: accentColor.withAlpha(60)),
                ),
                child: Icon(Icons.storefront_rounded, color: accentColor, size: 26),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'مَحَلّ عَيْشُونِي',
                    style: GoogleFonts.cairo(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: accentColor,
                      shadows: [
                        Shadow(color: accentColor.withAlpha(120), blurRadius: 10),
                      ],
                    ),
                  ),
                  Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: _isDbConnected ? AppTheme.accentGreen : AppTheme.accentRed,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _isDbConnected
                            ? 'قاعدة البيانات متصلة ($_productCount منتج)'
                            : 'جاري الاتصال بقاعدة البيانات...',
                        style: GoogleFonts.cairo(
                          fontSize: 12,
                          color: _isDbConnected ? AppTheme.accentGreen : AppTheme.accentOrange,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),

          // Date in Arabic
          Text(
            _currentDate,
            style: GoogleFonts.cairo(
              fontSize: 15,
              fontWeight: FontWeight.w500,
              color: AppTheme.getTextSecondary(_isDark),
            ),
          ),

          // Digital Clock
          AnimatedBuilder(
            animation: _pulseAnim,
            builder: (context, child) {
              return Transform.scale(
                scale: _pulseAnim.value,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppTheme.accentBlue.withAlpha(20),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppTheme.accentBlue.withAlpha(60)),
                  ),
                  child: Text(
                    _currentTime,
                    style: GoogleFonts.orbitron(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: _isDark ? AppTheme.accentCyan : AppTheme.accentBlue,
                      shadows: [
                        Shadow(color: (_isDark ? AppTheme.accentCyan : AppTheme.accentBlue).withAlpha(180), blurRadius: 12),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  // ============ WAITING / IDLE SCREEN WITH ANIMATIONS ============
  Widget _buildWaitingScreen() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Animated product icons floating around
            SizedBox(
              height: 260,
              width: 400,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // Floating product items
                  _buildFloatingItem(_float1, Icons.local_grocery_store_rounded,
                      _isDark ? AppTheme.accentGreen.withAlpha(60) : const Color(0xFF00C853).withAlpha(60),
                      -70, -40, 40),
                  _buildFloatingItem(_float2, Icons.shopping_bag_rounded,
                      _isDark ? AppTheme.accentBlue.withAlpha(50) : AppTheme.accentBlue.withAlpha(50),
                      80, -60, 36),
                  _buildFloatingItem(_float3, Icons.inventory_2_rounded,
                      _isDark ? AppTheme.accentOrange.withAlpha(50) : AppTheme.accentOrange.withAlpha(50),
                      -90, 50, 32),
                  _buildFloatingItem(_float1, Icons.local_offer_rounded,
                      _isDark ? AppTheme.accentCyan.withAlpha(50) : AppTheme.accentCyan.withAlpha(50),
                      100, 40, 28),
                  _buildFloatingItem(_float2, Icons.shopping_cart_rounded,
                      _isDark ? AppTheme.accentGold.withAlpha(50) : AppTheme.accentGold.withAlpha(50),
                      0, 80, 34),

                  // Main scanner icon with pulse
                  AnimatedBuilder(
                    animation: _pulseAnim,
                    builder: (context, child) {
                      return Opacity(
                        opacity: _pulseAnim.value,
                        child: Container(
                          padding: const EdgeInsets.all(30),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: (_isDark ? AppTheme.accentGreen : const Color(0xFF00C853)).withAlpha(15),
                            border: Border.all(
                              color: (_isDark ? AppTheme.accentGreen : const Color(0xFF00C853)).withAlpha(50),
                              width: 2,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: (_isDark ? AppTheme.accentGreen : const Color(0xFF00C853)).withAlpha(30),
                                blurRadius: 30,
                                spreadRadius: 2,
                              ),
                            ],
                          ),
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Icon(
                                Icons.qr_code_scanner_rounded,
                                size: 72,
                                color: _isDark ? AppTheme.accentGreenLight : const Color(0xFF00C853),
                              ),
                              // Animated scan line
                              AnimatedBuilder(
                                animation: _scanLineAnim,
                                builder: (context, _) {
                                  return Positioned(
                                    top: 10 + (_scanLineAnim.value * 52),
                                    child: Container(
                                      width: 50,
                                      height: 2,
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          colors: [
                                            Colors.transparent,
                                            (_isDark ? AppTheme.accentGreen : const Color(0xFF00C853)).withAlpha(200),
                                            Colors.transparent,
                                          ],
                                        ),
                                        borderRadius: BorderRadius.circular(1),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),
            Text(
              'في انتظار مسح الباركود...',
              style: GoogleFonts.cairo(
                fontSize: 28,
                color: AppTheme.getTextPrimary(_isDark),
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'قم بتمرير المنتج أمام قارئ الباركود لعرض السعر فوراً',
              style: GoogleFonts.cairo(
                fontSize: 16,
                color: AppTheme.getTextSecondary(_isDark),
              ),
            ),
            const SizedBox(height: 20),

            // Subtle status indicator
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              decoration: BoxDecoration(
                color: AppTheme.getCardDark(_isDark).withAlpha(180),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: (_isDark ? AppTheme.accentGreen : const Color(0xFF00C853)).withAlpha(40),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedBuilder(
                    animation: _pulseAnim,
                    builder: (context, _) {
                      return Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: AppTheme.accentGreen.withAlpha((_pulseAnim.value * 255).toInt()),
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: AppTheme.accentGreen.withAlpha((_pulseAnim.value * 100).toInt()),
                              blurRadius: 8,
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'الماسح الضوئي جاهز للاستقبال',
                    style: GoogleFonts.cairo(
                      fontSize: 13,
                      color: AppTheme.getTextMuted(_isDark),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFloatingItem(Animation<double> animation, IconData icon, Color color, double dx, double dy, double size) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) {
        return Transform.translate(
          offset: Offset(dx, dy + animation.value),
          child: Container(
            padding: EdgeInsets.all(size * 0.35),
            decoration: BoxDecoration(
              color: color.withAlpha(30),
              borderRadius: BorderRadius.circular(size * 0.4),
              border: Border.all(color: color.withAlpha(50)),
            ),
            child: Icon(icon, size: size, color: color),
          ),
        );
      },
    );
  }

  // ============ FULL-SCREEN STACKED VERTICAL PRICE DISPLAY ============
  Widget _buildProductDisplay() {
    if (_currentProduct == null) {
      return _buildProductNotFound();
    }

    final product = _currentProduct!;
    final unitPrice = (product['PRIXdeVENTE'] ?? 0).toString();
    final boxPrice = (product['PRIXdeGROS'] ?? 0).toString();
    final name = product['NOM']?.toString() ?? 'منتج غير معروف';
    final barcode = product['BARCODE']?.toString() ?? _lastScannedBarcode;
    final category = product['CLASSE']?.toString() ?? '';
    final qty = int.tryParse(product['QUANTITE']?.toString() ?? '0') ?? 0;

    return ScaleTransition(
      scale: _priceScaleAnim,
      child: Container(
        margin: const EdgeInsets.fromLTRB(24, 12, 24, 12),
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 20),
        decoration: BoxDecoration(
          color: AppTheme.getCardDark(_isDark),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: (_isDark ? AppTheme.accentGreen : const Color(0xFF00C853)), width: 2.5),
          boxShadow: [
            BoxShadow(
              color: (_isDark ? AppTheme.accentGreen : const Color(0xFF00C853)).withAlpha(50),
              blurRadius: 40,
              spreadRadius: 4,
            ),
          ],
        ),
        child: Column(
          children: [
            // Top: Product Name and Info Badges
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: GoogleFonts.cairo(
                          fontSize: 32,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.getTextPrimary(_isDark),
                          height: 1.2,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          if (category.isNotEmpty) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                              decoration: BoxDecoration(
                                color: AppTheme.accentBlue.withAlpha(30),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: AppTheme.accentBlue.withAlpha(60)),
                              ),
                              child: Text(
                                category,
                                style: GoogleFonts.cairo(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.accentBlue,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                          ],
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                            decoration: BoxDecoration(
                              color: AppTheme.getCardDarkHover(_isDark),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'الباركود: $barcode',
                              style: GoogleFonts.sourceCodePro(
                                fontSize: 13,
                                color: AppTheme.getTextSecondary(_isDark),
                                letterSpacing: 1.5,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                            decoration: BoxDecoration(
                              color: AppTheme.accentGreen.withAlpha(20),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'الكمية بالمخزن: $qty',
                              style: GoogleFonts.cairo(
                                fontSize: 13,
                                color: AppTheme.accentGreen,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          // Expiry status badge
                          if ((product['DATEdEXPIRATION'] ?? '').toString().trim().isNotEmpty) ...[
                            const SizedBox(width: 10),
                            _buildHomeScreenExpiryBadge((product['DATEdEXPIRATION'] ?? '').toString().trim()),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                // Quick Dismiss Button
                IconButton(
                  icon: Icon(Icons.close_rounded, color: AppTheme.getTextMuted(_isDark), size: 28),
                  tooltip: 'إغلاق والعودة لشاشة المسح',
                  onPressed: () {
                    setState(() {
                      _showProduct = false;
                      _currentProduct = null;
                    });
                    _hiddenBarcodeController.clear();
                    _hiddenFocusNode.requestFocus();
                  },
                ),
              ],
            ),

            const SizedBox(height: 14),
            Divider(color: (_isDark ? AppTheme.accentGreen : const Color(0xFF00C853)).withAlpha(40), height: 1),
            const SizedBox(height: 10),

            // Prominent warning banner if expired or critical
            if (_isProductExpiredOrCritical(product)) ...[
              _buildCriticalExpiryWarningBanner(product),
              const SizedBox(height: 8),
            ],

            // MIDDLE SECTION: VERTICALLY STACKED PRICES (OPTIMAL SPACE USAGE)
            Expanded(
              child: Column(
                children: [
                  // ============ 1. UNIT PRICE ============
                  Expanded(
                    flex: 11,
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
                      decoration: BoxDecoration(
                        color: AppTheme.getPrimaryDark(_isDark).withAlpha(160),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: (_isDark ? AppTheme.accentGreen : const Color(0xFF00C853)).withAlpha(80), width: 1.5),
                        boxShadow: [
                          BoxShadow(
                            color: (_isDark ? AppTheme.accentGreen : const Color(0xFF00C853)).withAlpha(15),
                            blurRadius: 20,
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          // Label Badge (Right)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                            decoration: BoxDecoration(
                              color: (_isDark ? AppTheme.accentGreen : const Color(0xFF00C853)).withAlpha(25),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: (_isDark ? AppTheme.accentGreen : const Color(0xFF00C853)).withAlpha(80)),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.sell_rounded, color: _isDark ? AppTheme.accentGreenLight : const Color(0xFF00C853), size: 36),
                                const SizedBox(height: 6),
                                Text(
                                  'سِعْرُ الوَحْدَة',
                                  style: GoogleFonts.cairo(
                                    fontSize: 22,
                                    fontWeight: FontWeight.bold,
                                    color: _isDark ? AppTheme.accentGreenLight : const Color(0xFF00C853),
                                  ),
                                ),
                                Text(
                                  '(بالتجزئة)',
                                  style: GoogleFonts.cairo(
                                    fontSize: 13,
                                    color: AppTheme.getTextSecondary(_isDark),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 24),

                          // HUGE GLOWING PRICE (MAX SIZE)
                          Expanded(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.baseline,
                                textBaseline: TextBaseline.alphabetic,
                                children: [
                                  Text(
                                    unitPrice,
                                    style: GoogleFonts.cairo(
                                      fontSize: 105,
                                      fontWeight: FontWeight.w900,
                                      color: _isDark ? AppTheme.accentGreenLight : const Color(0xFF00C853),
                                      shadows: _isDark ? AppTheme.priceGlow : [],
                                      letterSpacing: 2,
                                    ),
                                  ),
                                  const SizedBox(width: 14),
                                  Text(
                                    'دج',
                                    style: GoogleFonts.cairo(
                                      fontSize: 48,
                                      fontWeight: FontWeight.bold,
                                      color: _isDark ? AppTheme.accentGreenLight : const Color(0xFF00C853),
                                      shadows: _isDark
                                          ? [Shadow(color: AppTheme.accentGreen.withAlpha(150), blurRadius: 15)]
                                          : [],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  // ============ 2. BOX PRICE ============
                  Expanded(
                    flex: 9,
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
                      decoration: BoxDecoration(
                        color: AppTheme.getPrimaryDark(_isDark).withAlpha(120),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: (_isDark ? AppTheme.accentCyan : AppTheme.accentBlue).withAlpha(60), width: 1.5),
                        boxShadow: [
                          BoxShadow(
                            color: (_isDark ? AppTheme.accentCyan : AppTheme.accentBlue).withAlpha(10),
                            blurRadius: 16,
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          // Label Badge (Right)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                            decoration: BoxDecoration(
                              color: (_isDark ? AppTheme.accentCyan : AppTheme.accentBlue).withAlpha(20),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: (_isDark ? AppTheme.accentCyan : AppTheme.accentBlue).withAlpha(70)),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.inventory_2_rounded, color: _isDark ? AppTheme.accentCyan : AppTheme.accentBlue, size: 32),
                                const SizedBox(height: 4),
                                Text(
                                  'سِعْرُ العُلْبَة',
                                  style: GoogleFonts.cairo(
                                    fontSize: 20,
                                    fontWeight: FontWeight.bold,
                                    color: _isDark ? AppTheme.accentCyan : AppTheme.accentBlue,
                                  ),
                                ),
                                Text(
                                  '(بالجملة / كرتون)',
                                  style: GoogleFonts.cairo(
                                    fontSize: 12,
                                    color: AppTheme.getTextSecondary(_isDark),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 24),

                          // HUGE GLOWING BOX PRICE
                          Expanded(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: _buildBoxPriceContent(boxPrice),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 10),

            // Bottom Scan Bar Info
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.info_outline, size: 16, color: AppTheme.getTextMuted(_isDark).withAlpha(180)),
                const SizedBox(width: 6),
                Text(
                  'امسح منتجاً آخر بالماسح في أي وقت للتحديث الفوري، أو اضغط ESC للرجوع',
                  style: GoogleFonts.cairo(color: AppTheme.getTextMuted(_isDark), fontSize: 13),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBoxPriceContent(String boxPrice) {
    final priceNum = double.tryParse(boxPrice) ?? 0;
    final boxColor = _isDark ? AppTheme.accentCyan : AppTheme.accentBlue;
    if (priceNum <= 0) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.remove_circle_outline, color: AppTheme.getTextMuted(_isDark).withAlpha(160), size: 36),
          const SizedBox(width: 10),
          Text(
            'غير محدد',
            style: GoogleFonts.cairo(
              fontSize: 48,
              fontWeight: FontWeight.w600,
              color: AppTheme.getTextMuted(_isDark),
            ),
          ),
        ],
      );
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(
          boxPrice,
          style: GoogleFonts.cairo(
            fontSize: 90,
            fontWeight: FontWeight.w900,
            color: boxColor,
            shadows: _isDark
                ? [
                    Shadow(color: AppTheme.accentCyan.withAlpha(200), blurRadius: 20),
                    Shadow(color: AppTheme.accentCyan.withAlpha(100), blurRadius: 40),
                  ]
                : [],
            letterSpacing: 2,
          ),
        ),
        const SizedBox(width: 14),
        Text(
          'دج',
          style: GoogleFonts.cairo(
            fontSize: 42,
            fontWeight: FontWeight.bold,
            color: boxColor,
            shadows: _isDark
                ? [Shadow(color: AppTheme.accentCyan.withAlpha(150), blurRadius: 15)]
                : [],
          ),
        ),
      ],
    );
  }

  bool _isProductExpiredOrCritical(Map<String, dynamic> product) {
    final expStr = (product['DATEdEXPIRATION'] ?? '').toString().trim();
    if (expStr.isEmpty) return false;
    final parsed = DatabaseService.parseFlexibleDate(expStr);
    if (parsed == null || parsed.year >= 2040) return false;
    final today = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
    final days = parsed.difference(today).inDays;
    return days <= 3;
  }

  Widget _buildCriticalExpiryWarningBanner(Map<String, dynamic> product) {
    final expStr = (product['DATEdEXPIRATION'] ?? '').toString().trim();
    final parsed = DatabaseService.parseFlexibleDate(expStr);
    int days = 0;
    if (parsed != null) {
      final today = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
      days = parsed.difference(today).inDays;
    }

    final isExpired = days <= 0;
    final bannerColor = AppTheme.accentRed;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: bannerColor.withAlpha(25),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: bannerColor, width: 2),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: bannerColor.withAlpha(40),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.dangerous_rounded, color: AppTheme.accentRed, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  isExpired ? '⚠️ تنبيه: هذا المنتج منتهي الصلاحية!' : '⚠️ تحذير عاجل: هذا المنتج على وشك انتهاء صلاحيته!',
                  style: GoogleFonts.cairo(
                    color: bannerColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
                Text(
                  isExpired
                      ? 'تاريخ الانتهاء: $expStr (منتهي منذ ${-days} يوم) - يُمنع بيعه.'
                      : 'تاريخ الانتهاء: $expStr (متبقي $days أيام فقط) - يُرجى الانتباه.',
                  style: GoogleFonts.cairo(
                    color: bannerColor.withAlpha(220),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHomeScreenExpiryBadge(String expiryStr) {
    final parsed = DatabaseService.parseFlexibleDate(expiryStr);
    if (parsed == null) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        decoration: BoxDecoration(
          color: AppTheme.accentBlue.withAlpha(25),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          'الصلاحية: $expiryStr',
          style: GoogleFonts.cairo(color: AppTheme.getTextSecondary(_isDark), fontSize: 12),
        ),
      );
    }

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final days = parsed.difference(today).inDays;
    final isNonP = parsed.year >= 2040;

    Color badgeColor;
    String badgeText;
    IconData badgeIcon;

    if (isNonP) {
      badgeColor = const Color(0xFF64B5F6);
      badgeText = 'دائم';
      badgeIcon = Icons.all_inclusive_rounded;
    } else if (days < 0) {
      badgeColor = AppTheme.accentRed;
      badgeText = 'منتهي (${-days} يوم)';
      badgeIcon = Icons.dangerous_rounded;
    } else if (days == 0) {
      badgeColor = AppTheme.accentRed;
      badgeText = 'ينتهي اليوم! 🔴';
      badgeIcon = Icons.error_rounded;
    } else if (days <= 3) {
      badgeColor = AppTheme.accentRed;
      badgeText = 'حرج ($days أيام) 🔴';
      badgeIcon = Icons.error_rounded;
    } else if (days <= 5) {
      badgeColor = AppTheme.accentOrange;
      badgeText = 'تحذير ($days أيام) 🟠';
      badgeIcon = Icons.warning_amber_rounded;
    } else if (days <= 8) {
      badgeColor = AppTheme.accentPurple;
      badgeText = 'سريع التلف ($days أيام) 🟣';
      badgeIcon = Icons.info_rounded;
    } else if (days <= 30) {
      badgeColor = AppTheme.accentGold;
      badgeText = '$expiryStr ($days يوم)';
      badgeIcon = Icons.timer_rounded;
    } else {
      badgeColor = _isDark ? AppTheme.accentGreen : const Color(0xFF00C853);
      badgeText = '$expiryStr ($days يوم)';
      badgeIcon = Icons.check_circle_rounded;
    }

    final isUrgent = !isNonP && days <= 8;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: badgeColor.withAlpha(isUrgent ? 30 : 18),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: badgeColor.withAlpha(isUrgent ? 180 : 90), width: isUrgent ? 1.5 : 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(badgeIcon, color: badgeColor, size: 14),
          const SizedBox(width: 4),
          Text(
            badgeText,
            style: GoogleFonts.cairo(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: badgeColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProductNotFound() {
    return ScaleTransition(
      scale: _priceScaleAnim,
      child: Center(
        child: Container(
          margin: const EdgeInsets.all(40),
          padding: const EdgeInsets.all(40),
          constraints: const BoxConstraints(maxWidth: 600),
          decoration: BoxDecoration(
            color: AppTheme.getCardDark(_isDark),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: AppTheme.accentRed.withAlpha(80), width: 2),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.search_off_rounded, size: 80, color: AppTheme.accentRed.withAlpha(200)),
              const SizedBox(height: 16),
              Text(
                'المنتج غير موجود',
                style: GoogleFonts.cairo(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.accentRed,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'الباركود: $_lastScannedBarcode',
                style: GoogleFonts.sourceCodePro(fontSize: 16, color: AppTheme.getTextSecondary(_isDark)),
              ),
              const SizedBox(height: 8),
              Text(
                'لم يتم العثور على أي منتج بهذا الباركود في قاعدة البيانات',
                style: GoogleFonts.cairo(fontSize: 15, color: AppTheme.getTextMuted(_isDark)),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: () {
                  setState(() {
                    _showProduct = false;
                  });
                  _hiddenBarcodeController.clear();
                  _hiddenFocusNode.requestFocus();
                },
                icon: const Icon(Icons.refresh),
                label: Text('مسح منتج آخر', style: GoogleFonts.cairo()),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAdhkarBar() {
    return FadeTransition(
      opacity: _dhikrFadeAnim,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 24),
        decoration: BoxDecoration(
          color: AppTheme.getPrimaryMid(_isDark).withAlpha(240),
          border: Border(
            top: BorderSide(color: AppTheme.accentGold.withAlpha(50)),
          ),
        ),
        child: Row(
          children: [
            IconButton(
              icon: const Icon(Icons.volume_up_rounded, color: AppTheme.accentGold, size: 22),
              tooltip: 'استمع للذكر الصوتي الآن',
              onPressed: () {
                _audio.playCurrentDhikr();
              },
            ),
            const SizedBox(width: 8),
            IconButton(
              icon: const Icon(Icons.skip_next_rounded, color: AppTheme.accentGold, size: 22),
              tooltip: 'الذكر التالي',
              onPressed: () {
                _audio.playNextDhikr((dhikr) {
                  setState(() => _currentDhikr = dhikr);
                });
              },
            ),
            const Spacer(),
            Icon(Icons.auto_awesome, color: AppTheme.accentGold.withAlpha(180), size: 20),
            const SizedBox(width: 12),
            Text(
              _currentDhikr,
              style: GoogleFonts.amiriQuran(
                fontSize: 22,
                color: AppTheme.accentGold,
                shadows: AppTheme.adhkarGlow,
              ),
            ),
            const SizedBox(width: 12),
            Icon(Icons.auto_awesome, color: AppTheme.accentGold.withAlpha(180), size: 20),
            const Spacer(),
            Text(
              'كل 2 دقيقة',
              style: GoogleFonts.cairo(color: AppTheme.getTextMuted(_isDark), fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}
