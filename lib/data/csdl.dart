// lib/data/csdl.dart
//
// Lớp truy cập CSDL SQLite cho bản sao ngoại tuyến — nối trực tiếp từ
// mẫu lớp Csdl của Lab F7 (singleton + sqflite + path).
// Đây là NƠI DUY NHẤT trong app F8 có câu lệnh SQL.

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/bai_viet.dart';

/// Kết quả đọc bản sao ngoại tuyến từ SQLite gồm danh sách bài viết và thời điểm lưu.
class BanSaoNgoaiTuyen {
  final List<BaiViet> danhSach;
  final DateTime? luuLuc;

  const BanSaoNgoaiTuyen({
    required this.danhSach,
    required this.luuLuc,
  });
}

/// Giao diện lưu trữ ngoại tuyến giúp tách biệt tầng lưu cục bộ để dễ unit test.
abstract interface class KhoNgoaiTuyen {
  Future<DateTime> luuDanhSach(List<BaiViet> ds);
  Future<BanSaoNgoaiTuyen> docBanSao();
  Future<int> xoaHet();
}

class Csdl implements KhoNgoaiTuyen {
  // Singleton: cả app chỉ mở MỘT kết nối tới tệp .db (tránh "database is locked").
  Csdl._tao();
  static final Csdl instance = Csdl._tao();

  static const String _tenTep = 'tin_tuc_ngoai_tuyen.db';
  static const int _phienBan = 1;

  static const String bang = 'bai_viet';
  static const String cId = 'id';
  static const String cIdTacGia = 'id_tac_gia';
  static const String cTieuDe = 'tieu_de';
  static const String cNoiDung = 'noi_dung';
  static const String cLuuLuc = 'luu_luc';

  Database? _db;

  Future<Database> _moDb() async {
    if (_db != null) return _db!;

    final duongDan = p.join(await getDatabasesPath(), _tenTep);
    _db = await openDatabase(
      duongDan,
      version: _phienBan,
      onCreate: _taoBang,
    );
    return _db!;
  }

  Future<void> _taoBang(Database db, int phienBan) async {
    await db.execute('''
      CREATE TABLE $bang (
        $cId       INTEGER PRIMARY KEY,
        $cIdTacGia INTEGER NOT NULL,
        $cTieuDe   TEXT    NOT NULL,
        $cNoiDung  TEXT    NOT NULL DEFAULT '',
        $cLuuLuc   INTEGER NOT NULL
      )
    ''');
  }

  /// Ghi toàn bộ danh sách bài viết hiện có vào SQLite trong một giao dịch
  /// và trả về mốc thời gian vừa lưu.
  @override
  Future<DateTime> luuDanhSach(List<BaiViet> ds) async {
    final db = await _moDb();
    final luc = DateTime.now();
    final ms = luc.millisecondsSinceEpoch;

    await db.transaction((txn) async {
      await txn.delete(bang);
      if (ds.isEmpty) return;

      final batch = txn.batch();
      for (final b in ds) {
        batch.insert(
          bang,
          {
            ...b.toMap(),
            cLuuLuc: ms,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });

    return luc;
  }

  /// Đọc bản sao ngoại tuyến và thời điểm lưu gần nhất từ SQLite.
  @override
  Future<BanSaoNgoaiTuyen> docBanSao() async {
    final db = await _moDb();
    final rows = await db.query(bang, orderBy: '$cId ASC');
    if (rows.isEmpty) {
      return const BanSaoNgoaiTuyen(danhSach: [], luuLuc: null);
    }

    final ms = rows.first[cLuuLuc] as int?;
    final luuLuc =
        (ms != null && ms > 0) ? DateTime.fromMillisecondsSinceEpoch(ms) : null;

    return BanSaoNgoaiTuyen(
      danhSach: rows.map(BaiViet.fromMap).toList(),
      luuLuc: luuLuc,
    );
  }

  /// Xóa toàn bộ bản sao ngoại tuyến trong một giao dịch.
  @override
  Future<int> xoaHet() async {
    final db = await _moDb();
    late int n;
    await db.transaction((txn) async {
      n = await txn.delete(bang);
    });
    return n;
  }

  Future<void> dong() async {
    await _db?.close();
    _db = null;
  }
}
