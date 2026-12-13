// lib/main.dart — Lab F8: đọc dữ liệu từ API, quản lý trạng thái, build APK

import 'package:flutter/material.dart';

import 'data/csdl.dart';
import 'data/dich_vu_api.dart';
import 'models/bai_viet.dart';
import 'state/kho_bai_viet.dart';

const String mssv = '231A010060';

void main() {
  // Bắt buộc khi dùng plugin (sqflite) cùng runApp (giống Lab F7).
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const UngDungTinTuc());
}

class UngDungTinTuc extends StatelessWidget {
  final DichVuApi Function()? taoApi;
  final KhoNgoaiTuyen Function()? taoCsdl;

  const UngDungTinTuc({super.key, this.taoApi, this.taoCsdl});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'F8 Tin tức – $mssv',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: const Color(0xFF1C5D99)),
      home: ManDanhSach(taoApi: taoApi, taoCsdl: taoCsdl),
    );
  }
}

// =====================================================================
// Màn hình danh sách
// =====================================================================

class ManDanhSach extends StatefulWidget {
  final DichVuApi Function()? taoApi;
  final KhoNgoaiTuyen Function()? taoCsdl;

  const ManDanhSach({super.key, this.taoApi, this.taoCsdl});

  @override
  State<ManDanhSach> createState() => _ManDanhSachState();
}

class _ManDanhSachState extends State<ManDanhSach> {
  late final KhoBaiViet _kho;
  final TextEditingController _timCtl = TextEditingController();
  final ScrollController _cuonCtl = ScrollController();

  @override
  void initState() {
    super.initState();
    _kho = KhoBaiViet(
      api: widget.taoApi?.call(),
      csdl: widget.taoCsdl?.call(),
    );
    _kho.tai();
    _kho.addListener(_khiKhoDoi);
    _cuonCtl.addListener(_khiCuon);
  }

  void _khiCuon() {
    if (!_cuonCtl.hasClients) return;
    final pos = _cuonCtl.position;
    if (pos.pixels >= pos.maxScrollExtent - 200) {
      _kho.napThem();
    }
  }

  void _khiKhoDoi() {
    // Hiện lỗi dạng SnackBar khi dữ liệu cũ vẫn còn trên màn hình
    // (làm mới hoặc nạp thêm thất bại).
    if (_kho.loi.isNotEmpty && _kho.tongSo > 0 && mounted) {
      final tin = _kho.loi;
      _kho.xoaLoi();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(tin),
            action: SnackBarAction(
              label: 'Thử lại',
              onPressed: _kho.thuLai,
            ),
          ),
        );
    }
  }

  Future<void> _xoaBanSao() async {
    final n = await _kho.xoaBanSaoNgoaiTuyen();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text('Đã xóa $n bài viết trong bản sao ngoại tuyến')),
      );
  }

  @override
  void dispose() {
    _cuonCtl.removeListener(_khiCuon);
    _cuonCtl.dispose();
    _kho.removeListener(_khiKhoDoi);
    _timCtl.dispose();
    _kho.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Bài viết – $mssv'),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Tùy chọn',
            onSelected: (v) {
              if (v == 'xoa_cache') _xoaBanSao();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'xoa_cache',
                child: Text('Xóa bản sao ngoại tuyến'),
              ),
            ],
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(60),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
            child: SearchBar(
              controller: _timCtl,
              hintText: 'Lọc theo tiêu đề hoặc nội dung…',
              leading: const Icon(Icons.search),
              trailing: [
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: _timCtl,
                  builder: (_, val, _) {
                    if (val.text.isEmpty) return const SizedBox.shrink();
                    return IconButton(
                      tooltip: 'Xóa từ khóa',
                      icon: const Icon(Icons.close),
                      onPressed: () {
                        _timCtl.clear();
                        _kho.datTuKhoa('');
                      },
                    );
                  },
                ),
              ],
              onChanged: _kho.datTuKhoa,
            ),
          ),
        ),
      ),

      // ListenableBuilder nghe KhoBaiViet. Mỗi lần kho gọi notifyListeners,
      // chỉ phần body bên trong builder này được vẽ lại.
      body: ListenableBuilder(
        listenable: _kho,
        builder: (context, _) {
          switch (_kho.trangThai) {
            case TrangThai.banDau:
            case TrangThai.dangTai:
              return const Center(child: CircularProgressIndicator());

            case TrangThai.loi:
              return _KhoiLoi(thongDiep: _kho.loi, onThuLai: _kho.tai);

            case TrangThai.xong:
              final ds = _kho.danhSach;
              final dangLoc = _kho.tuKhoa.trim().isNotEmpty;
              final hienChanTrang =
                  !dangLoc && (_kho.dangNapThem || (!_kho.conDuLieu && !_kho.dangDungBanSao));

              final noiDung = ds.isEmpty
                  ? _KhoiTrong(
                      chu: _kho.tongSo == 0
                          ? 'Chưa có bài viết nào.'
                          : 'Không có bài viết nào khớp từ khóa.',
                    )
                  : RefreshIndicator(
                      onRefresh: () => _kho.tai(lamMoi: true),
                      child: ListView.separated(
                        controller: _cuonCtl,
                        // AlwaysScrollable để kéo-làm-mới vẫn chạy khi danh sách ngắn.
                        physics: const AlwaysScrollableScrollPhysics(),
                        itemCount: ds.length + (hienChanTrang ? 1 : 0),
                        separatorBuilder: (_, i) => i >= ds.length - 1
                            ? const SizedBox.shrink()
                            : const Divider(height: 1),
                        itemBuilder: (context, i) {
                          if (i == ds.length) {
                            return _ChanTrangPhanTrang(
                              dangNapThem: _kho.dangNapThem,
                              tongSo: _kho.tongSo,
                            );
                          }
                          final b = ds[i];
                          return ListTile(
                            leading: CircleAvatar(child: Text('${b.id}')),
                            title: Text(
                              b.tieuDe,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            subtitle: Text(
                              b.noiDung,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => ManChiTiet(
                                  baiViet: b,
                                  taoApi: widget.taoApi,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    );

              if (_kho.dangDungBanSao && _kho.chuoiLuuLuc.isNotEmpty) {
                return Column(
                  children: [
                    _ThanhNgoaiTuyen(
                      chuoiLuuLuc: _kho.chuoiLuuLuc,
                      onTaiLai: () => _kho.tai(lamMoi: true),
                    ),
                    Expanded(child: noiDung),
                  ],
                );
              }
              return noiDung;
          }
        },
      ),
    );
  }
}

class _ThanhNgoaiTuyen extends StatelessWidget {
  final String chuoiLuuLuc;
  final VoidCallback onTaiLai;

  const _ThanhNgoaiTuyen({
    required this.chuoiLuuLuc,
    required this.onTaiLai,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          children: [
            Icon(Icons.offline_pin_outlined, size: 18, color: cs.onSecondaryContainer),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Đang xem ngoại tuyến · dữ liệu đã lưu lúc $chuoiLuuLuc',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: cs.onSecondaryContainer,
                    ),
              ),
            ),
            TextButton(
              onPressed: onTaiLai,
              child: const Text('Tải lại'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChanTrangPhanTrang extends StatelessWidget {
  final bool dangNapThem;
  final int tongSo;

  const _ChanTrangPhanTrang({
    required this.dangNapThem,
    required this.tongSo,
  });

  @override
  Widget build(BuildContext context) {
    if (dangNapThem) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: 10),
            Text('Đang nạp thêm bài viết…'),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Center(
        child: Text(
          'Đã hiển thị tất cả $tongSo bài viết',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
    );
  }
}

class _KhoiLoi extends StatelessWidget {
  final String thongDiep;
  final VoidCallback onThuLai;

  const _KhoiLoi({required this.thongDiep, required this.onThuLai});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.wifi_off,
              size: 56,
              color: Theme.of(context).disabledColor,
            ),
            const SizedBox(height: 12),
            Text(thongDiep, textAlign: TextAlign.center),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: onThuLai,
              icon: const Icon(Icons.refresh),
              label: const Text('Thử lại'),
            ),
          ],
        ),
      ),
    );
  }
}

class _KhoiTrong extends StatelessWidget {
  final String chu;

  const _KhoiTrong({required this.chu});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Text(chu, textAlign: TextAlign.center),
      ),
    );
  }
}

// =====================================================================
// Màn hình chi tiết — gọi thêm MỘT API nữa để lấy tác giả
// =====================================================================

class ManChiTiet extends StatefulWidget {
  final BaiViet baiViet;
  final DichVuApi Function()? taoApi;

  const ManChiTiet({
    super.key,
    required this.baiViet,
    this.taoApi,
  });

  @override
  State<ManChiTiet> createState() => _ManChiTietState();
}

class _ManChiTietState extends State<ManChiTiet> {
  late final DichVuApi _api;
  late final Future<TacGia> _tacGia;

  @override
  void initState() {
    super.initState();
    _api = widget.taoApi?.call() ?? DichVuApi();
    // Tạo Future MỘT LẦN ở đây. Nếu viết future: _api.layTacGia(...) ngay
    // trong build thì mỗi lần vẽ lại là thêm một lần gọi mạng.
    _tacGia = _api.layTacGia(widget.baiViet.idTacGia);
  }

  @override
  void dispose() {
    _api.dong();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.baiViet;
    return Scaffold(
      appBar: AppBar(title: Text('Bài #${b.id}')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(b.tieuDe, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 12),
          FutureBuilder<TacGia>(
            future: _tacGia,
            builder: (context, snap) {
              if (snap.connectionState == ConnectionState.waiting) {
                return const Row(
                  children: [
                    SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    SizedBox(width: 8),
                    Text('Đang lấy thông tin tác giả…'),
                  ],
                );
              }
              if (snap.hasError) {
                return Text(
                  'Không lấy được tác giả: ${snap.error}',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                );
              }
              final tg = snap.data!;
              return Row(
                children: [
                  const Icon(Icons.person_outline, size: 18),
                  const SizedBox(width: 6),
                  Expanded(child: Text('${tg.ten}  ·  ${tg.email}')),
                ],
              );
            },
          ),
          const Divider(height: 32),
          Text(b.noiDung, style: Theme.of(context).textTheme.bodyLarge),
        ],
      ),
    );
  }
}
