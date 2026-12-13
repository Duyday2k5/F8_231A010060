# F8 Tin tức (`f8_tintuc`)

Bài thực hành **Lab F8** – Môn **INT4211: Lập trình trên các thiết bị di động**  
- **Sinh viên:** Nguyễn Nhật Duy (`231A010060`) · Lớp `261INT421106`  
- **GitHub:** `https://github.com/Duyday2k5/F8_231A010060`

Ứng dụng Flutter đọc dữ liệu từ API công khai (`https://jsonplaceholder.typicode.com`), quản lý trạng thái bằng `ChangeNotifier` + `ListenableBuilder`, lưu bản sao ngoại tuyến bằng `sqflite` (nối từ Lab F7), hỗ trợ phân trang khi cuộn, và đóng gói APK release.

## Tính năng chính

- **Gọi REST API tách tầng (`DichVuApi`)**:
  - Lấy danh sách bài viết (`/posts?_start=...&_limit=...`) và thông tin tác giả (`/users/{id}`).
  - Đặt hạn chờ (`15s`), giải mã UTF-8 từ `res.bodyBytes`, parse JSON an toàn trong `fromJson`.
  - Phân biệt lỗi mạng và mã phản hồi: mất mạng (`SocketException`), quá hạn chờ (`TimeoutException`), `http.ClientException`, `404`, `5xx`.
- **Quản lý trạng thái (`KhoBaiViet` + `ListenableBuilder`)**:
  - Đủ 4 trạng thái: đang tải, lỗi (kèm nút `Thử lại`), rỗng, có dữ liệu.
  - Kéo để làm mới (`RefreshIndicator`): giữ lại danh sách cũ và hiện `SnackBar` nếu làm mới thất bại.
  - Lọc bài viết cục bộ theo tiêu đề/nội dung bằng `SearchBar` (kèm nút xóa nhanh) mà không gọi lại API.
  - **Nâng cao 1 – Bản sao ngoại tuyến bằng `sqflite` (`Csdl`, nối Lab F7)**: sau khi tải hoặc nạp thêm thành công từ API, tự động lưu danh sách kèm mốc thời gian vào SQLite (`tin_tuc_ngoai_tuyen.db`); khi mở app lúc mất mạng sẽ đọc từ SQLite và hiển thị thanh thông báo `"Đang xem ngoại tuyến · dữ liệu đã lưu lúc HH:mm · dd/MM/yyyy"` kèm nút `Tải lại`.
  - **Nâng cao 2 – Phân trang khi cuộn**: tự động tải thêm trang tiếp theo khi cuộn gần cuối danh sách, tách biệt trạng thái `dangNapThem` với lần tải đầu.
- **Màn hình chi tiết (`ManChiTiet`)**:
  - Khởi tạo `Future<TacGia>` một lần trong `initState()` và hiển thị bằng `FutureBuilder`.
- **Cấu hình Android Release**:
  - Khai báo đầy đủ quyền `INTERNET` và `ACCESS_NETWORK_STATE`, `android:label="F8 Tin tức 231A010060"` trong `android/app/src/main/AndroidManifest.xml`.

## Thư viện chính (`pubspec.yaml`)

- `http: ^1.7.0` — gọi REST API
- `sqflite: ^2.4.7` & `path: ^1.9.1` — lưu bản sao ngoại tuyến trong SQLite (nối từ F7)

## Cấu trúc thư mục `lib/` & kiểm thử

```text
lib/
├── main.dart                  # UngDungTinTuc, ManDanhSach, ManChiTiet
├── models/
│   └── bai_viet.dart          # Model BaiViet, TacGia & fromJson / toMap / fromMap
├── data/
│   ├── dich_vu_api.dart       # DichVuApi, LoiMang
│   └── csdl.dart              # Csdl (sqflite singleton nối từ Lab F7)
└── state/
    └── kho_bai_viet.dart      # KhoBaiViet (ChangeNotifier) & enum TrangThai
test/
└── widget_test.dart           # 7 Unit test & Widget test (MockClient + _FakeKhoNgoaiTuyen)
```

## Cách kiểm thử bản sao ngoại tuyến (`sqflite`)

1. **Khi đã có bản sao**: Mở app khi có mạng để lưu dữ liệu vào SQLite → bật chế độ máy bay → đóng hẳn app và mở lại → danh sách vẫn hiển thị kèm thanh `"Đang xem ngoại tuyến · dữ liệu đã lưu lúc …"`.
2. **Khi chưa có bản sao (Ca 2)**: Mở menu `⋮` ở góc phải `AppBar` → chọn **Xóa bản sao ngoại tuyến** → bật chế độ máy bay → mở lại app → hiển thị màn hình lỗi mất mạng kèm nút **Thử lại**.

## Lệnh chạy, kiểm tra & build APK

```powershell
# Cài phụ thuộc
flutter pub get

# Phân tích mã nguồn (0 issues) & chạy test (7/7 passed)
flutter analyze
flutter test

# Chạy trên máy ảo / thiết bị
flutter run

# Build APK bản release
flutter build apk --release
```

Tệp APK bản release (`version: 1.0.0+1`) nằm tại `build/app/outputs/flutter-apk/app-release.apk`.
