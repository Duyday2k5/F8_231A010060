// lib/state/kho_bai_viet.dart
//
// QUẢN LÝ TRẠNG THÁI bằng ChangeNotifier — kết hợp gọi API từ xa, phân trang
// khi cuộn và lưu bản sao ngoại tuyến bằng SQLite (nối từ F7).

import 'package:flutter/foundation.dart';

import '../data/csdl.dart';
import '../data/dich_vu_api.dart';
import '../models/bai_viet.dart';

enum TrangThai { banDau, dangTai, xong, loi }

class KhoBaiViet extends ChangeNotifier {
  static const int kichThuocTrang = 30;

  final DichVuApi _api;
  final KhoNgoaiTuyen _csdl;

  KhoBaiViet({DichVuApi? api, KhoNgoaiTuyen? csdl})
      : _api = api ?? DichVuApi(),
        _csdl = csdl ?? Csdl.instance;

  TrangThai _trangThai = TrangThai.banDau;
  List<BaiViet> _tatCa = const [];
  String _loi = '';
  String _tuKhoa = '';
  DateTime? _luuLuc;
  bool _dangDungBanSao = false;

  // Phân biệt trạng thái "đang nạp thêm" khi cuộn với "đang nạp lần đầu".
  bool _dangNapThem = false;
  bool _dangLamMoi = false;
  bool _conDuLieu = true;
  bool _loiKhiNapThem = false;
  bool _daHuy = false;
  int _phienTai = 0;

  TrangThai get trangThai => _trangThai;
  String get loi => _loi;
  String get tuKhoa => _tuKhoa;
  DateTime? get luuLuc => _luuLuc;
  bool get dangDungBanSao => _dangDungBanSao;
  bool get dangNapThem => _dangNapThem;
  bool get conDuLieu => _conDuLieu;

  /// Chuỗi thời gian ngắn dạng "HH:mm · dd/MM/yyyy" để hiện thông báo ngoại tuyến.
  String get chuoiLuuLuc {
    final t = _luuLuc;
    if (t == null) return '';
    String hai(int n) => n.toString().padLeft(2, '0');
    return '${hai(t.hour)}:${hai(t.minute)} · ${hai(t.day)}/${hai(t.month)}/${t.year}';
  }

  /// Danh sách ĐÃ LỌC để màn hình vẽ. Việc lọc nằm ở đây, không nằm trong
  /// build() của widget.
  List<BaiViet> get danhSach {
    if (_tuKhoa.trim().isEmpty) return _tatCa;
    final k = _tuKhoa.trim().toLowerCase();
    return _tatCa
        .where(
          (b) =>
              b.tieuDe.toLowerCase().contains(k) ||
              b.noiDung.toLowerCase().contains(k),
        )
        .toList();
  }

  int get tongSo => _tatCa.length;

  void _baoThayDoi() {
    if (!_daHuy) notifyListeners();
  }

  Future<void> tai({bool lamMoi = false}) async {
    // Đang tải hoặc đang làm mới thì đừng gọi chồng lên nhau.
    if (_daHuy || _trangThai == TrangThai.dangTai || _dangLamMoi) return;

    final phien = ++_phienTai;
    _loiKhiNapThem = false;

    // Khi kéo để làm mới, giữ nguyên danh sách cũ trên màn hình
    // thay vì xóa trắng rồi hiện vòng xoay — người dùng đỡ chói mắt.
    if (lamMoi) {
      _dangLamMoi = true;
    } else {
      _trangThai = TrangThai.dangTai;
      _loi = '';
      _baoThayDoi();
    }

    try {
      final kq = await _api.layDanhSach(batDau: 0, soLuong: kichThuocTrang);
      if (_daHuy || phien != _phienTai) return;
      _tatCa = kq;
      _conDuLieu = kq.length >= kichThuocTrang;
      _dangDungBanSao = false;
      _loi = '';
      _trangThai = TrangThai.xong;

      try {
        final luc = await _csdl.luuDanhSach(kq);
        if (_daHuy || phien != _phienTai) return;
        _luuLuc = luc;
      } catch (_) {
        // Không để lỗi ghi cache làm hỏng dữ liệu vừa tải từ mạng.
      }
    } on LoiMang catch (e) {
      await _xuLyKhiLoiMang(e.thongDiep, phien);
    } catch (e) {
      await _xuLyKhiLoiMang('Lỗi không lường trước: $e', phien);
    } finally {
      _dangLamMoi = false;
      _baoThayDoi();
    }
  }

  Future<void> _xuLyKhiLoiMang(String thongBao, int phien) async {
    if (_daHuy || phien != _phienTai) return;

    // Nếu đang có dữ liệu cũ trên màn hình (kéo làm mới thất bại),
    // giữ nguyên danh sách và chỉ báo lỗi qua SnackBar.
    if (_tatCa.isNotEmpty) {
      _loi = thongBao;
      _dangDungBanSao = _luuLuc != null;
      _trangThai = TrangThai.xong;
      return;
    }

    // Lần mở app khi mất mạng: thử đọc bản sao đã lưu trong SQLite (F7).
    BanSaoNgoaiTuyen? banSao;
    try {
      banSao = await _csdl.docBanSao();
    } catch (_) {
      banSao = null;
    }
    if (_daHuy || phien != _phienTai) return;

    if (banSao != null && banSao.danhSach.isNotEmpty) {
      _tatCa = banSao.danhSach;
      _luuLuc = banSao.luuLuc;
      _dangDungBanSao = true;
      _conDuLieu = false;
      _loi = thongBao;
      _trangThai = TrangThai.xong;
    } else {
      _dangDungBanSao = false;
      _loi = thongBao;
      _trangThai = TrangThai.loi;
    }
  }

  /// Tải trang tiếp theo khi người dùng cuộn gần cuối danh sách.
  Future<void> napThem() async {
    if (_daHuy || _trangThai != TrangThai.xong) return;
    if (_dangNapThem || _dangLamMoi || !_conDuLieu) return;
    if (_tuKhoa.trim().isNotEmpty) return;

    final phien = _phienTai;
    _dangNapThem = true;
    _loi = '';
    _loiKhiNapThem = false;
    _baoThayDoi();

    try {
      final kq = await _api.layDanhSach(
        batDau: _tatCa.length,
        soLuong: kichThuocTrang,
      );
      if (_daHuy || phien != _phienTai) return;

      if (kq.isEmpty) {
        _conDuLieu = false;
      } else {
        final daCo = _tatCa.map((b) => b.id).toSet();
        final moi = kq.where((b) => !daCo.contains(b.id)).toList();
        _tatCa = [..._tatCa, ...moi];
        _conDuLieu = kq.length >= kichThuocTrang;
        _dangDungBanSao = false;

        try {
          final luc = await _csdl.luuDanhSach(_tatCa);
          if (_daHuy || phien != _phienTai) return;
          _luuLuc = luc;
        } catch (_) {
          // Không để lỗi ghi cache làm gián đoạn phân trang.
        }
      }
    } on LoiMang catch (e) {
      if (_daHuy || phien != _phienTai) return;
      _loi = e.thongDiep;
      _loiKhiNapThem = true;
    } catch (e) {
      if (_daHuy || phien != _phienTai) return;
      _loi = 'Lỗi không lường trước: $e';
      _loiKhiNapThem = true;
    } finally {
      _dangNapThem = false;
      _baoThayDoi();
    }
  }

  /// Xóa bản sao ngoại tuyến trong SQLite.
  Future<int> xoaBanSaoNgoaiTuyen() async {
    final soDong = await _csdl.xoaHet();
    if (_daHuy) return soDong;
    _luuLuc = null;
    _dangDungBanSao = false;
    _baoThayDoi();
    return soDong;
  }

  /// Thử lại phù hợp với ngữ cảnh: nạp thêm nếu lỗi khi cuộn, làm mới nếu đã
  /// có dữ liệu, hoặc tải lại từ đầu nếu danh sách đang trống.
  Future<void> thuLai() {
    if (_loiKhiNapThem) return napThem();
    if (_tatCa.isNotEmpty) return tai(lamMoi: true);
    return tai();
  }

  void datTuKhoa(String v) {
    if (v == _tuKhoa) return;
    _tuKhoa = v;
    _baoThayDoi();
  }

  void xoaLoi() {
    if (_loi.isEmpty) return;
    _loi = '';
    _baoThayDoi();
  }

  @override
  void dispose() {
    _daHuy = true;
    _api.dong();
    super.dispose();
  }
}
