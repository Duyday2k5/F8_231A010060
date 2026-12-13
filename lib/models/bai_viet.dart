// lib/models/bai_viet.dart
//
// Mô hình dữ liệu nhận từ API.
//
// Nguyên tắc vàng khi đọc JSON: KHÔNG BAO GIỜ tin máy chủ trả về đúng kiểu.
// Một trường đáng lẽ là số có thể về dưới dạng chuỗi, hoặc thiếu hẳn.
// Vì vậy mọi phép ép kiểu đều có đường lui.

class BaiViet {
  final int id;
  final int idTacGia;
  final String tieuDe;
  final String noiDung;

  const BaiViet({
    required this.id,
    required this.idTacGia,
    required this.tieuDe,
    required this.noiDung,
  });

  factory BaiViet.fromJson(Map<String, dynamic> j) {
    return BaiViet(
      id: _soNguyen(j['id']),
      idTacGia: _soNguyen(j['userId']),
      tieuDe: _chuoi(j['title'], macDinh: '(không có tiêu đề)'),
      noiDung: _chuoi(j['body']),
    );
  }

  /// Chuyển sang Map để lưu bản sao ngoại tuyến trong SQLite (giống F7).
  Map<String, Object?> toMap() {
    return {
      'id': id,
      'id_tac_gia': idTacGia,
      'tieu_de': tieuDe,
      'noi_dung': noiDung,
    };
  }

  /// Đọc ngược từ Map mà sqflite trả về.
  factory BaiViet.fromMap(Map<String, Object?> m) {
    return BaiViet(
      id: _soNguyen(m['id']),
      idTacGia: _soNguyen(m['id_tac_gia']),
      tieuDe: _chuoi(m['tieu_de'], macDinh: '(không có tiêu đề)'),
      noiDung: _chuoi(m['noi_dung']),
    );
  }

  /// Nhận int, double, String hay null đều trả ra int.
  static int _soNguyen(Object? v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v.trim()) ?? 0;
    return 0;
  }

  /// Chuyển giá trị bất kỳ thành chuỗi gọn gàng, không bao giờ trả null.
  static String _chuoi(Object? v, {String macDinh = ''}) {
    if (v == null) return macDinh;
    final s = v.toString().trim();
    return s.isEmpty ? macDinh : s;
  }
}

class TacGia {
  final int id;
  final String ten;
  final String email;

  const TacGia({required this.id, required this.ten, required this.email});

  factory TacGia.fromJson(Map<String, dynamic> j) {
    return TacGia(
      id: BaiViet._soNguyen(j['id']),
      ten: BaiViet._chuoi(j['name'], macDinh: 'Ẩn danh'),
      email: BaiViet._chuoi(j['email']),
    );
  }
}
