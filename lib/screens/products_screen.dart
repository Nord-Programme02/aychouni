import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../theme/app_theme.dart';
import '../services/database_service.dart';

class ProductsScreen extends StatefulWidget {
  final bool isDark;
  const ProductsScreen({super.key, required this.isDark});

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  final DatabaseService _db = DatabaseService.instance;
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  List<Map<String, dynamic>> _allProducts = [];
  List<Map<String, dynamic>> _filteredProducts = [];
  List<String> _classes = [];
  String? _selectedClass;
  String _sortBy = 'NOM';
  bool _sortAscending = true;
  String _expiryFilter = 'all'; // 'all', 'critical_3', 'warning_5', 'attention_8', 'expired', 'month', 'valid', 'permanent'
  bool _isLoading = true;
  Timer? _debounceTimer;

  // Counters for expiry summary cards
  int _countExpired = 0;
  int _countCritical3 = 0; // 1-3 days = RED
  int _countWarning5 = 0; // 3-5 days = ORANGE
  int _countAttention8 = 0; // 5-8 days = PURPLE
  int _countMonth = 0; // <= 30 days = GOLD
  int _countTotal = 0;

  // Financial totals across all products and filtered products
  double _totalCapital = 0;
  double _totalExpectedRevenue = 0;
  double _filteredCapital = 0;
  double _filteredExpectedRevenue = 0;

  static final NumberFormat _moneyFormat = NumberFormat('#,##0.##', 'en_US');

  bool get _isDark => widget.isDark;

  double _numVal(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString().trim() ?? '') ?? 0.0;
  }

  double _productCapital(Map<String, dynamic> p) {
    final unitQty = _numVal(p['QUANTITE']);
    final unitBuy = _numVal(p['PRIXdACHAT']);
    final boxQty = _numVal(p['QUANTITE_GROS']);
    final boxBuy = _numVal(p['PRIXdACHAT_GROS']);
    return (unitQty * unitBuy) + (boxQty * boxBuy);
  }

  double _productExpectedRevenue(Map<String, dynamic> p) {
    final unitQty = _numVal(p['QUANTITE']);
    final unitSell = _numVal(p['PRIXdeVENTE']);
    final boxQty = _numVal(p['QUANTITE_GROS']);
    final boxSell = _numVal(p['PRIXdeGROS']);
    return (unitQty * unitSell) + (boxQty * boxSell);
  }

  String _formatMoney(double value) => _moneyFormat.format(value);

  String _formatQty(double value) =>
      value == value.roundToDouble() ? value.toInt().toString() : _moneyFormat.format(value);

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  Future<void> _loadInitialData() async {
    setState(() => _isLoading = true);
    try {
      final classes = await _db.getProductClasses();
      final products = await _db.getAllProducts(
        searchQuery: null,
        filterClass: null,
        sortBy: 'NOM',
        ascending: true,
      );

      _calculateExpiryStats(products);

      if (mounted) {
        setState(() {
          _classes = classes;
          _allProducts = products;
          _applyFilters();
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Error loading products: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _calculateExpiryStats(List<Map<String, dynamic>> products) {
    int expired = 0;
    int critical3 = 0;
    int warning5 = 0;
    int attention8 = 0;
    int month = 0;

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    for (final p in products) {
      final expiryStr = p['DATEdEXPIRATION']?.toString().trim() ?? '';
      if (expiryStr.isEmpty) continue;

      final parsed = DatabaseService.parseFlexibleDate(expiryStr);
      if (parsed == null) continue;

      final isNonP = parsed.year >= 2040;
      if (isNonP) continue;

      final days = parsed.difference(today).inDays;
      if (days <= 0) {
        expired++;
      } else {
        if (days <= 3) {
          critical3++;
        } else if (days <= 5) {
          warning5++;
        } else if (days <= 8) {
          attention8++;
        }
        if (days <= 30) {
          month++;
        }
      }
    }

    _countExpired = expired;
    _countCritical3 = critical3;
    _countWarning5 = warning5;
    _countAttention8 = attention8;
    _countMonth = month;
    _countTotal = products.length;

    double capital = 0;
    double expectedRev = 0;
    for (final p in products) {
      capital += _productCapital(p);
      expectedRev += _productExpectedRevenue(p);
    }
    _totalCapital = capital;
    _totalExpectedRevenue = expectedRev;
  }

  void _applyFilters() {
    final query = _searchController.text.trim().toLowerCase();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    List<Map<String, dynamic>> filtered = _allProducts.where((p) {
      // 1. Text search filter
      if (query.isNotEmpty) {
        final name = (p['NOM']?.toString() ?? '').toLowerCase();
        final barcode = (p['BARCODE']?.toString() ?? '').toLowerCase();
        final classe = (p['CLASSE']?.toString() ?? '').toLowerCase();
        if (!name.contains(query) && !barcode.contains(query) && !classe.contains(query)) {
          return false;
        }
      }

      // 2. Class / Category filter
      if (_selectedClass != null && _selectedClass!.isNotEmpty) {
        final classe = p['CLASSE']?.toString() ?? '';
        if (classe != _selectedClass) {
          return false;
        }
      }

      // 3. Expiry Status filter
      if (_expiryFilter != 'all') {
        final expiryStr = p['DATEdEXPIRATION']?.toString().trim() ?? '';
        if (expiryStr.isEmpty) {
          return _expiryFilter == 'permanent' || _expiryFilter == 'valid';
        }
        final parsed = DatabaseService.parseFlexibleDate(expiryStr);
        if (parsed == null) {
          return _expiryFilter == 'permanent' || _expiryFilter == 'valid';
        }

        final days = parsed.difference(today).inDays;
        final isNonP = parsed.year >= 2040;

        switch (_expiryFilter) {
          case 'critical_3':
            return !isNonP && days >= 1 && days <= 3;
          case 'warning_5':
            return !isNonP && days > 3 && days <= 5;
          case 'attention_8':
            return !isNonP && days > 5 && days <= 8;
          case 'fast_perishing':
            return !isNonP && days >= 1 && days <= 8;
          case 'expired':
            return !isNonP && days <= 0;
          case 'month':
            return !isNonP && days >= 1 && days <= 30;
          case 'three_months':
            return !isNonP && days >= 1 && days <= 90;
          case 'valid':
            return isNonP || days > 0;
          case 'permanent':
            return isNonP;
          default:
            return true;
        }
      }

      return true;
    }).toList();

    // 4. Sorting
    filtered.sort((a, b) {
      int cmp = 0;
      switch (_sortBy) {
        case 'NOM':
          cmp = (a['NOM']?.toString() ?? '').compareTo(b['NOM']?.toString() ?? '');
          break;
        case 'PRIXdeVENTE':
          final pa = (a['PRIXdeVENTE'] as num?)?.toDouble() ?? 0.0;
          final pb = (b['PRIXdeVENTE'] as num?)?.toDouble() ?? 0.0;
          cmp = pa.compareTo(pb);
          break;
        case 'PRIXdeGROS':
          final pa = (a['PRIXdeGROS'] as num?)?.toDouble() ?? 0.0;
          final pb = (b['PRIXdeGROS'] as num?)?.toDouble() ?? 0.0;
          cmp = pa.compareTo(pb);
          break;
        case 'CLASSE':
          cmp = (a['CLASSE']?.toString() ?? '').compareTo(b['CLASSE']?.toString() ?? '');
          break;
        case 'URGENCY':
          final da = _calculateDaysDiff(a['DATEdEXPIRATION']?.toString());
          final db = _calculateDaysDiff(b['DATEdEXPIRATION']?.toString());
          // Most urgent (smallest daysDiff) comes first
          cmp = da.compareTo(db);
          break;
        case 'DATEdEXPIRATION':
          final da = DatabaseService.parseFlexibleDate(a['DATEdEXPIRATION']?.toString() ?? '');
          final db = DatabaseService.parseFlexibleDate(b['DATEdEXPIRATION']?.toString() ?? '');
          if (da == null && db == null) {
            cmp = 0;
          } else if (da == null) {
            cmp = 1;
          } else if (db == null) {
            cmp = -1;
          } else {
            cmp = da.compareTo(db);
          }
          break;
        default:
          cmp = 0;
      }
      return _sortAscending ? cmp : -cmp;
    });

    double filteredCap = 0;
    double filteredRev = 0;
    for (final p in filtered) {
      filteredCap += _productCapital(p);
      filteredRev += _productExpectedRevenue(p);
    }

    setState(() {
      _filteredProducts = filtered;
      _filteredCapital = filteredCap;
      _filteredExpectedRevenue = filteredRev;
    });
  }

  int _calculateDaysDiff(String? expiryStr) {
    if (expiryStr == null || expiryStr.trim().isEmpty) return 999999;
    final parsed = DatabaseService.parseFlexibleDate(expiryStr);
    if (parsed == null) return 999999;
    if (parsed.year >= 2040) return 888888;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return parsed.difference(today).inDays;
  }

  void _onSearchDebounced(String _) {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 150), () {
      _applyFilters();
    });
  }

  void _onClassFilter(String? className) {
    setState(() => _selectedClass = className);
    _applyFilters();
  }

  void _onSort(String column) {
    setState(() {
      if (_sortBy == column) {
        _sortAscending = !_sortAscending;
      } else {
        _sortBy = column;
        _sortAscending = true;
      }
    });
    _applyFilters();
  }

  void _clearFilters() {
    setState(() {
      _selectedClass = null;
      _expiryFilter = 'all';
      _sortBy = 'NOM';
      _sortAscending = true;
      _searchController.clear();
    });
    _applyFilters();
  }

  // ============ COLOR CLASSIFICATION ============
  Color _getExpiryColor(int days, {bool isNonP = false}) {
    if (isNonP) return const Color(0xFF64B5F6);
    if (days <= 0) return AppTheme.accentRed; // Expired
    if (days <= 3) return AppTheme.accentRed; // 1-3 days = RED (حرج جداً)
    if (days <= 5) return AppTheme.accentOrange; // 3-5 days = ORANGE (تحذير)
    if (days <= 8) return AppTheme.accentPurple; // 5-8 days = PURPLE (سريع التلف)
    if (days <= 30) return AppTheme.accentGold; // <= 30 days = GOLD
    if (days <= 90) return const Color(0xFF64B5F6); // <= 90 days = light blue
    return _isDark ? AppTheme.accentGreen : const Color(0xFF00C853); // Valid
  }

  String _getExpiryStatusText(int days, {bool isNonP = false}) {
    if (isNonP) return 'دائم / غير قابل للتلف ⚪';
    if (days < 0) return 'منتهي الصلاحية منذ ${-days} يوم 🔴';
    if (days == 0) return 'ينتهي اليوم! 🔴 (حرج)';
    if (days == 1) return 'ينتهي غداً! 🔴 (حرج)';
    if (days <= 3) return 'ينتهي خلال $days أيام (1-3 أيام حرج) 🔴';
    if (days <= 5) return 'ينتهي خلال $days أيام (3-5 أيام تحذير) 🟠';
    if (days <= 8) return 'ينتهي خلال $days أيام (5-8 أيام سريع التلف) 🟣';
    if (days <= 30) return 'ينتهي خلال $days يوم (هذا الشهر) 🟡';
    if (days <= 90) return 'ينتهي خلال $days يوم';
    return 'ساري المفعول (باقٍ $days يوم) 🟢';
  }

  IconData _getExpiryIcon(int days, {bool isNonP = false}) {
    if (isNonP) return Icons.all_inclusive_rounded;
    if (days <= 0) return Icons.dangerous_rounded;
    if (days <= 3) return Icons.error_rounded;
    if (days <= 5) return Icons.warning_amber_rounded;
    if (days <= 8) return Icons.info_rounded;
    if (days <= 30) return Icons.timer_rounded;
    if (days <= 90) return Icons.event_available_rounded;
    return Icons.check_circle_rounded;
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.getPrimaryDark(_isDark),
      body: Column(
        children: [
          // 1. Interactive Expiry Summary Stat Cards (Exact same rules & design)
          _buildSummaryCards(),

          // 1.5 Financial Summary Cards (Capital & Expected Sales Revenue)
          _buildFinancialSummaryBar(),

          // 2. Search & Category & Sort Bar
          _buildSearchAndFilterBar(),

          // 3. Expiry Filter Chips Bar
          _buildExpiryFilterChipsBar(),

          // 4. Products List View
          Expanded(child: _buildProductList()),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showProductDialog(),
        icon: const Icon(Icons.add_rounded),
        label: Text('إضافة منتج جديد', style: GoogleFonts.cairo(fontWeight: FontWeight.bold, fontSize: 14)),
      ),
    );
  }

  // ============ 1. SUMMARY STATS CARDS ============
  Widget _buildSummaryCards() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
      child: Row(
        children: [
          // 1. Critical (1-3 days) - RED
          Expanded(
            child: _buildSummaryCard(
              '1-3 أيام (حرج)',
              '$_countCritical3',
              Icons.error_rounded,
              AppTheme.accentRed,
              'critical_3',
            ),
          ),
          const SizedBox(width: 8),
          // 2. Warning (3-5 days) - ORANGE
          Expanded(
            child: _buildSummaryCard(
              '3-5 أيام (تحذير)',
              '$_countWarning5',
              Icons.warning_amber_rounded,
              AppTheme.accentOrange,
              'warning_5',
            ),
          ),
          const SizedBox(width: 8),
          // 3. Attention (5-8 days) - PURPLE
          Expanded(
            child: _buildSummaryCard(
              '5-8 أيام (سريع التلف)',
              '$_countAttention8',
              Icons.info_rounded,
              AppTheme.accentPurple,
              'attention_8',
            ),
          ),
          const SizedBox(width: 8),
          // 4. Expired (< 0) - DARK RED
          Expanded(
            child: _buildSummaryCard(
              'منتهي الصلاحية',
              '$_countExpired',
              Icons.dangerous_rounded,
              const Color(0xFFD32F2F),
              'expired',
            ),
          ),
          const SizedBox(width: 8),
          // 5. Month (<= 30 days) - GOLD
          Expanded(
            child: _buildSummaryCard(
              'هذا الشهر (<= 30)',
              '$_countMonth',
              Icons.timer_rounded,
              AppTheme.accentGold,
              'month',
            ),
          ),
          const SizedBox(width: 8),
          // 6. Total - BLUE
          Expanded(
            child: _buildSummaryCard(
              'إجمالي المنتجات',
              '$_countTotal',
              Icons.inventory_2_rounded,
              AppTheme.accentBlue,
              'all',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryCard(
    String title,
    String count,
    IconData icon,
    Color color,
    String targetFilter,
  ) {
    final isCurrentFilter = _expiryFilter == targetFilter;

    return InkWell(
      onTap: () {
        setState(() {
          if (_expiryFilter == targetFilter && targetFilter != 'all') {
            _expiryFilter = 'all';
          } else {
            _expiryFilter = targetFilter;
          }
        });
        _applyFilters();
      },
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: isCurrentFilter ? color.withAlpha(35) : color.withAlpha(12),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isCurrentFilter ? color : color.withAlpha(45),
            width: isCurrentFilter ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: color.withAlpha(25),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, color: color, size: 18),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    count,
                    style: GoogleFonts.cairo(
                      color: color,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      height: 1.1,
                    ),
                  ),
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.cairo(
                      color: AppTheme.getTextMuted(_isDark),
                      fontSize: 10,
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

  // ============ 1.5 FINANCIAL SUMMARY BAR (CAPITAL & EXPECTED SALES) ============
  Widget _buildFinancialSummaryBar() {
    final expectedProfit = _totalExpectedRevenue - _totalCapital;
    final profitColor = expectedProfit >= 0 ? AppTheme.accentGold : AppTheme.accentRed;
    final isFiltered = _filteredProducts.length != _allProducts.length;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 2, 20, 4),
      child: Row(
        children: [
          Expanded(
            child: _buildFinancialStatCard(
              title: 'مبلغ رأس المال (كل المنتجات)',
              amount: _totalCapital,
              subtitle: isFiltered
                  ? 'ضمن الفلتر الحالي: ${_formatMoney(_filteredCapital)} دج'
                  : 'كمية × سعر الشراء للوحدة والعلبة',
              icon: Icons.account_balance_wallet_rounded,
              color: AppTheme.accentOrange,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _buildFinancialStatCard(
              title: 'المبلغ المتوقع جمعه عند البيع',
              amount: _totalExpectedRevenue,
              subtitle: isFiltered
                  ? 'ضمن الفلتر الحالي: ${_formatMoney(_filteredExpectedRevenue)} دج'
                  : 'كمية × سعر البيع للوحدة والعلبة',
              icon: Icons.trending_up_rounded,
              color: _isDark ? AppTheme.accentGreen : const Color(0xFF00C853),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _buildFinancialStatCard(
              title: 'صافي الربح المتوقع',
              amount: expectedProfit,
              subtitle: isFiltered
                  ? 'ضمن الفلتر الحالي: ${_formatMoney(_filteredExpectedRevenue - _filteredCapital)} دج'
                  : 'الفارق بين البيع المتوقع ورأس المال',
              icon: Icons.monetization_on_rounded,
              color: profitColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFinancialStatCard({
    required String title,
    required double amount,
    required String subtitle,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: color.withAlpha(14),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withAlpha(65)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withAlpha(28),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.cairo(
                    color: AppTheme.getTextSecondary(_isDark),
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  '${_formatMoney(amount)} دج',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.cairo(
                    color: color,
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    height: 1.15,
                  ),
                ),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.cairo(
                    color: AppTheme.getTextMuted(_isDark),
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ============ 2. SEARCH & FILTER BAR ============
  Widget _buildSearchAndFilterBar() {
    final hasActiveFilters = _selectedClass != null || _searchController.text.isNotEmpty || _expiryFilter != 'all' || _sortBy != 'NOM';

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 6),
      child: Row(
        children: [
          // Instant Search with Debounce
          Expanded(
            flex: 4,
            child: TextField(
              controller: _searchController,
              onChanged: _onSearchDebounced,
              style: GoogleFonts.cairo(color: AppTheme.getTextPrimary(_isDark)),
              decoration: InputDecoration(
                hintText: 'بحث فوري باسم المنتج أو رمز الباركود أو الصنف...',
                hintStyle: TextStyle(color: AppTheme.getTextMuted(_isDark), fontSize: 13),
                filled: true,
                fillColor: AppTheme.getCardDark(_isDark),
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                prefixIcon: Icon(Icons.search, color: _isDark ? AppTheme.accentGreen : const Color(0xFF00C853)),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: Icon(Icons.clear, color: AppTheme.getTextMuted(_isDark)),
                        onPressed: () {
                          _searchController.clear();
                          _applyFilters();
                        },
                      )
                    : null,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: AppTheme.getTextMuted(_isDark).withAlpha(50)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: AppTheme.getTextMuted(_isDark).withAlpha(80)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: AppTheme.accentBlue, width: 2),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),

          // Category Dropdown
          Expanded(
            flex: 2,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: AppTheme.getCardDark(_isDark),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: _selectedClass != null
                      ? AppTheme.accentBlue.withAlpha(120)
                      : AppTheme.getTextMuted(_isDark).withAlpha(70),
                  width: _selectedClass != null ? 1.5 : 1,
                ),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String?>(
                  value: _selectedClass,
                  hint: Text('كل الأصناف (${_classes.length})', style: GoogleFonts.cairo(color: AppTheme.getTextSecondary(_isDark), fontSize: 13)),
                  isExpanded: true,
                  dropdownColor: AppTheme.getCardDark(_isDark),
                  items: [
                    DropdownMenuItem<String?>(
                      value: null,
                      child: Text('كل الأصناف (${_classes.length})', style: GoogleFonts.cairo(color: AppTheme.getTextPrimary(_isDark))),
                    ),
                    ..._classes.map((c) => DropdownMenuItem<String?>(
                      value: c,
                      child: Text(c, style: GoogleFonts.cairo(color: AppTheme.getTextPrimary(_isDark))),
                    )),
                  ],
                  onChanged: _onClassFilter,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),

          // Sort Menu
          Container(
            decoration: BoxDecoration(
              color: AppTheme.getCardDark(_isDark),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.getTextMuted(_isDark).withAlpha(70)),
            ),
            child: PopupMenuButton<String>(
              tooltip: 'ترتيب حسب',
              color: AppTheme.getCardDark(_isDark),
              icon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.sort_rounded, color: AppTheme.accentBlue),
                  const SizedBox(width: 4),
                  Icon(
                    _sortAscending ? Icons.arrow_upward : Icons.arrow_downward,
                    color: AppTheme.accentBlue,
                    size: 16,
                  ),
                ],
              ),
              onSelected: _onSort,
              itemBuilder: (context) => [
                _buildSortMenuItem('NOM', 'اسم المنتج'),
                _buildSortMenuItem('URGENCY', 'درجة الاستعجال / الصلاحية 🔥'),
                _buildSortMenuItem('DATEdEXPIRATION', 'تاريخ الصلاحية'),
                _buildSortMenuItem('PRIXdeVENTE', 'سعر الوحدة'),
                _buildSortMenuItem('PRIXdeGROS', 'سعر العلبة'),
                _buildSortMenuItem('CLASSE', 'الصنف'),
              ],
            ),
          ),
          const SizedBox(width: 6),

          // Clear Filters
          if (hasActiveFilters)
            IconButton(
              icon: const Icon(Icons.filter_alt_off_rounded, color: AppTheme.accentOrange),
              tooltip: 'مسح جميع الفلاتر',
              onPressed: _clearFilters,
            ),

          // Refresh Button
          IconButton(
            icon: Icon(Icons.refresh_rounded, color: _isDark ? AppTheme.accentGreen : const Color(0xFF00C853)),
            tooltip: 'تحديث البيانات من القاعدة',
            onPressed: _loadInitialData,
          ),
        ],
      ),
    );
  }

  PopupMenuItem<String> _buildSortMenuItem(String value, String label) {
    final isSelected = _sortBy == value;
    return PopupMenuItem<String>(
      value: value,
      child: Row(
        children: [
          Icon(
            isSelected
                ? (_sortAscending ? Icons.arrow_upward : Icons.arrow_downward)
                : Icons.sort,
            size: 16,
            color: isSelected ? (_isDark ? AppTheme.accentGreen : const Color(0xFF00C853)) : AppTheme.getTextMuted(_isDark),
          ),
          const SizedBox(width: 8),
          Text(
            label,
            style: GoogleFonts.cairo(
              color: isSelected ? (_isDark ? AppTheme.accentGreen : const Color(0xFF00C853)) : AppTheme.getTextPrimary(_isDark),
              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }

  // ============ 3. EXPIRY FILTER CHIPS BAR ============
  Widget _buildExpiryFilterChipsBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _buildFilterChip('all', 'الكل (${_allProducts.length})'),
            const SizedBox(width: 6),
            _buildFilterChip('critical_3', '1-3 أيام 🔴 ($_countCritical3)', color: AppTheme.accentRed),
            const SizedBox(width: 6),
            _buildFilterChip('warning_5', '3-5 أيام 🟠 ($_countWarning5)', color: AppTheme.accentOrange),
            const SizedBox(width: 6),
            _buildFilterChip('attention_8', '5-8 أيام 🟣 ($_countAttention8)', color: AppTheme.accentPurple),
            const SizedBox(width: 6),
            _buildFilterChip('expired', 'منتهية ⚠️ ($_countExpired)', color: const Color(0xFFD32F2F)),
            const SizedBox(width: 6),
            _buildFilterChip('month', 'خلال شهر 🟡 ($_countMonth)', color: AppTheme.accentGold),
            const SizedBox(width: 6),
            _buildFilterChip('valid', 'سارية 🟢', color: _isDark ? AppTheme.accentGreen : const Color(0xFF00C853)),
            const SizedBox(width: 6),
            _buildFilterChip('permanent', 'دائم ⚪', color: const Color(0xFF64B5F6)),
            const SizedBox(width: 14),
            Text(
              'النتائج: ${_filteredProducts.length} منتج',
              style: GoogleFonts.cairo(color: AppTheme.getTextMuted(_isDark), fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterChip(String type, String label, {Color? color}) {
    final chipColor = color ?? AppTheme.accentBlue;
    final isSelected = _expiryFilter == type;

    return ChoiceChip(
      label: Text(
        label,
        style: GoogleFonts.cairo(
          fontSize: 12,
          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          color: isSelected ? chipColor : AppTheme.getTextSecondary(_isDark),
        ),
      ),
      selected: isSelected,
      selectedColor: chipColor.withAlpha(35),
      backgroundColor: AppTheme.getCardDark(_isDark),
      side: BorderSide(
        color: isSelected ? chipColor : AppTheme.getTextMuted(_isDark).withAlpha(40),
        width: isSelected ? 1.5 : 1,
      ),
      onSelected: (val) {
        if (val) {
          setState(() => _expiryFilter = type);
          _applyFilters();
        }
      },
    );
  }

  // ============ 4. HIGH-PERFORMANCE PRODUCTS LIST ============
  Widget _buildProductList() {
    if (_isLoading) {
      return Center(child: CircularProgressIndicator(color: _isDark ? AppTheme.accentGreen : const Color(0xFF00C853)));
    }

    if (_filteredProducts.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.inbox_rounded, size: 64, color: AppTheme.getTextMuted(_isDark).withAlpha(100)),
            const SizedBox(height: 16),
            Text(
              _expiryFilter == 'expired' ? 'ممتاز! لا توجد منتجات منتهية الصلاحية' : 'لا توجد منتجات مطابقة لهذا الفلتر',
              style: GoogleFonts.cairo(color: AppTheme.getTextPrimary(_isDark), fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _clearFilters,
              icon: const Icon(Icons.refresh),
              label: const Text('إعادة تعيين الفلاتر'),
            ),
          ],
        ),
      );
    }

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 80),
      itemCount: _filteredProducts.length,
      itemBuilder: (context, index) {
        final product = _filteredProducts[index];
        final name = product['NOM']?.toString() ?? 'بدون اسم';
        final barcode = product['BARCODE']?.toString() ?? '';
        final category = product['CLASSE']?.toString() ?? '';
        final unitPrice = product['PRIXdeVENTE']?.toString() ?? '0';
        final boxPrice = product['PRIXdeGROS']?.toString() ?? '0';
        final expiryStr = product['DATEdEXPIRATION']?.toString().trim() ?? '';
        final boxPriceNum = double.tryParse(boxPrice) ?? 0;
        final unitQty = _numVal(product['QUANTITE']);
        final unitBuyPrice = _numVal(product['PRIXdACHAT']);
        final boxQty = _numVal(product['QUANTITE_GROS']);
        final boxBuyPrice = _numVal(product['PRIXdACHAT_GROS']);
        final itemCapital = _productCapital(product);
        final itemExpectedRev = _productExpectedRevenue(product);

        // Expiry calculation
        DateTime? parsedDate;
        int daysDiff = 999999;
        bool isNonP = false;
        Color expiryColor = AppTheme.getTextMuted(_isDark);
        String expiryStatus = '';
        IconData expiryIcon = Icons.inventory_2_outlined;

        if (expiryStr.isNotEmpty) {
          parsedDate = DatabaseService.parseFlexibleDate(expiryStr);
          if (parsedDate != null) {
            isNonP = parsedDate.year >= 2040;
            daysDiff = parsedDate.difference(today).inDays;
            expiryColor = _getExpiryColor(daysDiff, isNonP: isNonP);
            expiryStatus = _getExpiryStatusText(daysDiff, isNonP: isNonP);
            expiryIcon = _getExpiryIcon(daysDiff, isNonP: isNonP);
          }
        }

        final isUrgent = parsedDate != null && !isNonP && daysDiff <= 8;

        // Visual border highlighting for urgency
        Border borderStyle;
        if (parsedDate != null && !isNonP) {
          if (daysDiff <= 3) {
            borderStyle = Border.all(color: AppTheme.accentRed.withAlpha(120), width: 1.5);
          } else if (daysDiff <= 5) {
            borderStyle = Border.all(color: AppTheme.accentOrange.withAlpha(100), width: 1.5);
          } else if (daysDiff <= 8) {
            borderStyle = Border.all(color: AppTheme.accentPurple.withAlpha(100), width: 1.5);
          } else {
            borderStyle = Border.all(color: AppTheme.getTextMuted(_isDark).withAlpha(30));
          }
        } else {
          borderStyle = Border.all(color: AppTheme.getTextMuted(_isDark).withAlpha(30));
        }

        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          decoration: BoxDecoration(
            color: AppTheme.getCardDark(_isDark),
            borderRadius: BorderRadius.circular(14),
            border: borderStyle,
          ),
          child: InkWell(
            onTap: () => _showProductDialog(product: product),
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // Leading Icon with Urgency Indicator
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: isUrgent ? expiryColor.withAlpha(25) : (_isDark ? AppTheme.accentGreen : const Color(0xFF00C853)).withAlpha(20),
                      borderRadius: BorderRadius.circular(12),
                      border: isUrgent ? Border.all(color: expiryColor.withAlpha(60)) : null,
                    ),
                    child: Icon(
                      isUrgent ? expiryIcon : Icons.shopping_bag_outlined,
                      color: isUrgent ? expiryColor : (_isDark ? AppTheme.accentGreen : const Color(0xFF00C853)),
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 14),

                  // Product Details
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                name,
                                style: GoogleFonts.cairo(
                                  color: AppTheme.getTextPrimary(_isDark),
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (category.isNotEmpty) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                                decoration: BoxDecoration(
                                  color: AppTheme.accentBlue.withAlpha(20),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: AppTheme.accentBlue.withAlpha(40)),
                                ),
                                child: Text(
                                  category,
                                  style: GoogleFonts.cairo(color: AppTheme.accentBlue, fontSize: 11),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            if (barcode.isNotEmpty) ...[
                              Icon(Icons.qr_code, size: 14, color: AppTheme.getTextMuted(_isDark).withAlpha(150)),
                              const SizedBox(width: 4),
                              Text(
                                barcode,
                                style: GoogleFonts.sourceCodePro(color: AppTheme.getTextSecondary(_isDark), fontSize: 12),
                              ),
                              const SizedBox(width: 14),
                            ],

                            // Expiry Status Badge (Exact same rules & visual appearance)
                            if (expiryStr.isNotEmpty) ...[
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: expiryColor.withAlpha(20),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: expiryColor.withAlpha(70)),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(expiryIcon, size: 12, color: expiryColor),
                                    const SizedBox(width: 4),
                                    Text(
                                      expiryStatus.isNotEmpty ? expiryStatus : 'الصلاحية: $expiryStr',
                                      style: GoogleFonts.cairo(
                                        color: expiryColor,
                                        fontWeight: isUrgent ? FontWeight.bold : FontWeight.w600,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                            ],
                            if (itemCapital > 0 || itemExpectedRev > 0) ...[
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: AppTheme.accentOrange.withAlpha(16),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: AppTheme.accentOrange.withAlpha(55)),
                                ),
                                child: Text(
                                  'رأس المال: ${_formatMoney(itemCapital)} دج  •  المتوقع: ${_formatMoney(itemExpectedRev)} دج',
                                  style: GoogleFonts.cairo(
                                    color: AppTheme.accentOrange,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),

                  // Prices & Action Buttons
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Unit Price & Stock Badge
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: (_isDark ? AppTheme.accentGreen : const Color(0xFF00C853)).withAlpha(20),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: (_isDark ? AppTheme.accentGreen : const Color(0xFF00C853)).withAlpha(60)),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              '$unitPrice دج',
                              style: GoogleFonts.cairo(
                                color: _isDark ? AppTheme.accentGreen : const Color(0xFF00C853),
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                                height: 1.1,
                              ),
                            ),
                            Text('سعر الوحدة', style: GoogleFonts.cairo(color: AppTheme.getTextMuted(_isDark), fontSize: 10)),
                            if (unitQty > 0 || unitBuyPrice > 0)
                              Text(
                                'الكمية: ${_formatQty(unitQty)} • شراء: ${_formatMoney(unitBuyPrice)}',
                                style: GoogleFonts.cairo(color: AppTheme.getTextSecondary(_isDark), fontSize: 9.5),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),

                      // Box Price & Stock Badge
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: (boxPriceNum > 0 || boxQty > 0 || boxBuyPrice > 0)
                              ? (_isDark ? AppTheme.accentCyan : AppTheme.accentBlue).withAlpha(20)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: (boxPriceNum > 0 || boxQty > 0 || boxBuyPrice > 0)
                                ? (_isDark ? AppTheme.accentCyan : AppTheme.accentBlue).withAlpha(50)
                                : AppTheme.getTextMuted(_isDark).withAlpha(30),
                          ),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              boxPriceNum > 0 ? '$boxPrice دج' : '---',
                              style: GoogleFonts.cairo(
                                color: boxPriceNum > 0 ? (_isDark ? AppTheme.accentCyan : AppTheme.accentBlue) : AppTheme.getTextMuted(_isDark),
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                                height: 1.1,
                              ),
                            ),
                            Text('سعر العلبة', style: GoogleFonts.cairo(color: AppTheme.getTextMuted(_isDark), fontSize: 10)),
                            if (boxQty > 0 || boxBuyPrice > 0)
                              Text(
                                'الكمية: ${_formatQty(boxQty)} • شراء: ${_formatMoney(boxBuyPrice)}',
                                style: GoogleFonts.cairo(color: AppTheme.getTextSecondary(_isDark), fontSize: 9.5),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),

                      // Quick Expiry Edit Action
                      IconButton(
                        icon: const Icon(Icons.edit_calendar_rounded, size: 20),
                        color: AppTheme.accentOrange,
                        tooltip: 'تحديث تاريخ الصلاحية سريعاً',
                        onPressed: () => _showQuickEditExpiryDialog(product),
                      ),

                      // Edit Product Button
                      IconButton(
                        icon: const Icon(Icons.edit_rounded, size: 20),
                        color: AppTheme.accentBlue,
                        tooltip: 'تعديل كافة بيانات المنتج',
                        onPressed: () => _showProductDialog(product: product),
                      ),

                      // Delete Button
                      IconButton(
                        icon: const Icon(Icons.delete_rounded, size: 20),
                        color: AppTheme.accentRed,
                        tooltip: 'حذف المنتج',
                        onPressed: () => _confirmDelete(product),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  // ============ 5. QUICK EDIT EXPIRY DATE MODAL ============
  void _showQuickEditExpiryDialog(Map<String, dynamic> product) {
    final id = product['ID'] as int;
    final nom = product['NOM']?.toString() ?? '';
    final currentExpiry = product['DATEdEXPIRATION']?.toString() ?? '';
    final dateCtrl = TextEditingController(text: currentExpiry);
    final messenger = ScaffoldMessenger.of(context);

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => Dialog(
          backgroundColor: AppTheme.getCardDark(_isDark),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          child: Container(
            width: 520,
            padding: const EdgeInsets.all(24),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppTheme.accentOrange.withAlpha(20),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.edit_calendar_rounded, color: AppTheme.accentOrange, size: 24),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'تحديث تاريخ الصلاحية',
                              style: GoogleFonts.cairo(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.getTextPrimary(_isDark),
                              ),
                            ),
                            Text(
                              nom,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.cairo(
                                color: AppTheme.getTextMuted(_isDark),
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  TextField(
                    controller: dateCtrl,
                    enableInteractiveSelection: true,
                    mouseCursor: SystemMouseCursors.text,
                    style: GoogleFonts.cairo(color: AppTheme.getTextPrimary(_isDark), fontWeight: FontWeight.bold),
                    onChanged: (_) => setModalState(() {}),
                    decoration: InputDecoration(
                      labelText: 'تاريخ الانتهاء (يوم/شهر/سنة)',
                      labelStyle: TextStyle(color: AppTheme.getTextSecondary(_isDark)),
                      hintText: 'مثال: 31/12/2026',
                      hintStyle: TextStyle(color: AppTheme.getTextMuted(_isDark)),
                      filled: true,
                      fillColor: AppTheme.getPrimaryDark(_isDark),
                      prefixIcon: const Icon(Icons.calendar_today_rounded, color: AppTheme.accentOrange),
                      suffixIcon: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (dateCtrl.text.isNotEmpty)
                            IconButton(
                              icon: const Icon(Icons.clear_rounded, size: 18),
                              onPressed: () {
                                dateCtrl.clear();
                                setModalState(() {});
                              },
                            ),
                          IconButton(
                            icon: Icon(Icons.date_range, color: _isDark ? AppTheme.accentGreen : const Color(0xFF00C853)),
                            onPressed: () async {
                              final picked = await showDatePicker(
                                context: ctx,
                                initialDate: DateTime.now().add(const Duration(days: 30)),
                                firstDate: DateTime(2020),
                                lastDate: DateTime(2045),
                              );
                              if (picked != null) {
                                dateCtrl.text = DateFormat('dd/MM/yyyy').format(picked);
                                setModalState(() {});
                              }
                            },
                          ),
                        ],
                      ),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                  const SizedBox(height: 14),

                  Text(
                    'خيارات سريعة للأجل:',
                    style: GoogleFonts.cairo(color: AppTheme.getTextMuted(_isDark), fontSize: 11, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),

                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _buildQuickDateChip(dateCtrl, '+ 1 يوم (غداً) 🔴', 1, AppTheme.accentRed, setModalState),
                      _buildQuickDateChip(dateCtrl, '+ 2 يومين 🔴', 2, AppTheme.accentRed, setModalState),
                      _buildQuickDateChip(dateCtrl, '+ 3 أيام (حرج) 🔴', 3, AppTheme.accentRed, setModalState),
                      _buildQuickDateChip(dateCtrl, '+ 4 أيام 🟠', 4, AppTheme.accentOrange, setModalState),
                      _buildQuickDateChip(dateCtrl, '+ 5 أيام (تحذير) 🟠', 5, AppTheme.accentOrange, setModalState),
                      _buildQuickDateChip(dateCtrl, '+ 7 أيام (أسبوع) 🟣', 7, AppTheme.accentPurple, setModalState),
                      _buildQuickDateChip(dateCtrl, '+ 8 أيام (انتباه) 🟣', 8, AppTheme.accentPurple, setModalState),
                      _buildQuickDateChip(dateCtrl, '+ 10 أيام', 10, AppTheme.accentGold, setModalState),
                      _buildQuickDateChip(dateCtrl, '+ 15 يوم', 15, AppTheme.accentGold, setModalState),
                      _buildQuickDateChip(dateCtrl, '+ شهر (30 يوم)', 30, null, setModalState),
                      _buildQuickDateChip(dateCtrl, '+ شهرين (60 يوم)', 60, null, setModalState),
                      _buildQuickDateChip(dateCtrl, '+ 3 أشهر', 90, null, setModalState),
                      _buildQuickDateChip(dateCtrl, '+ 6 أشهر', 180, null, setModalState),
                      _buildQuickDateChip(dateCtrl, '+ سنة', 365, null, setModalState),
                      _buildQuickDateChip(dateCtrl, '+ سنتين', 730, null, setModalState),
                      _buildQuickDateChip(dateCtrl, 'دائم / بدون أجل', null, null, setModalState),
                    ],
                  ),
                  const SizedBox(height: 22),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      OutlinedButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: Text('إلغاء', style: GoogleFonts.cairo()),
                      ),
                      const SizedBox(width: 12),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.accentOrange,
                          foregroundColor: Colors.black,
                        ),
                        onPressed: () async {
                          final rawDate = dateCtrl.text.trim();
                          String normalizedDate = rawDate;
                          if (rawDate.isNotEmpty) {
                            final parsed = DatabaseService.parseFlexibleDate(rawDate);
                            if (parsed != null) {
                              normalizedDate = DatabaseService.formatStandardDate(parsed);
                            }
                          }

                          await _db.updateProductExpiry(id, normalizedDate);
                          if (ctx.mounted) Navigator.pop(ctx);
                          _loadInitialData();
                          messenger.showSnackBar(
                            SnackBar(
                              content: Text(
                                'تم تحديث تاريخ الصلاحية بنجاح إلى: ${normalizedDate.isEmpty ? "بدون أجل" : normalizedDate}',
                                style: GoogleFonts.cairo(),
                              ),
                              backgroundColor: AppTheme.accentGreen,
                              duration: const Duration(seconds: 2),
                            ),
                          );
                        },
                        icon: const Icon(Icons.check_circle_rounded),
                        label: Text('حفظ التاريخ', style: GoogleFonts.cairo(fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ============ 6. IMPROVED ADD/EDIT FULL PRODUCT MODAL ============
  void _showProductDialog({Map<String, dynamic>? product}) {
    final isEdit = product != null;
    final barcodeCtrl = TextEditingController(text: product?['BARCODE']?.toString() ?? '');
    final nameCtrl = TextEditingController(text: product?['NOM']?.toString() ?? '');
    final priceCtrl = TextEditingController(text: (product?['PRIXdeVENTE'] ?? '').toString());
    final buyPriceCtrl = TextEditingController(text: (product?['PRIXdACHAT'] ?? '').toString());
    final qtyCtrl = TextEditingController(text: (product?['QUANTITE'] ?? '').toString());
    final boxPriceCtrl = TextEditingController(text: (product?['PRIXdeGROS'] ?? '').toString());
    final boxBuyPriceCtrl = TextEditingController(text: (product?['PRIXdACHAT_GROS'] ?? '').toString());
    final boxQtyCtrl = TextEditingController(text: (product?['QUANTITE_GROS'] ?? '').toString());
    final classCtrl = TextEditingController(text: product?['CLASSE']?.toString() ?? '');

    String initialExpiry = (product?['DATEdEXPIRATION'] ?? '').toString().trim();
    final parsedInit = DatabaseService.parseFlexibleDate(initialExpiry);
    if (parsedInit != null) {
      initialExpiry = DatabaseService.formatStandardDate(parsedInit);
    }
    final expiryCtrl = TextEditingController(text: initialExpiry);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final ctrl in [
        barcodeCtrl,
        nameCtrl,
        priceCtrl,
        buyPriceCtrl,
        qtyCtrl,
        boxPriceCtrl,
        boxBuyPriceCtrl,
        boxQtyCtrl,
        classCtrl,
        expiryCtrl,
      ]) {
        ctrl.selection = TextSelection.fromPosition(
          TextPosition(offset: ctrl.text.length),
        );
      }
    });

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          final unitSell = double.tryParse(priceCtrl.text.trim()) ?? 0;
          final unitBuy = double.tryParse(buyPriceCtrl.text.trim()) ?? 0;
          final unitQty = double.tryParse(qtyCtrl.text.trim()) ?? 0;
          final boxSell = double.tryParse(boxPriceCtrl.text.trim()) ?? 0;
          final boxBuy = double.tryParse(boxBuyPriceCtrl.text.trim()) ?? 0;
          final boxQty = double.tryParse(boxQtyCtrl.text.trim()) ?? 0;

          final dialogCapital = (unitQty * unitBuy) + (boxQty * boxBuy);
          final dialogExpectedRev = (unitQty * unitSell) + (boxQty * boxSell);
          final dialogProfit = dialogExpectedRev - dialogCapital;

          return Dialog(
            backgroundColor: AppTheme.getCardDark(_isDark),
            insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: 860,
                maxHeight: MediaQuery.of(ctx).size.height * 0.92,
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: (_isDark ? AppTheme.accentGreen : const Color(0xFF00C853)).withAlpha(20),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              isEdit ? Icons.edit_note_rounded : Icons.add_box_rounded,
                              color: _isDark ? AppTheme.accentGreen : const Color(0xFF00C853),
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            isEdit ? 'تعديل بيانات المنتج' : 'إضافة منتج جديد للمحل',
                            style: GoogleFonts.cairo(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.getTextPrimary(_isDark),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // Row 1: Name, Barcode, Category
                      Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: _buildFormField('اسم المنتج *', nameCtrl, Icons.label_outline, dense: true),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 2,
                            child: _buildFormField('رمز الباركود *', barcodeCtrl, Icons.qr_code, dense: true),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 2,
                            child: _buildFormField('الصنف / الفئة', classCtrl, Icons.category_outlined, dense: true),
                          ),
                        ],
                      ),
                      if (_classes.isNotEmpty) ...[
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: _classes.take(8).map((c) => Padding(
                                padding: const EdgeInsets.only(left: 6),
                                child: InkWell(
                                  onTap: () {
                                    classCtrl.text = c;
                                    classCtrl.selection = TextSelection.fromPosition(
                                      TextPosition(offset: c.length),
                                    );
                                    setDialogState(() {});
                                  },
                                  borderRadius: BorderRadius.circular(8),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: AppTheme.accentBlue.withAlpha(15),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(color: AppTheme.accentBlue.withAlpha(30)),
                                    ),
                                    child: Text(c, style: GoogleFonts.cairo(color: AppTheme.accentBlue, fontSize: 10.5)),
                                  ),
                                ),
                              )).toList(),
                            ),
                          ),
                        ),
                      ],

                      // Unit Section (Sell price, Buy price, Quantity)
                      Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.fromLTRB(10, 7, 10, 2),
                        decoration: BoxDecoration(
                          color: (_isDark ? AppTheme.accentGreen : const Color(0xFF00C853)).withAlpha(10),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: (_isDark ? AppTheme.accentGreen : const Color(0xFF00C853)).withAlpha(45),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'بيانات الوحدة (التجزئة)',
                              style: GoogleFonts.cairo(
                                color: _isDark ? AppTheme.accentGreen : const Color(0xFF00C853),
                                fontWeight: FontWeight.bold,
                                fontSize: 11.5,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Expanded(
                                  child: _buildFormField(
                                    'سعر بيع الوحدة (دج) *',
                                    priceCtrl,
                                    Icons.sell_outlined,
                                    isNumber: true,
                                    dense: true,
                                    onChanged: (_) => setDialogState(() {}),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: _buildFormField(
                                    'سعر شراء الوحدة (دج)',
                                    buyPriceCtrl,
                                    Icons.shopping_cart_outlined,
                                    isNumber: true,
                                    dense: true,
                                    onChanged: (_) => setDialogState(() {}),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: _buildFormField(
                                    'كمية الوحدة',
                                    qtyCtrl,
                                    Icons.numbers_rounded,
                                    isNumber: true,
                                    dense: true,
                                    onChanged: (_) => setDialogState(() {}),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),

                      // Box Section (Sell price, Buy price, Quantity)
                      Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.fromLTRB(10, 7, 10, 2),
                        decoration: BoxDecoration(
                          color: (_isDark ? AppTheme.accentCyan : AppTheme.accentBlue).withAlpha(10),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: (_isDark ? AppTheme.accentCyan : AppTheme.accentBlue).withAlpha(45),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'بيانات العلبة (الجملة)',
                              style: GoogleFonts.cairo(
                                color: _isDark ? AppTheme.accentCyan : AppTheme.accentBlue,
                                fontWeight: FontWeight.bold,
                                fontSize: 11.5,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Expanded(
                                  child: _buildFormField(
                                    'سعر بيع العلبة (دج)',
                                    boxPriceCtrl,
                                    Icons.inventory_2_outlined,
                                    isNumber: true,
                                    dense: true,
                                    onChanged: (_) => setDialogState(() {}),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: _buildFormField(
                                    'سعر شراء العلبة (دج)',
                                    boxBuyPriceCtrl,
                                    Icons.local_shipping_outlined,
                                    isNumber: true,
                                    dense: true,
                                    onChanged: (_) => setDialogState(() {}),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: _buildFormField(
                                    'كمية العلبة',
                                    boxQtyCtrl,
                                    Icons.layers_outlined,
                                    isNumber: true,
                                    dense: true,
                                    onChanged: (_) => setDialogState(() {}),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),

                      // Dedicated DatePicker / Calendar Grid View for Expiry Date
                      _buildExpiryDatePickerField(ctx, expiryCtrl, setDialogState),

                      // Bottom Bar: Live Financial Preview + Action Buttons
                      Row(
                        children: [
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                              decoration: BoxDecoration(
                                color: AppTheme.getPrimaryDark(_isDark),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: AppTheme.accentOrange.withAlpha(60)),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text('رأس مال المنتج', style: GoogleFonts.cairo(color: AppTheme.getTextMuted(_isDark), fontSize: 10)),
                                        Text(
                                          '${_formatMoney(dialogCapital)} دج',
                                          style: GoogleFonts.cairo(color: AppTheme.accentOrange, fontWeight: FontWeight.bold, fontSize: 13.5, height: 1.15),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text('المتوقع عند البيع', style: GoogleFonts.cairo(color: AppTheme.getTextMuted(_isDark), fontSize: 10)),
                                        Text(
                                          '${_formatMoney(dialogExpectedRev)} دج',
                                          style: GoogleFonts.cairo(
                                            color: _isDark ? AppTheme.accentGreen : const Color(0xFF00C853),
                                            fontWeight: FontWeight.bold,
                                            fontSize: 13.5,
                                            height: 1.15,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text('الربح المتوقع', style: GoogleFonts.cairo(color: AppTheme.getTextMuted(_isDark), fontSize: 10)),
                                        Text(
                                          '${_formatMoney(dialogProfit)} دج',
                                          style: GoogleFonts.cairo(
                                            color: dialogProfit >= 0 ? AppTheme.accentGold : AppTheme.accentRed,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 13.5,
                                            height: 1.15,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          OutlinedButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: Text('إلغاء', style: GoogleFonts.cairo()),
                          ),
                          const SizedBox(width: 8),
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _isDark ? AppTheme.accentGreen : const Color(0xFF00C853),
                              foregroundColor: _isDark ? Colors.black : Colors.white,
                            ),
                            onPressed: () async {
                              if (nameCtrl.text.trim().isEmpty) return;

                              final rawExpiry = expiryCtrl.text.trim();
                              String normalizedExpiry = rawExpiry;
                              if (rawExpiry.isNotEmpty) {
                                final parsedExp = DatabaseService.parseFlexibleDate(rawExpiry);
                                if (parsedExp != null) {
                                  normalizedExpiry = DatabaseService.formatStandardDate(parsedExp);
                                }
                              }

                              final parsedUnitQty = int.tryParse(qtyCtrl.text.trim()) ??
                                  (double.tryParse(qtyCtrl.text.trim())?.round() ?? 0);
                              final parsedBoxQty = int.tryParse(boxQtyCtrl.text.trim()) ??
                                  (double.tryParse(boxQtyCtrl.text.trim())?.round() ?? 0);

                              final data = {
                                'BARCODE': barcodeCtrl.text.trim(),
                                'NOM': nameCtrl.text.trim(),
                                'PRIXdeVENTE': double.tryParse(priceCtrl.text.trim()) ?? 0,
                                'PRIXdACHAT': double.tryParse(buyPriceCtrl.text.trim()) ?? 0,
                                'QUANTITE': parsedUnitQty,
                                'PRIXdeGROS': double.tryParse(boxPriceCtrl.text.trim()) ?? 0,
                                'PRIXdACHAT_GROS': double.tryParse(boxBuyPriceCtrl.text.trim()) ?? 0,
                                'QUANTITE_GROS': parsedBoxQty,
                                'CLASSE': classCtrl.text.trim(),
                                'DATEdEXPIRATION': normalizedExpiry,
                              };

                              if (isEdit) {
                                await _db.updateProduct(product['ID'], data);
                              } else {
                                await _db.insertProduct(data);
                              }
                              if (ctx.mounted) Navigator.pop(ctx);
                              _loadInitialData();
                            },
                            icon: Icon(isEdit ? Icons.save_rounded : Icons.add_rounded),
                            label: Text(
                              isEdit ? 'حفظ التعديلات' : 'إضافة المنتج',
                              style: GoogleFonts.cairo(fontWeight: FontWeight.bold),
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
        },
      ),
    );
  }

  // ============ 7. EXPIRY DATE PICKER WIDGET FOR DIALOG ============
  Widget _buildExpiryDatePickerField(
    BuildContext ctx,
    TextEditingController expiryCtrl,
    void Function(void Function()) setDialogState,
  ) {
    final parsed = DatabaseService.parseFlexibleDate(expiryCtrl.text);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    int? daysDiff;
    String statusText = 'بدون تاريخ صلاحية (دائم)';
    Color statusColor = AppTheme.getTextMuted(_isDark);
    IconData statusIcon = Icons.all_inclusive_rounded;

    if (parsed != null) {
      daysDiff = parsed.difference(today).inDays;
      if (daysDiff < 0) {
        statusText = '🔴 منتهي الصلاحية منذ ${-daysDiff} يوم!';
        statusColor = AppTheme.accentRed;
        statusIcon = Icons.dangerous_rounded;
      } else if (daysDiff <= 3) {
        statusText = daysDiff == 0
            ? '🔴 ينتهي اليوم! (حرج)'
            : (daysDiff == 1 ? '🔴 ينتهي غداً! (حرج)' : '🔴 ينتهي خلال $daysDiff أيام (1-3 أيام حرج)');
        statusColor = AppTheme.accentRed;
        statusIcon = Icons.error_rounded;
      } else if (daysDiff <= 5) {
        statusText = '🟠 ينتهي خلال $daysDiff أيام (3-5 أيام تحذير)';
        statusColor = AppTheme.accentOrange;
        statusIcon = Icons.warning_amber_rounded;
      } else if (daysDiff <= 8) {
        statusText = '🟣 ينتهي خلال $daysDiff أيام (5-8 أيام سريع التلف)';
        statusColor = AppTheme.accentPurple;
        statusIcon = Icons.info_rounded;
      } else if (daysDiff <= 30) {
        statusText = '🟡 ينتهي خلال $daysDiff يوم (هذا الشهر)';
        statusColor = AppTheme.accentGold;
        statusIcon = Icons.timer_rounded;
      } else {
        final months = (daysDiff / 30).floor();
        final years = (daysDiff / 365).floor();
        final durationStr = daysDiff < 60
            ? '$daysDiff يوم'
            : (years >= 1 ? '$years سنة و ${(daysDiff % 365) ~/ 30} شهر' : '$months أشهر');
        statusText = '🟢 صالح (متبقي $durationStr)';
        statusColor = _isDark ? AppTheme.accentGreen : const Color(0xFF00C853);
        statusIcon = Icons.check_circle_outline_rounded;
      }
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: AppTheme.getPrimaryDark(_isDark),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: parsed != null ? statusColor.withAlpha(90) : AppTheme.getTextMuted(_isDark).withAlpha(45),
          width: parsed != null ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.event_available_rounded, size: 17, color: statusColor),
              const SizedBox(width: 6),
              Text(
                'تاريخ نهاية الصلاحية',
                style: GoogleFonts.cairo(
                  color: AppTheme.getTextPrimary(_isDark),
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: statusColor.withAlpha(20),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: statusColor.withAlpha(50)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(statusIcon, size: 12, color: statusColor),
                    const SizedBox(width: 4),
                    Text(
                      statusText,
                      style: GoogleFonts.cairo(
                        color: statusColor,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: expiryCtrl,
                  style: GoogleFonts.cairo(
                    color: AppTheme.getTextPrimary(_isDark),
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.0,
                  ),
                  enableInteractiveSelection: true,
                  mouseCursor: SystemMouseCursors.text,
                  onChanged: (_) => setDialogState(() {}),
                  decoration: InputDecoration(
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                    labelText: 'التاريخ بصيغة (يوم/شهر/سنة)',
                    labelStyle: TextStyle(color: AppTheme.getTextSecondary(_isDark), fontSize: 11.5),
                    hintText: 'مثال: 31/12/2026',
                    hintStyle: TextStyle(color: AppTheme.getTextMuted(_isDark), fontSize: 11.5),
                    filled: true,
                    fillColor: AppTheme.getCardDark(_isDark),
                    prefixIcon: Icon(Icons.date_range_rounded, color: statusColor, size: 18),
                    suffixIcon: expiryCtrl.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 16),
                            tooltip: 'مسح التاريخ',
                            onPressed: () {
                              expiryCtrl.clear();
                              setDialogState(() {});
                            },
                          )
                        : null,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.accentBlue.withAlpha(25),
                  foregroundColor: AppTheme.accentBlue,
                  elevation: 0,
                  side: const BorderSide(color: AppTheme.accentBlue, width: 1.2),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                icon: const Icon(Icons.calendar_month_rounded, size: 18),
                label: Text(
                  'التقويم',
                  style: GoogleFonts.cairo(fontWeight: FontWeight.bold, fontSize: 11.5),
                ),
                onPressed: () async {
                  final initial = parsed ?? DateTime.now().add(const Duration(days: 30));
                  final picked = await showDatePicker(
                    context: ctx,
                    initialDate: initial,
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2045),
                    locale: const Locale('ar'),
                    helpText: 'اختر تاريخ نهاية الصلاحية',
                    cancelText: 'إلغاء',
                    confirmText: 'تأكيد التاريخ',
                  );

                  if (picked != null) {
                    expiryCtrl.text = DatabaseService.formatStandardDate(picked);
                    setDialogState(() {});
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'خيارات سريعة للأجل:',
            style: GoogleFonts.cairo(
              color: AppTheme.getTextMuted(_isDark),
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 5),

          Wrap(
            spacing: 5,
            runSpacing: 5,
            children: [
              _buildQuickDateChip(expiryCtrl, '+1 يوم 🔴', 1, AppTheme.accentRed, setDialogState),
              _buildQuickDateChip(expiryCtrl, '+2 يومين 🔴', 2, AppTheme.accentRed, setDialogState),
              _buildQuickDateChip(expiryCtrl, '+3 أيام (حرج) 🔴', 3, AppTheme.accentRed, setDialogState),
              _buildQuickDateChip(expiryCtrl, '+4 أيام 🟠', 4, AppTheme.accentOrange, setDialogState),
              _buildQuickDateChip(expiryCtrl, '+5 أيام (تحذير) 🟠', 5, AppTheme.accentOrange, setDialogState),
              _buildQuickDateChip(expiryCtrl, '+7 أيام (أسبوع) 🟣', 7, AppTheme.accentPurple, setDialogState),
              _buildQuickDateChip(expiryCtrl, '+8 أيام 🟣', 8, AppTheme.accentPurple, setDialogState),
              _buildQuickDateChip(expiryCtrl, '+10 أيام', 10, AppTheme.accentGold, setDialogState),
              _buildQuickDateChip(expiryCtrl, '+15 يوم', 15, AppTheme.accentGold, setDialogState),
              _buildQuickDateChip(expiryCtrl, '+شهر (30 يوم)', 30, null, setDialogState),
              _buildQuickDateChip(expiryCtrl, '+شهرين', 60, null, setDialogState),
              _buildQuickDateChip(expiryCtrl, '+3 أشهر', 90, null, setDialogState),
              _buildQuickDateChip(expiryCtrl, '+6 أشهر', 180, null, setDialogState),
              _buildQuickDateChip(expiryCtrl, '+سنة', 365, null, setDialogState),
              _buildQuickDateChip(expiryCtrl, '+سنتين', 730, null, setDialogState),
              _buildQuickDateChip(expiryCtrl, 'دائم / بدون أجل', null, null, setDialogState),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQuickDateChip(
    TextEditingController controller,
    String label,
    int? daysToAdd,
    Color? chipColor,
    void Function(void Function()) setDialogState,
  ) {
    return InkWell(
      onTap: () {
        if (daysToAdd == null) {
          controller.clear();
        } else {
          final targetDate = DateTime.now().add(Duration(days: daysToAdd));
          controller.text = DatabaseService.formatStandardDate(targetDate);
        }
        setDialogState(() {});
      },
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: (chipColor ?? AppTheme.accentBlue).withAlpha(18),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: (chipColor ?? AppTheme.accentBlue).withAlpha(45),
            width: 1,
          ),
        ),
        child: Text(
          label,
          style: GoogleFonts.cairo(
            color: chipColor ?? (_isDark ? Colors.white70 : Colors.black87),
            fontSize: 10.5,
            fontWeight: chipColor != null ? FontWeight.bold : FontWeight.w500,
          ),
        ),
      ),
    );
  }

  Widget _buildFormField(
    String label,
    TextEditingController ctrl,
    IconData icon, {
    bool isNumber = false,
    bool dense = false,
    ValueChanged<String>? onChanged,
  }) {
    return Padding(
      padding: EdgeInsets.only(bottom: dense ? 8 : 12),
      child: TextField(
        controller: ctrl,
        onChanged: onChanged,
        keyboardType: isNumber ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
        style: GoogleFonts.cairo(
          color: AppTheme.getTextPrimary(_isDark),
          fontSize: dense ? 13 : 14,
        ),
        decoration: InputDecoration(
          isDense: dense,
          contentPadding: dense
              ? const EdgeInsets.symmetric(horizontal: 10, vertical: 10)
              : null,
          labelText: label,
          labelStyle: TextStyle(
            color: AppTheme.getTextSecondary(_isDark),
            fontSize: dense ? 11.5 : 12.5,
          ),
          prefixIcon: Icon(icon, color: AppTheme.accentBlue, size: dense ? 18 : 20),
          filled: true,
          fillColor: AppTheme.getPrimaryDark(_isDark),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        ),
      ),
    );
  }

  void _confirmDelete(Map<String, dynamic> product) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.getCardDark(_isDark),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.warning_amber_rounded, color: AppTheme.accentRed),
            const SizedBox(width: 8),
            Text('تأكيد الحذف', style: GoogleFonts.cairo(fontWeight: FontWeight.bold, color: AppTheme.getTextPrimary(_isDark))),
          ],
        ),
        content: Text(
          'هل أنت متأكد من حذف المنتج "${product['NOM']}"؟\nلا يمكن التراجع عن هذا الإجراء.',
          style: GoogleFonts.cairo(color: AppTheme.getTextPrimary(_isDark)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('إلغاء', style: GoogleFonts.cairo(color: AppTheme.getTextMuted(_isDark))),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentRed),
            onPressed: () async {
              await _db.deleteProduct(product['ID']);
              if (ctx.mounted) Navigator.pop(ctx);
              _loadInitialData();
            },
            child: Text('حذف نهائي', style: GoogleFonts.cairo(fontWeight: FontWeight.bold, color: Colors.white)),
          ),
        ],
      ),
    );
  }
}
