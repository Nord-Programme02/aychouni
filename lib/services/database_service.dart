import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:path/path.dart' as p;

class DatabaseService {
  static Database? _database;
  static String? _resolvedDbPath;
  static final DatabaseService instance = DatabaseService._internal();

  DatabaseService._internal();

  String? get activeDbPath => _resolvedDbPath;

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    sqfliteFfiInit();
    final databaseFactory = databaseFactoryFfi;

    final appSupportDir = await getApplicationSupportDirectory();
    final appDataDbFile = File(p.join(appSupportDir.path, 'backend.db'));
    final exeDir = File(Platform.resolvedExecutable).parent.path;

    String finalDbPath;

    // Check if we are running in local project debug development mode
    final localProjectDb = File(p.join(Directory.current.path, 'backend.db'));
    final hasPubspec = File(p.join(Directory.current.path, 'pubspec.yaml')).existsSync();

    if (kDebugMode && hasPubspec && localProjectDb.existsSync() && localProjectDb.lengthSync() > 10000) {
      finalDbPath = localProjectDb.path;
      debugPrint('Using local project database: $finalDbPath');
    } else {
      // In production / release / MSIX packaged mode:
      // The database MUST reside in AppData to guarantee write permissions and isolation from read-only WindowsApps
      if (!appDataDbFile.existsSync() || appDataDbFile.lengthSync() < 10000) {
        bool seeded = false;
        // Try loading from Flutter assets bundle
        try {
          final byteData = await rootBundle.load('assets/backend.db');
          await appDataDbFile.parent.create(recursive: true);
          await appDataDbFile.writeAsBytes(
            byteData.buffer.asUint8List(byteData.offsetInBytes, byteData.lengthInBytes),
            flush: true,
          );
          debugPrint('Copied database from rootBundle to: ${appDataDbFile.path} (${appDataDbFile.lengthSync()} bytes)');
          seeded = true;
        } catch (e) {
          debugPrint('Could not load assets/backend.db from bundle: $e');
        }

        // Fallback: copy from exe directory assets or candidate files
        if (!seeded) {
          final seedCandidates = [
            p.join(exeDir, 'data', 'flutter_assets', 'assets', 'backend.db'),
            p.join(exeDir, 'backend.db'),
            p.join(Directory.current.path, 'assets', 'backend.db'),
            p.join(Directory.current.path, 'backend.db'),
          ];
          for (final cand in seedCandidates) {
            final f = File(cand);
            if (f.existsSync() && f.lengthSync() > 10000) {
              await appDataDbFile.parent.create(recursive: true);
              f.copySync(appDataDbFile.path);
              debugPrint('Copied seed database from $cand to: ${appDataDbFile.path}');
              seeded = true;
              break;
            }
          }
        }
      }
      finalDbPath = appDataDbFile.path;
    }

    _resolvedDbPath = finalDbPath;
    debugPrint('Opening SQLite database at: $finalDbPath');

    final db = await databaseFactory.openDatabase(
      finalDbPath,
      options: OpenDatabaseOptions(
        version: 4,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE IF NOT EXISTS Prodect (
              ID INTEGER PRIMARY KEY AUTOINCREMENT,
              BARCODE TEXT,
              NOM TEXT,
              PRIXdeVENTE NUMERIC DEFAULT 0,
              PRIXdACHAT NUMERIC DEFAULT 0,
              CLASSE TEXT,
              DATEdEXPIRATION TEXT,
              dateDacquisition TEXT,
              QUANTITE INTEGER NOT NULL DEFAULT 0,
              PRIXdeGROS NUMERIC DEFAULT 0,
              PRIXdACHAT_GROS NUMERIC DEFAULT 0,
              QUANTITE_GROS INTEGER NOT NULL DEFAULT 0
            )
          ''');
          await db.execute('''
            CREATE TABLE IF NOT EXISTS Dainin (
              Id INTEGER PRIMARY KEY AUTOINCREMENT,
              Name TEXT,
              Namber TEXT,
              Dateofpay TEXT,
              Amount REAL DEFAULT 0
            )
          ''');
          await db.execute('''
            CREATE TABLE IF NOT EXISTS DebtTransactions (
              Id INTEGER PRIMARY KEY AUTOINCREMENT,
              CustomerId INTEGER NOT NULL,
              Amount REAL NOT NULL,
              Type TEXT NOT NULL,
              Date TEXT NOT NULL,
              Time TEXT,
              Note TEXT
            )
          ''');
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          if (oldVersion < 2) {
            try {
              await db.execute('ALTER TABLE Prodect ADD COLUMN PRIXdeGROS NUMERIC DEFAULT 0');
            } catch (_) {}
            try {
              await db.execute('ALTER TABLE Dainin ADD COLUMN Amount REAL DEFAULT 0');
            } catch (_) {}
          }
          if (oldVersion < 3) {
            try {
              await db.execute('''
                CREATE TABLE IF NOT EXISTS DebtTransactions (
                  Id INTEGER PRIMARY KEY AUTOINCREMENT,
                  CustomerId INTEGER NOT NULL,
                  Amount REAL NOT NULL,
                  Type TEXT NOT NULL,
                  Date TEXT NOT NULL,
                  Time TEXT,
                  Note TEXT
                )
              ''');
            } catch (_) {}
          }
          if (oldVersion < 4) {
            try {
              await db.execute('ALTER TABLE Prodect ADD COLUMN PRIXdACHAT_GROS NUMERIC DEFAULT 0');
            } catch (_) {}
            try {
              await db.execute('ALTER TABLE Prodect ADD COLUMN QUANTITE_GROS INTEGER NOT NULL DEFAULT 0');
            } catch (_) {}
          }
        },
      ),
    );

    // Ensure columns, tables, and indexes exist
    try {
      await db.execute('ALTER TABLE Prodect ADD COLUMN PRIXdeGROS NUMERIC DEFAULT 0');
    } catch (_) {}
    try {
      await db.execute('ALTER TABLE Prodect ADD COLUMN PRIXdACHAT_GROS NUMERIC DEFAULT 0');
    } catch (_) {}
    try {
      await db.execute('ALTER TABLE Prodect ADD COLUMN QUANTITE_GROS INTEGER NOT NULL DEFAULT 0');
    } catch (_) {}
    try {
      await db.execute('ALTER TABLE Dainin ADD COLUMN Amount REAL DEFAULT 0');
    } catch (_) {}
    try {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS DebtTransactions (
          Id INTEGER PRIMARY KEY AUTOINCREMENT,
          CustomerId INTEGER NOT NULL,
          Amount REAL NOT NULL,
          Type TEXT NOT NULL,
          Date TEXT NOT NULL,
          Time TEXT,
          Note TEXT
        )
      ''');
    } catch (_) {}
    try {
      await db.execute('CREATE INDEX IF NOT EXISTS idx_prodect_barcode ON Prodect(BARCODE)');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_prodect_nom ON Prodect(NOM)');
      await db.execute('CREATE INDEX IF NOT EXISTS idx_prodect_classe ON Prodect(CLASSE)');
    } catch (_) {}
    try {
      await db.execute('ALTER TABLE Prodect ADD COLUMN ScanCount INTEGER DEFAULT 0');
    } catch (_) {}
    try {
      await db.execute('CREATE INDEX IF NOT EXISTS idx_prodect_scancount ON Prodect(ScanCount DESC)');
    } catch (_) {}
    try {
      final res = await db.rawQuery('SELECT COUNT(*) as cnt FROM Prodect');
      final count = res.isNotEmpty ? (res.first['cnt'] as int? ?? 0) : 0;
      debugPrint('DATABASE CONNECTED! Products count: $count');
    } catch (e) {
      debugPrint('Error querying product count: $e');
    }

    return db;
  }

  // ============ PRODUCT OPERATIONS ============

  Future<int> getProductCount() async {
    try {
      final db = await database;
      final res = await db.rawQuery('SELECT COUNT(*) as cnt FROM Prodect');
      return res.isNotEmpty ? (res.first['cnt'] as int? ?? 0) : 0;
    } catch (_) {
      return 0;
    }
  }

  Future<Map<String, dynamic>?> getProductByBarcode(String barcode) async {
    try {
      final db = await database;
      final trimmed = barcode.trim();
      final results = await db.query(
        'Prodect',
        where: 'TRIM(BARCODE) = ?',
        whereArgs: [trimmed],
        limit: 1,
      );
      if (results.isNotEmpty) {
        incrementScanCount(trimmed);
        return results.first;
      }

      // Fallback: search by partial match if exact match fails
      final fallback = await db.query(
        'Prodect',
        where: 'BARCODE LIKE ?',
        whereArgs: ['%$trimmed%'],
        limit: 1,
      );
      if (fallback.isNotEmpty) {
        final foundBarcode = fallback.first['BARCODE']?.toString() ?? '';
        if (foundBarcode.isNotEmpty) incrementScanCount(foundBarcode);
        return fallback.first;
      }
      return null;
    } catch (e) {
      debugPrint('Error in getProductByBarcode: $e');
      return null;
    }
  }

  Future<void> incrementScanCount(String barcode) async {
    try {
      final db = await database;
      final trimmed = barcode.trim();
      await db.rawUpdate(
        'UPDATE Prodect SET ScanCount = COALESCE(ScanCount, 0) + 1 WHERE TRIM(BARCODE) = ?',
        [trimmed],
      );
    } catch (e) {
      debugPrint('Error incrementing scan count: $e');
    }
  }

  Future<List<Map<String, dynamic>>> getMostScannedProducts({int limit = 6}) async {
    try {
      final db = await database;
      // Fetch products that have been scanned (ScanCount > 0)
      final scanned = await db.query(
        'Prodect',
        where: 'ScanCount IS NOT NULL AND ScanCount > 0',
        orderBy: 'ScanCount DESC, NOM ASC',
        limit: limit,
      );

      if (scanned.length >= 4) {
        return scanned;
      }

      // If we have fewer than 4 scanned products, supplement with initial store products
      final remaining = limit - scanned.length;
      final existingIds = scanned.map((p) => p['ID']).toList();
      String whereClause = '';
      List<dynamic> whereArgs = [];
      if (existingIds.isNotEmpty) {
        whereClause = 'ID NOT IN (${List.filled(existingIds.length, '?').join(',')})';
        whereArgs = existingIds;
      }

      final fallback = await db.query(
        'Prodect',
        where: whereClause.isNotEmpty ? whereClause : null,
        whereArgs: whereArgs.isNotEmpty ? whereArgs : null,
        orderBy: 'NOM ASC',
        limit: remaining,
      );

      return [...scanned, ...fallback];
    } catch (e) {
      debugPrint('Error getting most scanned products: $e');
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> getAllProducts({
    String? searchQuery,
    String? filterClass,
    String? sortBy,
    bool ascending = true,
    int? limit,
    int? offset,
  }) async {
    try {
      final db = await database;
      String where = '';
      List<dynamic> whereArgs = [];

      if (searchQuery != null && searchQuery.trim().isNotEmpty) {
        where = '(NOM LIKE ? OR BARCODE LIKE ?)';
        whereArgs = ['%$searchQuery%', '%$searchQuery%'];
      }
      if (filterClass != null && filterClass.trim().isNotEmpty) {
        if (where.isNotEmpty) where += ' AND ';
        where += 'TRIM(CLASSE) = ?';
        whereArgs.add(filterClass.trim());
      }

      String orderBy = sortBy ?? 'NOM';
      orderBy += ascending ? ' ASC' : ' DESC';

      return await db.query(
        'Prodect',
        where: where.isNotEmpty ? where : null,
        whereArgs: whereArgs.isNotEmpty ? whereArgs : null,
        orderBy: orderBy,
        limit: limit,
        offset: offset,
      );
    } catch (e) {
      debugPrint('Error in getAllProducts: $e');
      return [];
    }
  }

  Future<List<String>> getProductClasses() async {
    try {
      final db = await database;
      final results = await db.rawQuery(
        "SELECT DISTINCT CLASSE FROM Prodect WHERE CLASSE IS NOT NULL AND TRIM(CLASSE) != '' ORDER BY CLASSE",
      );
      final list = results
          .map((r) => r['CLASSE']?.toString().trim() ?? '')
          .where((s) => s.isNotEmpty)
          .toSet()
          .toList();
      list.sort();
      return list;
    } catch (e) {
      debugPrint('Error in getProductClasses: $e');
      return [];
    }
  }

  Future<int> insertProduct(Map<String, dynamic> product) async {
    final db = await database;
    return await db.insert('Prodect', product);
  }

  Future<int> updateProduct(int id, Map<String, dynamic> product) async {
    final db = await database;
    return await db.update(
      'Prodect',
      product,
      where: 'ID = ?',
      whereArgs: [id],
    );
  }

  Future<int> updateProductExpiry(int id, String newExpiry) async {
    final db = await database;
    final trimmed = newExpiry.trim();
    String normalized = trimmed;
    final parsed = parseFlexibleDate(trimmed);
    if (parsed != null) {
      normalized = formatStandardDate(parsed);
    }
    return await db.update(
      'Prodect',
      {'DATEdEXPIRATION': normalized},
      where: 'ID = ?',
      whereArgs: [id],
    );
  }

  Future<int> deleteProduct(int id) async {
    final db = await database;
    return await db.delete('Prodect', where: 'ID = ?', whereArgs: [id]);
  }

  Future<List<Map<String, dynamic>>> getExpiringProducts({
    String filterType = 'all', // 'all', 'expired', 'critical_3', 'warning_5', 'attention_8', 'fast_perishing', 'month', 'three_months', 'valid'
    String? searchQuery,
    String sortBy = 'urgency', // 'urgency', 'date_asc', 'date_desc', 'name'
  }) async {
    try {
      final db = await database;
      final allProducts = await db.query(
        'Prodect',
        where: "DATEdEXPIRATION IS NOT NULL AND TRIM(DATEdEXPIRATION) != ''",
      );
      
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final List<Map<String, dynamic>> results = [];

      for (final product in allProducts) {
        final dateStr = product['DATEdEXPIRATION']?.toString().trim();
        if (dateStr == null || dateStr.isEmpty) continue;

        // Apply text search if given
        if (searchQuery != null && searchQuery.trim().isNotEmpty) {
          final query = searchQuery.trim().toLowerCase();
          final name = (product['NOM']?.toString() ?? '').toLowerCase();
          final barcode = (product['BARCODE']?.toString() ?? '').toLowerCase();
          final classe = (product['CLASSE']?.toString() ?? '').toLowerCase();
          if (!name.contains(query) && !barcode.contains(query) && !classe.contains(query)) {
            continue;
          }
        }
        
        final date = parseFlexibleDate(dateStr);
        if (date != null) {
          final daysDiff = date.difference(today).inDays;
          final isNonPerishable = date.year >= 2040;

          bool matches = false;
          switch (filterType) {
            case 'expired':
              matches = !isNonPerishable && daysDiff <= 0;
              break;
            case 'critical_3':
              matches = !isNonPerishable && daysDiff >= 1 && daysDiff <= 3;
              break;
            case 'warning_5':
              matches = !isNonPerishable && daysDiff > 3 && daysDiff <= 5;
              break;
            case 'attention_8':
              matches = !isNonPerishable && daysDiff > 5 && daysDiff <= 8;
              break;
            case 'fast_perishing':
              matches = !isNonPerishable && daysDiff >= 1 && daysDiff <= 8;
              break;
            case 'month':
              matches = !isNonPerishable && daysDiff >= 1 && daysDiff <= 30;
              break;
            case 'three_months':
              matches = !isNonPerishable && daysDiff >= 1 && daysDiff <= 90;
              break;
            case 'valid':
              matches = isNonPerishable || daysDiff > 0;
              break;
            case 'all':
            default:
              matches = true;
              break;
          }

          if (matches) {
            results.add({
              ...product,
              '_parsedDate': date,
              '_daysDiff': daysDiff,
              '_isNonPerishable': isNonPerishable,
            });
          }
        }
      }
      
      // Sort
      if (sortBy == 'urgency') {
        results.sort((a, b) {
          final int daysA = a['_daysDiff'] as int;
          final int daysB = b['_daysDiff'] as int;
          final bool nonPA = a['_isNonPerishable'] as bool? ?? false;
          final bool nonPB = b['_isNonPerishable'] as bool? ?? false;

          int priority(int d, bool nonP) {
            if (nonP) return 7;             // Permanent / non-perishable
            if (d >= 0 && d <= 3) return 1; // Critical 1-3 days
            if (d > 3 && d <= 5) return 2;  // Warning 3-5 days
            if (d > 5 && d <= 8) return 3;  // Fast perishing 5-8 days
            if (d > 8 && d <= 30) return 4; // This month
            if (d < 0) return 5;            // Expired
            return 6;                       // Safe future > 30 days
          }

          final pA = priority(daysA, nonPA);
          final pB = priority(daysB, nonPB);
          if (pA != pB) return pA.compareTo(pB);
          return daysA.compareTo(daysB);
        });
      } else if (sortBy == 'date_desc') {
        results.sort((a, b) => (b['_parsedDate'] as DateTime).compareTo(a['_parsedDate'] as DateTime));
      } else if (sortBy == 'name') {
        results.sort((a, b) => (a['NOM']?.toString() ?? '').compareTo(b['NOM']?.toString() ?? ''));
      } else {
        // date_asc
        results.sort((a, b) => (a['_parsedDate'] as DateTime).compareTo(b['_parsedDate'] as DateTime));
      }

      return results;
    } catch (e) {
      debugPrint('Error in getExpiringProducts: $e');
      return [];
    }
  }

  Future<Map<String, int>> getExpirySummaryCounts() async {
    try {
      final products = await getExpiringProducts(filterType: 'all');
      int expired = 0;
      int critical3 = 0;
      int warning5 = 0;
      int attention8 = 0;
      int month = 0;

      for (final p in products) {
        final isNonP = p['_isNonPerishable'] as bool? ?? false;
        if (isNonP) continue;
        final days = p['_daysDiff'] as int? ?? 0;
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

      return {
        'expired': expired,
        'critical3': critical3,
        'warning5': warning5,
        'attention8': attention8,
        'month': month,
        'total': products.length,
      };
    } catch (e) {
      debugPrint('Error in getExpirySummaryCounts: $e');
      return {
        'expired': 0,
        'critical3': 0,
        'warning5': 0,
        'attention8': 0,
        'month': 0,
        'total': 0,
      };
    }
  }

  // ============ DEBT (DAININ) & TRANSACTIONS OPERATIONS ============

  Future<List<Map<String, dynamic>>> getAllDebts({
    String? searchQuery,
    String? filterStatus, // 'all', 'indebted', 'cleared'
  }) async {
    try {
      final db = await database;
      String where = '';
      List<dynamic> whereArgs = [];

      if (searchQuery != null && searchQuery.trim().isNotEmpty) {
        where = '(Name LIKE ? OR Namber LIKE ?)';
        whereArgs = ['%$searchQuery%', '%$searchQuery%'];
      }

      if (filterStatus == 'indebted') {
        if (where.isNotEmpty) where += ' AND ';
        where += 'Amount > 0';
      } else if (filterStatus == 'cleared') {
        if (where.isNotEmpty) where += ' AND ';
        where += '(Amount = 0 OR Amount IS NULL)';
      }

      return await db.query(
        'Dainin',
        where: where.isNotEmpty ? where : null,
        whereArgs: whereArgs.isNotEmpty ? whereArgs : null,
        orderBy: 'Amount DESC, Name ASC',
      );
    } catch (e) {
      debugPrint('Error in getAllDebts: $e');
      return [];
    }
  }

  Future<int> insertDebt(Map<String, dynamic> debt) async {
    final db = await database;
    return await db.insert('Dainin', debt);
  }

  Future<int> updateDebt(int id, Map<String, dynamic> debt) async {
    final db = await database;
    return await db.update('Dainin', debt, where: 'Id = ?', whereArgs: [id]);
  }

  Future<int> deleteDebt(int id) async {
    final db = await database;
    return await db.delete('Dainin', where: 'Id = ?', whereArgs: [id]);
  }

  // Record a Debt or Payment Transaction
  Future<void> addDebtTransaction({
    required int customerId,
    required double amount,
    required String type, // 'DEBT' or 'PAYMENT'
    required String date,
    String? time,
    String? note,
  }) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.insert('DebtTransactions', {
        'CustomerId': customerId,
        'Amount': amount,
        'Type': type,
        'Date': date,
        'Time': time ?? '',
        'Note': note ?? '',
      });

      // Recalculate customer's balance
      final custRes = await txn.query('Dainin', where: 'Id = ?', whereArgs: [customerId], limit: 1);
      double currentBalance = 0;
      if (custRes.isNotEmpty) {
        currentBalance = (custRes.first['Amount'] as num?)?.toDouble() ?? 0;
      }

      double newBalance;
      if (type == 'DEBT') {
        newBalance = currentBalance + amount;
      } else {
        newBalance = (currentBalance - amount).clamp(0.0, double.infinity);
      }

      await txn.update(
        'Dainin',
        {'Amount': newBalance},
        where: 'Id = ?',
        whereArgs: [customerId],
      );
    });
  }

  Future<List<Map<String, dynamic>>> getCustomerTransactions(int customerId) async {
    try {
      final db = await database;
      return await db.query(
        'DebtTransactions',
        where: 'CustomerId = ?',
        whereArgs: [customerId],
        orderBy: 'Id DESC',
      );
    } catch (e) {
      debugPrint('Error in getCustomerTransactions: $e');
      return [];
    }
  }

  Future<Map<String, double>> getDebtOverallStats() async {
    try {
      final db = await database;
      final totalRes = await db.rawQuery('SELECT COALESCE(SUM(Amount), 0) as total FROM Dainin');
      final totalDebt = (totalRes.first['total'] as num?)?.toDouble() ?? 0;

      final countRes = await db.rawQuery('SELECT COUNT(*) as cnt FROM Dainin WHERE Amount > 0');
      final indebtedCount = (countRes.first['cnt'] as num?)?.toDouble() ?? 0;

      final allCountRes = await db.rawQuery('SELECT COUNT(*) as cnt FROM Dainin');
      final allCount = (allCountRes.first['cnt'] as num?)?.toDouble() ?? 0;

      final paidRes = await db.rawQuery("SELECT COALESCE(SUM(Amount), 0) as total FROM DebtTransactions WHERE Type = 'PAYMENT'");
      final totalPaid = (paidRes.first['total'] as num?)?.toDouble() ?? 0;

      return {
        'totalDebt': totalDebt,
        'indebtedCount': indebtedCount,
        'allCount': allCount,
        'totalPaid': totalPaid,
      };
    } catch (e) {
      return {'totalDebt': 0, 'indebtedCount': 0, 'allCount': 0, 'totalPaid': 0};
    }
  }

  Future<List<Map<String, dynamic>>> getDebtsWithUpcomingPayments() async {
    try {
      final db = await database;
      final allDebts = await db.query('Dainin',
        where: "Dateofpay IS NOT NULL AND TRIM(Dateofpay) != '' AND Amount > 0",
      );
      
      final now = DateTime.now();
      List<Map<String, dynamic>> upcoming = [];
      
      for (final debt in allDebts) {
        final dateStr = debt['Dateofpay']?.toString().trim();
        if (dateStr == null || dateStr.isEmpty) continue;
        
        try {
          final parts = dateStr.split('/');
          if (parts.isNotEmpty) {
            final payDay = int.parse(parts[0].trim());
            final thisMonthPayDate = DateTime(now.year, now.month, payDay.clamp(1, 28));
            final diff = thisMonthPayDate.difference(now).inDays;
            if (diff >= -1 && diff <= 4) {
              upcoming.add({...debt, '_payDate': thisMonthPayDate});
            }
          }
        } catch (_) {}
      }
      
      return upcoming;
    } catch (e) {
      debugPrint('Error in getDebtsWithUpcomingPayments: $e');
      return [];
    }
  }

  /// Parses date strings in multiple formats (DD/MM/YYYY, YYYY/MM/DD, DD-MM-YYYY, etc.)
  static DateTime? parseFlexibleDate(String? str) {
    if (str == null) return null;
    final s = str.trim();
    if (s.isEmpty) return null;

    final parts = s.split(RegExp(r'[/.\-\s]+'));
    if (parts.length != 3) return null;

    int? p0 = int.tryParse(parts[0].trim());
    int? p1 = int.tryParse(parts[1].trim());
    int? p2 = int.tryParse(parts[2].trim());
    if (p0 == null || p1 == null || p2 == null) return null;

    int year, month, day;

    // Check if year is first (p0 >= 1000)
    if (p0 >= 1000) {
      year = p0;
      month = p1;
      day = p2;
    } else if (p2 >= 1000) {
      // year is last (standard DD/MM/YYYY)
      year = p2;
      month = p1;
      day = p0;
    } else if (p2 < 100) {
      year = p2 + 2000;
      month = p1;
      day = p0;
    } else {
      year = p2;
      month = p1;
      day = p0;
    }

    if (month < 1 || month > 12 || day < 1 || day > 31) return null;
    try {
      return DateTime(year, month, day);
    } catch (_) {
      return null;
    }
  }

  /// Formats DateTime consistently as DD/MM/YYYY
  static String formatStandardDate(DateTime date) {
    final d = date.day.toString().padLeft(2, '0');
    final m = date.month.toString().padLeft(2, '0');
    final y = date.year.toString();
    return '$d/$m/$y';
  }
}
