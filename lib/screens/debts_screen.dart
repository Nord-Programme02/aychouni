import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:google_fonts/google_fonts.dart';
import '../theme/app_theme.dart';
import '../services/database_service.dart';

class DebtsScreen extends StatefulWidget {
  final bool isDark;
  const DebtsScreen({super.key, required this.isDark});

  @override
  State<DebtsScreen> createState() => _DebtsScreenState();
}

class _DebtsScreenState extends State<DebtsScreen> {
  final DatabaseService _db = DatabaseService.instance;
  final TextEditingController _searchController = TextEditingController();

  List<Map<String, dynamic>> _customers = [];
  List<Map<String, dynamic>> _upcomingPayments = [];
  Map<String, double> _overallStats = {'totalDebt': 0, 'indebtedCount': 0, 'allCount': 0, 'totalPaid': 0};
  String _filterStatus = 'all'; // 'all', 'indebted', 'cleared'
  bool _isLoading = true;

  bool get _isDark => widget.isDark;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final customers = await _db.getAllDebts(
        searchQuery: _searchController.text,
        filterStatus: _filterStatus,
      );
      final upcoming = await _db.getDebtsWithUpcomingPayments();
      final stats = await _db.getDebtOverallStats();

      if (mounted) {
        setState(() {
          _customers = customers;
          _upcomingPayments = upcoming;
          _overallStats = stats;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Error loading debts: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.getPrimaryDark(_isDark),
      body: Column(
        children: [
          _buildOverallStatsHeader(),
          _buildSearchAndFilterBar(),
          if (_upcomingPayments.isNotEmpty) _buildUpcomingPaymentsAlert(),
          Expanded(child: _buildCustomersList()),
        ],
      ),
      floatingActionButton: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Add Customer Profile Button
          FloatingActionButton.extended(
            heroTag: 'add_cust',
            backgroundColor: AppTheme.accentBlue,
            onPressed: () => _showAddCustomerDialog(),
            icon: const Icon(Icons.person_add_rounded, color: Colors.white),
            label: Text('إضافة عميل جديد', style: GoogleFonts.cairo(fontWeight: FontWeight.bold, color: Colors.white)),
          ),
          const SizedBox(width: 12),

          // Add New Debt to Existing Customer
          FloatingActionButton.extended(
            heroTag: 'add_debt',
            backgroundColor: _isDark ? AppTheme.accentGreen : const Color(0xFF00C853),
            onPressed: () => _showAddDebtDialog(),
            icon: Icon(Icons.post_add_rounded, color: _isDark ? Colors.black : Colors.white),
            label: Text('تسجيل دين جديد', style: GoogleFonts.cairo(fontWeight: FontWeight.bold, color: _isDark ? Colors.black : Colors.white)),
          ),
          const SizedBox(width: 12),

          // Payment FAB - moved from row actions
          FloatingActionButton.extended(
            heroTag: 'add_payment',
            backgroundColor: AppTheme.accentGold,
            onPressed: () => _showPaymentPickerDialog(),
            icon: const Icon(Icons.payments_rounded, color: Colors.black),
            label: Text('تسجيل تسديد / دفعة', style: GoogleFonts.cairo(fontWeight: FontWeight.bold, color: Colors.black)),
          ),
        ],
      ),
    );
  }

  // ============ GRAND TOTAL & OVERALL STATS HEADER ============
  Widget _buildOverallStatsHeader() {
    final grandTotal = _overallStats['totalDebt'] ?? 0;
    final indebtedCount = (_overallStats['indebtedCount'] ?? 0).toInt();
    final allCount = (_overallStats['allCount'] ?? 0).toInt();
    final totalPaid = _overallStats['totalPaid'] ?? 0;

    return Container(
      margin: const EdgeInsets.fromLTRB(20, 14, 20, 8),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: _isDark
              ? [const Color(0xFF1E2D42), const Color(0xFF162438)]
              : [const Color(0xFFFFFFFF), const Color(0xFFF5F7FA)],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.accentBlue.withAlpha(60), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(40),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Grand Total Debt
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.accentRed.withAlpha(20),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppTheme.accentRed.withAlpha(50)),
                ),
                child: const Icon(Icons.account_balance_wallet_rounded, color: AppTheme.accentRed, size: 30),
              ),
              const SizedBox(width: 16),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'إجمالي الديون المستحقة لكل العملاء',
                    style: GoogleFonts.cairo(color: AppTheme.getTextSecondary(_isDark), fontSize: 13),
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        grandTotal.toStringAsFixed(0),
                        style: GoogleFonts.cairo(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.accentRed,
                          shadows: _isDark
                              ? [Shadow(color: AppTheme.accentRed.withAlpha(120), blurRadius: 12)]
                              : [],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text('دج', style: GoogleFonts.cairo(fontSize: 16, color: AppTheme.accentRed)),
                    ],
                  ),
                ],
              ),
            ],
          ),

          // Total Collected / Paid
          if (totalPaid > 0)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'إجمالي المدفوعات المسددة',
                  style: GoogleFonts.cairo(color: AppTheme.getTextSecondary(_isDark), fontSize: 13),
                ),
                Text(
                  '${totalPaid.toStringAsFixed(0)} دج',
                  style: GoogleFonts.cairo(fontSize: 20, fontWeight: FontWeight.bold, color: _isDark ? AppTheme.accentGreen : const Color(0xFF00C853)),
                ),
              ],
            ),

          // Customers Counts
          Row(
            children: [
              _buildMetricPill('العملاء المدينين', '$indebtedCount', AppTheme.accentOrange),
              const SizedBox(width: 10),
              _buildMetricPill('إجمالي العملاء', '$allCount', AppTheme.accentBlue),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMetricPill(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: color.withAlpha(15),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withAlpha(40)),
      ),
      child: Column(
        children: [
          Text(value, style: GoogleFonts.cairo(fontSize: 18, fontWeight: FontWeight.bold, color: color)),
          Text(label, style: GoogleFonts.cairo(fontSize: 11, color: AppTheme.getTextMuted(_isDark))),
        ],
      ),
    );
  }

  Widget _buildSearchAndFilterBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
      child: Row(
        children: [
          // Search Field
          Expanded(
            flex: 3,
            child: TextField(
              controller: _searchController,
              onChanged: (_) => _loadData(),
              style: GoogleFonts.cairo(color: AppTheme.getTextPrimary(_isDark)),
              decoration: InputDecoration(
                hintText: 'بحث باسم العميل أو رقم الهاتف...',
                hintStyle: TextStyle(color: AppTheme.getTextMuted(_isDark)),
                filled: true,
                fillColor: AppTheme.getCardDark(_isDark),
                prefixIcon: const Icon(Icons.search, color: AppTheme.accentBlue),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: Icon(Icons.clear, color: AppTheme.getTextMuted(_isDark)),
                        onPressed: () {
                          _searchController.clear();
                          _loadData();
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
          const SizedBox(width: 12),

          // Filter Segmented Buttons
          _buildFilterChip('all', 'الكل'),
          const SizedBox(width: 6),
          _buildFilterChip('indebted', 'عليهم ديون'),
          const SizedBox(width: 6),
          _buildFilterChip('cleared', 'مسددين بالكامل'),
          const SizedBox(width: 10),

          // Refresh Button
          IconButton(
            icon: Icon(Icons.refresh_rounded, color: _isDark ? AppTheme.accentGreen : const Color(0xFF00C853)),
            tooltip: 'تحديث الديون من القاعدة',
            onPressed: _loadData,
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String status, String label) {
    final isSelected = _filterStatus == status;
    return ChoiceChip(
      label: Text(label, style: GoogleFonts.cairo(
        fontSize: 12,
        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
        color: isSelected ? AppTheme.accentBlue : AppTheme.getTextSecondary(_isDark),
      )),
      selected: isSelected,
      selectedColor: AppTheme.accentBlue.withAlpha(40),
      backgroundColor: AppTheme.getCardDark(_isDark),
      side: BorderSide(color: isSelected ? AppTheme.accentBlue : AppTheme.getTextMuted(_isDark).withAlpha(40)),
      onSelected: (val) {
        if (val) {
          setState(() => _filterStatus = status);
          _loadData();
        }
      },
    );
  }

  Widget _buildUpcomingPaymentsAlert() {
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 4, 20, 8),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.accentOrange.withAlpha(20),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.accentOrange.withAlpha(60)),
      ),
      child: Row(
        children: [
          const Icon(Icons.notifications_active_rounded, color: AppTheme.accentOrange, size: 20),
          const SizedBox(width: 10),
          Text(
            'تنبيه مواعيد الدفع الشهرية:',
            style: GoogleFonts.cairo(color: AppTheme.accentOrange, fontWeight: FontWeight.bold, fontSize: 13),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _upcomingPayments.map((d) {
                  return Padding(
                    padding: const EdgeInsets.only(left: 12),
                    child: ActionChip(
                      avatar: const Icon(Icons.person, size: 14, color: AppTheme.accentOrange),
                      label: Text('${d['Name']} (${d['Amount'] ?? 0} دج) - يوم ${d['Dateofpay']}', style: GoogleFonts.cairo(fontSize: 12)),
                      backgroundColor: AppTheme.getCardDark(_isDark),
                      onPressed: () => _showCustomerStatementDialog(d),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCustomersList() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator(color: AppTheme.accentBlue));
    }

    if (_customers.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.people_outline_rounded, size: 64, color: AppTheme.getTextMuted(_isDark).withAlpha(100)),
            const SizedBox(height: 16),
            Text('لا يوجد عملاء مطابقين', style: GoogleFonts.cairo(color: AppTheme.getTextMuted(_isDark), fontSize: 18)),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 80),
      itemCount: _customers.length,
      itemBuilder: (context, index) {
        final cust = _customers[index];
        final name = cust['Name']?.toString() ?? 'بدون اسم';
        final phone = cust['Namber']?.toString() ?? '';
        final payDay = cust['Dateofpay']?.toString() ?? '';
        final amount = (cust['Amount'] as num?)?.toDouble() ?? 0;
        final hasDebt = amount > 0;

        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          decoration: BoxDecoration(
            color: AppTheme.getCardDark(_isDark),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: hasDebt ? AppTheme.accentRed.withAlpha(60) : (_isDark ? AppTheme.accentGreen : const Color(0xFF00C853)).withAlpha(40),
            ),
          ),
          child: InkWell(
            onTap: () => _showCustomerStatementDialog(cust),
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: hasDebt ? AppTheme.accentRed.withAlpha(20) : (_isDark ? AppTheme.accentGreen : const Color(0xFF00C853)).withAlpha(20),
                    child: Text(
                      name.isNotEmpty ? name[0] : '؟',
                      style: GoogleFonts.cairo(
                        color: hasDebt ? AppTheme.accentRed : (_isDark ? AppTheme.accentGreen : const Color(0xFF00C853)),
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                name,
                                style: GoogleFonts.cairo(
                                  color: AppTheme.getTextPrimary(_isDark),
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                            if (!hasDebt)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: (_isDark ? AppTheme.accentGreen : const Color(0xFF00C853)).withAlpha(20),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text('خالص / مسدد', style: GoogleFonts.cairo(color: _isDark ? AppTheme.accentGreen : const Color(0xFF00C853), fontSize: 11)),
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            if (phone.isNotEmpty) ...[
                              Icon(Icons.phone, size: 13, color: AppTheme.getTextMuted(_isDark).withAlpha(160)),
                              const SizedBox(width: 4),
                              Text(phone, style: GoogleFonts.sourceCodePro(color: AppTheme.getTextSecondary(_isDark), fontSize: 12)),
                              const SizedBox(width: 14),
                            ],
                            if (payDay.isNotEmpty) ...[
                              Icon(Icons.calendar_today, size: 12, color: AppTheme.getTextMuted(_isDark).withAlpha(160)),
                              const SizedBox(width: 4),
                              Text('يوم الدفع: $payDay', style: GoogleFonts.cairo(color: AppTheme.getTextMuted(_isDark), fontSize: 11)),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Debt Amount Pill
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                        decoration: BoxDecoration(
                          color: hasDebt ? AppTheme.accentRed.withAlpha(20) : AppTheme.getCardDarkHover(_isDark),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: hasDebt ? AppTheme.accentRed.withAlpha(80) : AppTheme.getTextMuted(_isDark).withAlpha(40),
                            width: 1.5,
                          ),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              '${amount.toStringAsFixed(0)} دج',
                              style: GoogleFonts.cairo(
                                color: hasDebt ? AppTheme.accentRed : AppTheme.getTextSecondary(_isDark),
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                                height: 1.1,
                              ),
                            ),
                            Text('الدين الإجمالي', style: GoogleFonts.cairo(color: AppTheme.getTextMuted(_isDark), fontSize: 10)),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),

                      // Statement of Account Button
                      IconButton(
                        icon: const Icon(Icons.receipt_long_rounded, color: AppTheme.accentBlue),
                        tooltip: 'كشف حساب وحركات الديون',
                        onPressed: () => _showCustomerStatementDialog(cust),
                      ),

                      // More Menu
                      PopupMenuButton<String>(
                        color: AppTheme.getCardDark(_isDark),
                        icon: Icon(Icons.more_vert, color: AppTheme.getTextMuted(_isDark)),
                        onSelected: (action) {
                          if (action == 'edit') {
                            _showAddCustomerDialog(customer: cust);
                          } else if (action == 'delete') {
                            _confirmDeleteCustomer(cust);
                          }
                        },
                        itemBuilder: (context) => [
                          PopupMenuItem(
                            value: 'edit',
                            child: Row(
                              children: [
                                const Icon(Icons.edit, size: 18, color: AppTheme.accentBlue),
                                const SizedBox(width: 8),
                                Text('تعديل البيانات', style: GoogleFonts.cairo(color: AppTheme.getTextPrimary(_isDark))),
                              ],
                            ),
                          ),
                          PopupMenuItem(
                            value: 'delete',
                            child: Row(
                              children: [
                                const Icon(Icons.delete, size: 18, color: AppTheme.accentRed),
                                const SizedBox(width: 8),
                                Text('حذف العميل', style: GoogleFonts.cairo(color: AppTheme.getTextPrimary(_isDark))),
                              ],
                            ),
                          ),
                        ],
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

  // ============ PAYMENT PICKER DIALOG (FAB) - choose customer first ============
  void _showPaymentPickerDialog() async {
    // Load indebted customers
    final indebtedCustomers = await _db.getAllDebts(filterStatus: 'indebted');

    if (!mounted) return;

    if (indebtedCustomers.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('لا يوجد عملاء عليهم ديون لتسديدها', style: GoogleFonts.cairo()),
          backgroundColor: AppTheme.getCardDark(_isDark),
        ),
      );
      return;
    }

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: AppTheme.getCardDark(_isDark),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Container(
          width: 500,
          constraints: const BoxConstraints(maxHeight: 520),
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppTheme.accentGold.withAlpha(20),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.payments_rounded, color: AppTheme.accentGold, size: 24),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    'اختر العميل لتسجيل دفعة / تسديد',
                    style: GoogleFonts.cairo(fontSize: 18, fontWeight: FontWeight.bold, color: AppTheme.getTextPrimary(_isDark)),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: indebtedCustomers.length,
                  itemBuilder: (context, index) {
                    final cust = indebtedCustomers[index];
                    final name = cust['Name']?.toString() ?? '';
                    final amount = (cust['Amount'] as num?)?.toDouble() ?? 0;

                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      decoration: BoxDecoration(
                        color: AppTheme.getPrimaryDark(_isDark),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppTheme.accentRed.withAlpha(40)),
                      ),
                      child: ListTile(
                        onTap: () {
                          Navigator.pop(ctx);
                          _showPaymentDialog(customer: cust);
                        },
                        leading: CircleAvatar(
                          backgroundColor: AppTheme.accentRed.withAlpha(20),
                          child: Text(
                            name.isNotEmpty ? name[0] : '؟',
                            style: GoogleFonts.cairo(color: AppTheme.accentRed, fontWeight: FontWeight.bold),
                          ),
                        ),
                        title: Text(name, style: GoogleFonts.cairo(color: AppTheme.getTextPrimary(_isDark), fontWeight: FontWeight.bold)),
                        trailing: Text(
                          '${amount.toStringAsFixed(0)} دج',
                          style: GoogleFonts.cairo(color: AppTheme.accentRed, fontWeight: FontWeight.bold, fontSize: 14),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text('إلغاء', style: GoogleFonts.cairo()),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ============ 1. ADD / EDIT CUSTOMER PROFILE ============
  void _showAddCustomerDialog({Map<String, dynamic>? customer}) {
    final isEdit = customer != null;
    final nameCtrl = TextEditingController(text: customer?['Name']?.toString() ?? '');
    final phoneCtrl = TextEditingController(text: customer?['Namber']?.toString() ?? '');
    final payDayCtrl = TextEditingController(text: customer?['Dateofpay']?.toString() ?? '');

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: AppTheme.getCardDark(_isDark),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Container(
          width: 460,
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    isEdit ? Icons.edit_rounded : Icons.person_add_alt_1_rounded,
                    color: AppTheme.accentBlue,
                  ),
                  const SizedBox(width: 10),
                  Text(
                    isEdit ? 'تعديل بيانات العميل' : 'إضافة عميل جديد',
                    style: GoogleFonts.cairo(fontSize: 20, fontWeight: FontWeight.bold, color: AppTheme.getTextPrimary(_isDark)),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              _buildDialogField('اسم العميل *', nameCtrl, Icons.person_outline),
              _buildDialogField('رقم الهاتف', phoneCtrl, Icons.phone_outlined),
              _buildDialogField('يوم الدفع المعتاد من كل شهر (مثلاً: 15/05/2026 أو يوم 15)', payDayCtrl, Icons.calendar_today_outlined),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: Text('إلغاء', style: GoogleFonts.cairo()),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentBlue),
                    onPressed: () async {
                      if (nameCtrl.text.trim().isEmpty) return;
                      final data = <String, dynamic>{
                        'Name': nameCtrl.text.trim(),
                        'Namber': phoneCtrl.text.trim(),
                        'Dateofpay': payDayCtrl.text.trim(),
                      };
                      if (isEdit) {
                        await _db.updateDebt(customer['Id'], data);
                      } else {
                        data['Amount'] = 0.0;
                        await _db.insertDebt(data);
                      }
                      if (ctx.mounted) Navigator.pop(ctx);
                      _loadData();
                    },
                    icon: Icon(isEdit ? Icons.save : Icons.add),
                    label: Text(isEdit ? 'حفظ' : 'إضافة', style: GoogleFonts.cairo(fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ============ 2. ADD NEW DEBT (WITH CUSTOMER DROPDOWN & AUTO DATE) ============
  void _showAddDebtDialog({Map<String, dynamic>? preselectedCustomer}) {
    int? selectedCustId = preselectedCustomer?['Id'];
    final amountCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    final todayStr = DateFormat('dd/MM/yyyy').format(DateTime.now());
    final timeStr = DateFormat('HH:mm').format(DateTime.now());

    // If preselected was null and we have customers, select first
    if (selectedCustId == null && _customers.isNotEmpty) {
      selectedCustId = _customers.first['Id'];
    }

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => Dialog(
          backgroundColor: AppTheme.getCardDark(_isDark),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          child: Container(
            width: 480,
            padding: const EdgeInsets.all(26),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppTheme.accentRed.withAlpha(20),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.post_add_rounded, color: AppTheme.accentRed, size: 24),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      'تسجيل دين جديد لعميل',
                      style: GoogleFonts.cairo(fontSize: 20, fontWeight: FontWeight.bold, color: AppTheme.getTextPrimary(_isDark)),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // Customer Dropdown
                Text('اختر العميل من القائمة *', style: GoogleFonts.cairo(color: AppTheme.getTextSecondary(_isDark), fontSize: 13)),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: AppTheme.getPrimaryDark(_isDark),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppTheme.getTextMuted(_isDark).withAlpha(80)),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<int>(
                      value: selectedCustId,
                      isExpanded: true,
                      dropdownColor: AppTheme.getCardDark(_isDark),
                      items: _customers.map((c) {
                        final currentBal = (c['Amount'] as num?)?.toDouble() ?? 0;
                        return DropdownMenuItem<int>(
                          value: c['Id'] as int,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(c['Name']?.toString() ?? '', style: GoogleFonts.cairo(color: AppTheme.getTextPrimary(_isDark), fontWeight: FontWeight.w600)),
                              Text('الحالي: ${currentBal.toStringAsFixed(0)} دج', style: GoogleFonts.cairo(color: AppTheme.accentRed, fontSize: 12)),
                            ],
                          ),
                        );
                      }).toList(),
                      onChanged: (val) {
                        setModalState(() => selectedCustId = val);
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // Amount
                _buildDialogField('قيمة الدين (دج) *', amountCtrl, Icons.attach_money, isNumber: true, autoFocus: true),

                // Automatic Date Badge
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: (_isDark ? AppTheme.accentGreen : const Color(0xFF00C853)).withAlpha(15),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: (_isDark ? AppTheme.accentGreen : const Color(0xFF00C853)).withAlpha(40)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.calendar_today_rounded, size: 16, color: _isDark ? AppTheme.accentGreen : const Color(0xFF00C853)),
                      const SizedBox(width: 8),
                      Text(
                        'تاريخ الإدراج المسجل تلقائياً: $todayStr ($timeStr)',
                        style: GoogleFonts.cairo(color: _isDark ? AppTheme.accentGreen : const Color(0xFF00C853), fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // Optional Note / Description
                _buildDialogField('ملاحظة أو بيان المشتريات (اختياري)', noteCtrl, Icons.notes_outlined),
                const SizedBox(height: 20),

                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    OutlinedButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: Text('إلغاء', style: GoogleFonts.cairo()),
                    ),
                    const SizedBox(width: 12),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentRed, foregroundColor: Colors.white),
                      onPressed: () async {
                        final amt = double.tryParse(amountCtrl.text) ?? 0;
                        if (selectedCustId == null || amt <= 0) return;

                        await _db.addDebtTransaction(
                          customerId: selectedCustId!,
                          amount: amt,
                          type: 'DEBT',
                          date: todayStr,
                          time: timeStr,
                          note: noteCtrl.text.trim(),
                        );

                        if (ctx.mounted) Navigator.pop(ctx);
                        _loadData();
                      },
                      icon: const Icon(Icons.check_rounded),
                      label: Text('إضافة وتحديث الدين', style: GoogleFonts.cairo(fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ============ 3. SETTLE / PAY DEBT DIALOG ============
  void _showPaymentDialog({required Map<String, dynamic> customer}) {
    final custId = customer['Id'] as int;
    final currentDebt = (customer['Amount'] as num?)?.toDouble() ?? 0;
    final amountCtrl = TextEditingController(text: currentDebt.toStringAsFixed(0));
    final noteCtrl = TextEditingController(text: 'تسديد دفعة نقدية');
    final todayStr = DateFormat('dd/MM/yyyy').format(DateTime.now());
    final timeStr = DateFormat('HH:mm').format(DateTime.now());

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: AppTheme.getCardDark(_isDark),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Container(
          width: 460,
          padding: const EdgeInsets.all(26),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: (_isDark ? AppTheme.accentGreen : const Color(0xFF00C853)).withAlpha(20),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(Icons.payments_rounded, color: _isDark ? AppTheme.accentGreen : const Color(0xFF00C853), size: 24),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'تسديد / تصفية دين: ${customer['Name']}',
                      style: GoogleFonts.cairo(fontSize: 18, fontWeight: FontWeight.bold, color: AppTheme.getTextPrimary(_isDark)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Current Balance Info
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.getPrimaryDark(_isDark),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('الدين المستحق حالياً:', style: GoogleFonts.cairo(color: AppTheme.getTextSecondary(_isDark))),
                    Text('${currentDebt.toStringAsFixed(0)} دج', style: GoogleFonts.cairo(color: AppTheme.accentRed, fontWeight: FontWeight.bold, fontSize: 18)),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Amount to pay
              _buildDialogField('المبلغ المسدد (دج) *', amountCtrl, Icons.attach_money, isNumber: true, autoFocus: true),

              // Quick full settlement button
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => amountCtrl.text = currentDebt.toStringAsFixed(0),
                  icon: Icon(Icons.done_all, size: 16, color: _isDark ? AppTheme.accentGreen : const Color(0xFF00C853)),
                  label: Text('تسديد كامل الدين ($currentDebt دج)', style: GoogleFonts.cairo(color: _isDark ? AppTheme.accentGreen : const Color(0xFF00C853), fontSize: 12)),
                ),
              ),

              // Auto Date
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: (_isDark ? AppTheme.accentGreen : const Color(0xFF00C853)).withAlpha(15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'تاريخ الدفع: $todayStr ($timeStr)',
                  style: GoogleFonts.cairo(color: _isDark ? AppTheme.accentGreen : const Color(0xFF00C853), fontSize: 12),
                ),
              ),
              const SizedBox(height: 14),

              _buildDialogField('البيان / الملاحظة', noteCtrl, Icons.notes_outlined),
              const SizedBox(height: 20),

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
                      backgroundColor: _isDark ? AppTheme.accentGreen : const Color(0xFF00C853),
                      foregroundColor: _isDark ? Colors.black : Colors.white,
                    ),
                    onPressed: () async {
                      final amt = double.tryParse(amountCtrl.text) ?? 0;
                      if (amt <= 0) return;

                      await _db.addDebtTransaction(
                        customerId: custId,
                        amount: amt,
                        type: 'PAYMENT',
                        date: todayStr,
                        time: timeStr,
                        note: noteCtrl.text.trim(),
                      );

                      if (ctx.mounted) Navigator.pop(ctx);
                      _loadData();
                    },
                    icon: const Icon(Icons.check),
                    label: Text('تأكيد التسديد', style: GoogleFonts.cairo(fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ============ 4. DETAILED STATEMENT / HISTORY FOR A CUSTOMER ============
  void _showCustomerStatementDialog(Map<String, dynamic> customer) async {
    final custId = customer['Id'] as int;
    final name = customer['Name']?.toString() ?? '';
    final transactions = await _db.getCustomerTransactions(custId);

    if (!mounted) return;

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: AppTheme.getCardDark(_isDark),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Container(
          width: 650,
          height: 520,
          padding: const EdgeInsets.all(26),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppTheme.accentBlue.withAlpha(20),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.receipt_long_rounded, color: AppTheme.accentBlue, size: 26),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('كشف حساب حركات الديون: $name', style: GoogleFonts.cairo(fontSize: 20, fontWeight: FontWeight.bold, color: AppTheme.getTextPrimary(_isDark))),
                        Text('سجل كامل لتواريخ إدراج الديون والدفعات المسددة', style: GoogleFonts.cairo(color: AppTheme.getTextMuted(_isDark), fontSize: 12)),
                      ],
                    ),
                  ),
                  // Current Balance Pill
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppTheme.accentRed.withAlpha(20),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppTheme.accentRed.withAlpha(60)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text('المتبقي: ${customer['Amount'] ?? 0} دج', style: GoogleFonts.cairo(color: AppTheme.accentRed, fontWeight: FontWeight.bold, fontSize: 14)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Divider(color: AppTheme.getTextMuted(_isDark).withAlpha(40)),
              const SizedBox(height: 10),

              // Transactions Table
              Expanded(
                child: transactions.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.history_toggle_off_rounded, size: 48, color: AppTheme.getTextMuted(_isDark).withAlpha(120)),
                            const SizedBox(height: 12),
                            Text('لا توجد حركات مسجلة لهذا العميل بعد', style: GoogleFonts.cairo(color: AppTheme.getTextMuted(_isDark), fontSize: 15)),
                          ],
                        ),
                      )
                    : ListView.builder(
                        itemCount: transactions.length,
                        itemBuilder: (context, idx) {
                          final tx = transactions[idx];
                          final isDebt = tx['Type'] == 'DEBT';
                          final amt = (tx['Amount'] as num?)?.toDouble() ?? 0;
                          final date = tx['Date']?.toString() ?? '';
                          final time = tx['Time']?.toString() ?? '';
                          final note = tx['Note']?.toString() ?? '';

                          return Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                            decoration: BoxDecoration(
                              color: AppTheme.getPrimaryDark(_isDark).withAlpha(150),
                              borderRadius: BorderRadius.circular(12),
                              border: Border(
                                right: BorderSide(
                                  color: isDebt ? AppTheme.accentRed : (_isDark ? AppTheme.accentGreen : const Color(0xFF00C853)),
                                  width: 4,
                                ),
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  isDebt ? Icons.arrow_circle_up_rounded : Icons.arrow_circle_down_rounded,
                                  color: isDebt ? AppTheme.accentRed : (_isDark ? AppTheme.accentGreen : const Color(0xFF00C853)),
                                  size: 24,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        isDebt ? 'إدراج دين جديد' : 'تسديد دفعة / تصفية',
                                        style: GoogleFonts.cairo(
                                          fontWeight: FontWeight.bold,
                                          color: isDebt ? AppTheme.accentRed : (_isDark ? AppTheme.accentGreen : const Color(0xFF00C853)),
                                          fontSize: 14,
                                        ),
                                      ),
                                      if (note.isNotEmpty)
                                        Text(note, style: GoogleFonts.cairo(color: AppTheme.getTextSecondary(_isDark), fontSize: 12)),
                                    ],
                                  ),
                                ),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      '${isDebt ? '+' : '-'}${amt.toStringAsFixed(0)} دج',
                                      style: GoogleFonts.cairo(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        color: isDebt ? AppTheme.accentRed : (_isDark ? AppTheme.accentGreen : const Color(0xFF00C853)),
                                      ),
                                    ),
                                    Text('$date $time', style: GoogleFonts.sourceCodePro(color: AppTheme.getTextMuted(_isDark), fontSize: 11)),
                                  ],
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),

              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _isDark ? AppTheme.accentGreen : const Color(0xFF00C853),
                      foregroundColor: _isDark ? Colors.black : Colors.white,
                    ),
                    onPressed: () {
                      Navigator.pop(ctx);
                      _showPaymentDialog(customer: customer);
                    },
                    icon: const Icon(Icons.payment_rounded),
                    label: Text('تسجيل تسديد', style: GoogleFonts.cairo(fontWeight: FontWeight.bold)),
                  ),
                  OutlinedButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: Text('إغلاق', style: GoogleFonts.cairo()),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDialogField(String label, TextEditingController controller, IconData icon, {bool isNumber = false, bool autoFocus = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: controller,
        autofocus: autoFocus,
        keyboardType: isNumber ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
        enableInteractiveSelection: true,
        mouseCursor: SystemMouseCursors.text,
        style: GoogleFonts.cairo(color: AppTheme.getTextPrimary(_isDark)),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: TextStyle(color: AppTheme.getTextSecondary(_isDark)),
          filled: true,
          fillColor: AppTheme.getPrimaryDark(_isDark),
          prefixIcon: Icon(icon, size: 20, color: AppTheme.getTextSecondary(_isDark)),
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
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
    );
  }

  void _confirmDeleteCustomer(Map<String, dynamic> customer) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.getCardDark(_isDark),
        title: Text('حذف العميل', style: GoogleFonts.cairo(fontWeight: FontWeight.bold, color: AppTheme.accentRed)),
        content: Text(
          'هل تريد بالتأكيد حذف حساب العميل "${customer['Name']}" وكافة سجلات ديونه؟',
          style: GoogleFonts.cairo(color: AppTheme.getTextPrimary(_isDark)),
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('إلغاء', style: GoogleFonts.cairo()),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentRed),
            onPressed: () async {
              await _db.deleteDebt(customer['Id']);
              if (ctx.mounted) Navigator.pop(ctx);
              _loadData();
            },
            child: Text('حذف', style: GoogleFonts.cairo()),
          ),
        ],
      ),
    );
  }
}
