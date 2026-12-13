// lib/data/dich_vu_api.dart
//
// Tầng gọi mạng. Đây là NƠI DUY NHẤT trong app biết tới địa chỉ URL
// và cách giải mã JSON. Màn hình chỉ gọi layDanhSach() / layTacGia().

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../models/bai_viet.dart';

/// Lỗi của riêng tầng mạng, có thông điệp đọc được bằng tiếng Việt.
/// Ném kiểu này ra ngoài thay vì để SocketException lọt lên màn hình.
class LoiMang implements Exception {
  final String thongDiep;
  const LoiMang(this.thongDiep);

  @override
  String toString() => thongDiep;
}

class DichVuApi {
  // Không để dấu / ở cuối, vì bên dưới tự ghép '/posts' hoặc '/users/$id'.
  static const String _goc = 'https://jsonplaceholder.typicode.com';

  // Mạng di động có thể treo rất lâu mà không báo lỗi. Luôn đặt hạn chờ.
  static const Duration _hanChoMacDinh = Duration(seconds: 15);

  final http.Client _client;
  final Duration hanCho;

  DichVuApi({http.Client? client, this.hanCho = _hanChoMacDinh})
      : _client = client ?? http.Client();

  Future<List<BaiViet>> layDanhSach({
    int batDau = 0,
    int soLuong = 30,
  }) async {
    final uri = Uri.parse('$_goc/posts').replace(
      // Dùng queryParameters thay vì tự nối chuỗi: tự mã hóa dấu cách
      // và ký tự tiếng Việt cho đúng.
      queryParameters: {
        '_start': '$batDau',
        '_limit': '$soLuong',
      },
    );

    final body = await _get(uri);
    final ds = jsonDecode(body);
    if (ds is! List) {
      throw const LoiMang('Máy chủ trả về dữ liệu không đúng định dạng');
    }
    return ds
        .whereType<Map<String, dynamic>>()
        .map(BaiViet.fromJson)
        .toList();
  }

  Future<TacGia> layTacGia(int id) async {
    final body = await _get(Uri.parse('$_goc/users/$id'));
    final m = jsonDecode(body);
    if (m is! Map<String, dynamic>) {
      throw const LoiMang('Không đọc được thông tin tác giả');
    }
    return TacGia.fromJson(m);
  }

  /// Phần chung của mọi lời gọi GET: bắt lỗi mạng, kiểm tra mã trạng thái,
  /// giải mã UTF-8.
  Future<String> _get(Uri uri) async {
    http.Response res;
    try {
      res = await _client.get(uri).timeout(hanCho);
    } on SocketException {
      // Không có mạng, hoặc không phân giải được tên miền.
      throw const LoiMang('Không có kết nối mạng. Kiểm tra Wi-Fi hoặc 4G.');
    } on TimeoutException {
      throw const LoiMang('Máy chủ phản hồi quá chậm. Thử lại sau.');
    } on http.ClientException catch (e) {
      throw LoiMang('Lỗi kết nối: ${e.message}');
    }

    if (res.statusCode == 404) {
      throw const LoiMang('Không tìm thấy dữ liệu (404)');
    }
    if (res.statusCode >= 500) {
      throw LoiMang('Máy chủ đang lỗi (${res.statusCode}). Thử lại sau.');
    }
    if (res.statusCode != 200) {
      throw LoiMang('Yêu cầu thất bại (mã ${res.statusCode})');
    }

    // res.body giải mã theo charset ghi trong header; nhiều máy chủ ghi sai
    // hoặc không ghi, khiến tiếng Việt bị vỡ.
    // utf8.decode trên bodyBytes là cách chắc chắn.
    return utf8.decode(res.bodyBytes);
  }

  void dong() => _client.close();
}
