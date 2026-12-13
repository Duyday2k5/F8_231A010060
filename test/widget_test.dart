import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:f8_tintuc/data/csdl.dart';
import 'package:f8_tintuc/data/dich_vu_api.dart';
import 'package:f8_tintuc/main.dart';
import 'package:f8_tintuc/models/bai_viet.dart';
import 'package:f8_tintuc/state/kho_bai_viet.dart';

class _FakeKhoNgoaiTuyen implements KhoNgoaiTuyen {
  List<BaiViet> _luu;
  DateTime? luuLuc;

  _FakeKhoNgoaiTuyen({List<BaiViet>? banDau, this.luuLuc})
      : _luu = banDau ?? [];

  @override
  Future<DateTime> luuDanhSach(List<BaiViet> ds) async {
    _luu = List.of(ds);
    luuLuc = DateTime(2026, 12, 13, 17, 20);
    return luuLuc!;
  }

  @override
  Future<BanSaoNgoaiTuyen> docBanSao() async {
    return BanSaoNgoaiTuyen(danhSach: List.of(_luu), luuLuc: luuLuc);
  }

  @override
  Future<int> xoaHet() async {
    final n = _luu.length;
    _luu = [];
    luuLuc = null;
    return n;
  }
}

List<Map<String, dynamic>> _taoBaiVietJson(int tuId, int soLuong) {
  return List.generate(soLuong, (i) {
    final id = tuId + i;
    return {
      'id': id,
      'userId': (id % 5) + 1,
      'title': 'Bài viết số $id bằng tiếng Việt',
      'body': 'Nội dung chi tiết của bài viết số $id có dấu tiếng Việt.',
    };
  });
}

http.Response _jsonUtf8(Object data, {int status = 200}) {
  return http.Response.bytes(
    utf8.encode(jsonEncode(data)),
    status,
    // Cố tình không ghi charset=utf-8 để kiểm tra utf8.decode(res.bodyBytes).
    headers: {'content-type': 'application/json'},
  );
}

void main() {
  group('BaiViet & TacGia JSON / SQLite Map', () {
    test('fromJson an toàn và toMap/fromMap giữ nguyên dữ liệu', () {
      final b = BaiViet.fromJson({
        'id': '42',
        'userId': 7.0,
        'title': 123,
        'body': null,
      });
      expect(b.id, 42);
      expect(b.idTacGia, 7);
      expect(b.tieuDe, '123');
      expect(b.noiDung, '');

      final roundTrip = BaiViet.fromMap(b.toMap());
      expect(roundTrip.id, 42);
      expect(roundTrip.idTacGia, 7);
      expect(roundTrip.tieuDe, '123');
      expect(roundTrip.noiDung, '');

      final tg = TacGia.fromJson({'id': null, 'name': '   ', 'email': null});
      expect(tg.id, 0);
      expect(tg.ten, 'Ẩn danh');
      expect(tg.email, '');
    });
  });

  group('DichVuApi', () {
    test('giải mã UTF-8 tiếng Việt và gắn _start/_limit đúng', () async {
      late Uri recordedUri;
      final client = MockClient((req) async {
        recordedUri = req.url;
        return _jsonUtf8(_taoBaiVietJson(31, 2));
      });
      final api = DichVuApi(client: client);
      addTearDown(api.dong);

      final ds = await api.layDanhSach(batDau: 30, soLuong: 2);
      expect(recordedUri.path, '/posts');
      expect(recordedUri.queryParameters, {'_start': '30', '_limit': '2'});
      expect(ds.length, 2);
      expect(ds.first.tieuDe, 'Bài viết số 31 bằng tiếng Việt');
    });

    test('phân biệt SocketException, TimeoutException, 404 và 5xx', () async {
      final apiMatMang = DichVuApi(
        client: MockClient((_) async => throw const SocketException('offline')),
      );
      await expectLater(
        apiMatMang.layDanhSach(),
        throwsA(
          isA<LoiMang>().having(
            (e) => e.thongDiep,
            'thongDiep',
            contains('Không có kết nối mạng'),
          ),
        ),
      );
      apiMatMang.dong();

      final apiQuaHan = DichVuApi(
        hanCho: const Duration(milliseconds: 20),
        client: MockClient((_) async {
          await Future<void>.delayed(const Duration(milliseconds: 100));
          return _jsonUtf8([]);
        }),
      );
      await expectLater(
        apiQuaHan.layDanhSach(),
        throwsA(
          isA<LoiMang>().having(
            (e) => e.thongDiep,
            'thongDiep',
            contains('quá chậm'),
          ),
        ),
      );
      apiQuaHan.dong();

      final api404 = DichVuApi(
        client: MockClient((_) async => http.Response('Not found', 404)),
      );
      await expectLater(
        api404.layTacGia(999),
        throwsA(
          isA<LoiMang>().having((e) => e.thongDiep, 'thongDiep', contains('404')),
        ),
      );
      api404.dong();

      final api503 = DichVuApi(
        client: MockClient((_) async => http.Response('Bad gateway', 503)),
      );
      await expectLater(
        api503.layDanhSach(),
        throwsA(
          isA<LoiMang>().having((e) => e.thongDiep, 'thongDiep', contains('503')),
        ),
      );
      api503.dong();
    });
  });

  group('KhoBaiViet + Bản sao ngoại tuyến + Phân trang', () {
    test('lưu bản sao khi có mạng và đọc lại khi mở app mất mạng', () async {
      final cache = _FakeKhoNgoaiTuyen();
      final khoOnline = KhoBaiViet(
        api: DichVuApi(
          client: MockClient((_) async => _jsonUtf8(_taoBaiVietJson(1, 30))),
        ),
        csdl: cache,
      );
      addTearDown(khoOnline.dispose);

      await khoOnline.tai();
      expect(khoOnline.trangThai, TrangThai.xong);
      expect(khoOnline.dangDungBanSao, isFalse);
      expect(khoOnline.tongSo, 30);

      // Lần mở sau bị mất mạng: tự đọc từ bản sao ngoại tuyến.
      final khoOffline = KhoBaiViet(
        api: DichVuApi(
          client: MockClient((_) async => throw const SocketException('offline')),
        ),
        csdl: cache,
      );
      addTearDown(khoOffline.dispose);

      await khoOffline.tai();
      expect(khoOffline.trangThai, TrangThai.xong);
      expect(khoOffline.dangDungBanSao, isTrue);
      expect(khoOffline.tongSo, 30);
      expect(khoOffline.chuoiLuuLuc, '17:20 · 13/12/2026');

      // Sau khi xóa bản sao, mở mất mạng sẽ vào màn hình lỗi.
      await khoOffline.xoaBanSaoNgoaiTuyen();
      final khoTrong = KhoBaiViet(
        api: DichVuApi(
          client: MockClient((_) async => throw const SocketException('offline')),
        ),
        csdl: cache,
      );
      addTearDown(khoTrong.dispose);

      await khoTrong.tai();
      expect(khoTrong.trangThai, TrangThai.loi);
      expect(khoTrong.loi, contains('Không có kết nối mạng'));
    });

    test('phân trang khi cuộn, lọc cục bộ và giữ dữ liệu cũ khi làm mới lỗi',
        () async {
      var matMang = false;
      final cache = _FakeKhoNgoaiTuyen();
      final client = MockClient((req) async {
        if (matMang) throw const SocketException('offline');
        final start = int.parse(req.url.queryParameters['_start'] ?? '0');
        final limit = int.parse(req.url.queryParameters['_limit'] ?? '30');
        if (start == 0) return _jsonUtf8(_taoBaiVietJson(1, limit));
        return _jsonUtf8(_taoBaiVietJson(31, 5));
      });

      final kho = KhoBaiViet(api: DichVuApi(client: client), csdl: cache);
      addTearDown(kho.dispose);

      await kho.tai();
      expect(kho.tongSo, 30);
      expect(kho.conDuLieu, isTrue);

      await kho.napThem();
      expect(kho.tongSo, 35);
      expect(kho.conDuLieu, isFalse);

      kho.datTuKhoa('số 35');
      expect(kho.danhSach.map((e) => e.id).toList(), [35]);
      kho.datTuKhoa('');

      matMang = true;
      await kho.tai(lamMoi: true);
      expect(kho.trangThai, TrangThai.xong);
      expect(kho.tongSo, 35);
      expect(kho.loi, contains('Không có kết nối mạng'));
    });
  });

  group('Giao diện UngDungTinTuc', () {
    testWidgets('hiển thị danh sách, lọc, vào chi tiết và Back khi đang tải',
        (tester) async {
      final completerTacGia = Completer<http.Response>();
      final cache = _FakeKhoNgoaiTuyen();
      var soLanGoiDanhSach = 0;

      DichVuApi taoApi() => DichVuApi(
            client: MockClient((req) async {
              if (req.url.path == '/posts') {
                soLanGoiDanhSach++;
                return _jsonUtf8([
                  {
                    'id': 1,
                    'userId': 1,
                    'title': 'Tin công nghệ Flutter',
                    'body': 'Nội dung tiếng Việt đầy đủ dấu.',
                  },
                  {
                    'id': 2,
                    'userId': 2,
                    'title': 'Ghi chú lập trình di động',
                    'body': 'Chi tiết bài thứ hai.',
                  },
                ]);
              }
              if (req.url.path == '/users/1') {
                return _jsonUtf8({
                  'id': 1,
                  'name': 'Nguyễn Văn A',
                  'email': 'a@example.com',
                });
              }
              return completerTacGia.future;
            }),
          );

      await tester.pumpWidget(
        UngDungTinTuc(taoApi: taoApi, taoCsdl: () => cache),
      );
      await tester.pumpAndSettle();

      expect(find.text('Bài viết – $mssv'), findsOneWidget);
      expect(find.text('Tin công nghệ Flutter'), findsOneWidget);
      expect(find.text('Ghi chú lập trình di động'), findsOneWidget);

      // Lọc cục bộ không gọi lại API.
      await tester.enterText(find.byType(SearchBar), 'Flutter');
      await tester.pump();
      expect(find.text('Tin công nghệ Flutter'), findsOneWidget);
      expect(find.text('Ghi chú lập trình di động'), findsNothing);
      expect(soLanGoiDanhSach, 1);

      // Xóa bộ lọc và mở bài 1 -> xem tác giả.
      await tester.tap(find.byIcon(Icons.close));
      await tester.pump();
      await tester.tap(find.text('Tin công nghệ Flutter'));
      await tester.pumpAndSettle();
      expect(find.text('Bài #1'), findsOneWidget);
      expect(find.text('Nguyễn Văn A  ·  a@example.com'), findsOneWidget);

      // Quay lại và mở bài 2 (tác giả đang pending), rồi bấm Back ngay.
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ghi chú lập trình di động'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Đang lấy thông tin tác giả…'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      completerTacGia.complete(
        _jsonUtf8({'id': 2, 'name': 'Trần Thị B', 'email': 'b@example.com'}),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('mở app lúc mất mạng hiển thị bản sao ngoại tuyến và mốc giờ lưu',
        (tester) async {
      final cache = _FakeKhoNgoaiTuyen(
        banDau: const [
          BaiViet(
            id: 99,
            idTacGia: 1,
            tieuDe: 'Bài viết đã lưu ngoại tuyến',
            noiDung: 'Đọc bình thường khi không có Wi-Fi.',
          ),
        ],
        luuLuc: DateTime(2026, 12, 13, 17, 20),
      );

      await tester.pumpWidget(
        UngDungTinTuc(
          taoApi: () => DichVuApi(
            client: MockClient(
              (_) async => throw const SocketException('offline'),
            ),
          ),
          taoCsdl: () => cache,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Bài viết đã lưu ngoại tuyến'), findsOneWidget);
      expect(
        find.text(
          'Đang xem ngoại tuyến · dữ liệu đã lưu lúc 17:20 · 13/12/2026',
        ),
        findsOneWidget,
      );
    });
  });
}
