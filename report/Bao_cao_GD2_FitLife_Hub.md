# Báo cáo Giai đoạn 2 – FitLife Hub (Cơ sở dữ liệu nâng cao)

Ngày 08/12/2026

|  |  |
| --- | --- |
| Trường | Trường Đại học Khoa học Tự nhiên, ĐHQG TP.HCM – Khoa Công nghệ Thông tin |
| Môn học | CSC12002 – Cơ sở dữ liệu nâng cao |
| Mã đồ án / mã nhóm | 2627.ADB.01 / 2627.ADB.CLC15 |
| Lớp | 24HTTT2 |
| Giảng viên | Hồ Thị Hoàng Vy, Tiết Gia Hồng |
| Sinh viên | 23127321 – Vũ Anh; 24127093 – Trần Nguyễn Đình Nhân; 24127464 – Nguyễn Phạm Minh Ngọc |

Nhóm cài đặt CSDL FitLife Hub (27 bảng, 3 triệu lượt check-in) trên SQL Server và đo 10 kịch bản trước và sau tối ưu. Các truy vấn trên đường nóng (KB01–KB04) giảm từ hàng chục mili-giây xuống dưới khoảng 1 ms. VĐ2 (trùng lịch PT khi đặt đồng thời) đã được chặn: 8 lịch trùng còn 1. VĐ5 (hoa hồng theo chi nhánh) tính đúng chi nhánh tại ngày tập.

> **Cách đọc số liệu.** Số đo ở mục 4 là **số đo sơ bộ trên một máy phát triển**: một người dùng, cache ấm, đo phía client, lấy trung vị 7 lần sau 1 lần khởi động. "Logical reads" lấy từ bộ đếm phiên của SQL Server. Dữ liệu là **dữ liệu tổng hợp** do script sinh, nên các tỷ lệ chỉ để minh họa. Toàn bộ quy trình đã được **chạy lại trên máy thứ hai** (mục 4.8). Logical reads khớp sát giữa hai máy; thời gian tuyệt đối thì khác nhau theo máy.

## 1. Thông tin nhóm, phân công, mức độ hoàn thành

| Thành viên | MSSV | Cụm vấn đề | Kịch bản | Vai trò chung |
| --- | --- | --- | --- | --- |
| Vũ Anh | 23127321 | VĐ1 Check-in giờ cao điểm, VĐ4 Điểm/hạng khi thanh toán | KB01, KB02, KB03, KB04 | Ma trận tham chiếu, mẫu phân tích truy vấn |
| Nguyễn Phạm Minh Ngọc | 24127464 | VĐ3 Log lớn và báo cáo chậm, VĐ5 Lịch sử công tác và hoa hồng | KB07, KB08, KB10 | Script tạo CSDL, sinh dữ liệu |
| Trần Nguyễn Đình Nhân | 24127093 | VĐ2 Chống trùng lịch PT (giao dịch đồng thời) | KB05, KB06, KB09 | Khung ứng dụng Streamlit, ghép báo cáo |

**Mức độ hoàn thành** (theo lộ trình T1–T5 trong kế hoạch):

| Hạng mục | Trạng thái | Ghi chú |
| --- | --- | --- |
| Lược đồ SQL Server (27 bảng), chạy được từ CSDL trống | Xong | `01_schema (1).sql`, bản vá của Ngọc ngày 28/11 |
| Thiết kế mức logic (khóa, PTH, dạng chuẩn, ràng buộc) | Xong | Mục 2.2 |
| Sinh dữ liệu lớn (80.000 hội viên, 3 triệu lượt check-in) | Xong | `GD2/datagen/02_seed_data_v2.py`, 4,5 phút |
| Phân vùng, bảng tổng hợp, trigger, thủ tục (KB01–KB10) | Xong | `GD2/sql/*.sql` |
| Đo trước/sau 10 kịch bản, kiểm thử đúng đắn, thử đồng thời | Xong, đã chạy lại trên máy thứ hai | Mục 4 |
| Ảnh chụp STATISTICS IO và execution plan thực tế trước/sau | Xong | Mục 4.3b; file `.sqlplan` mở được bằng SSMS |
| Ứng dụng Streamlit (9 trang, mọi thao tác gọi stored procedure) | Xong | Mục 5 |
| Ảnh minh chứng phân công (file kế hoạch, Zalo), video demo dự phòng | Chưa | Nhóm tự chụp và quay |
| Đánh giá cá nhân | Chưa | Từng thành viên tự viết (mục 6) |

**Đánh giá đóng góp.** Ba thành viên chia đều công việc: mỗi người phụ trách một cụm vấn đề trọn vẹn, từ phân tích truy vấn, index/phân vùng/thủ tục, đo trước/sau, kiểm thử đến trang ứng dụng tương ứng. Ngoài ra mỗi người có một vai trò chung và rà soát chéo phần của hai người còn lại. Cả ba đều tham gia đủ các giai đoạn: quan niệm và đặc tả ở GĐ1 (Phần A/B/C), logic, vật lý và cài đặt ở GĐ2.

| Thành viên | MSSV | Nội dung đóng góp GĐ2 | Mức đóng góp |
| --- | --- | --- | --- |
| Vũ Anh | 23127321 | VĐ1, VĐ4 (KB01–KB04); ma trận tham chiếu, mẫu phân tích truy vấn; rà soát chéo | 100% |
| Nguyễn Phạm Minh Ngọc | 24127464 | VĐ3, VĐ5 (KB07, KB08, KB10); script tạo CSDL, sinh dữ liệu, phân vùng; rà soát chéo | 100% |
| Trần Nguyễn Đình Nhân | 24127093 | VĐ2 (KB05, KB06, KB09); ứng dụng Streamlit, ghép báo cáo, kiểm chứng trên máy thứ hai; rà soát chéo | 100% |

**Công cụ quản lý phân công và theo dõi tiến độ.**

- **File kế hoạch (Markdown):** chia công việc theo cụm vấn đề và theo tuần (T1–T5), ghi rõ ai phụ trách, sản phẩm cần giao và hạn. Đây là bản phân công chính của nhóm.
- **Zalo:** giao việc theo file kế hoạch, nhắc hạn, gửi gói bài và trao đổi hằng ngày (như ở GĐ1, mục D.1).
- **GitHub** (repo `caubanhan/csdlnc_us`): lưu mã nguồn và lịch sử thay đổi; nhánh `main` được bảo vệ, mọi thay đổi đi qua pull request.

**Ảnh minh chứng phân công (file kế hoạch và nhóm Zalo):** **\[cần chèn ảnh\]**

## 2. Tóm tắt GĐ1 và các chỗ đã vá lược đồ

### 2.1 Tóm tắt GĐ1

Báo cáo GĐ1 ("Đồ án FitLife Hub – Giai đoạn 1: Mô tả hệ thống và Thiết kế mức quan niệm", 18/11/2026) gồm:

- **Phần A – Quy trình nghiệp vụ** (Nhân): 8 quy trình QT01–QT08, gồm đăng ký hội viên, mua gói và thanh toán, check-in/check-out, đặt/hoàn thành/hủy lịch PT, bán sản phẩm và tồn kho, tích điểm và xét hạng, điều chuyển nhân sự, báo cáo. Có bảng vai trò và đối chiếu 5 vấn đề của đề.
- **Phần B – Dữ liệu, ràng buộc, chức năng, tần suất** (Vũ): đặc tả dữ liệu, 55 ràng buộc RB01–RB55, 39 chức năng CN01–CN39 kèm tần suất và mức độ cao/trung bình/thấp, cùng phân tích 5 vấn đề. Cơ sở ước lượng: 12 chi nhánh, 36.000 hội viên, 120 PT, khoảng 16.000 lượt quét cổng/ngày (10.000 trong 17h–20h), khoảng 600 hóa đơn/ngày.
- **Phần C – Thiết kế mức quan niệm** (Ngọc): sơ đồ ER/EER (chuyên hóa nhân viên thành HLV và nhân viên vận hành, thực thể yếu), bảng mối kết hợp và bản số, đặc tả thực thể, giải thích các lựa chọn thiết kế (lưu lịch sử công tác, chốt chi nhánh dạy và hoa hồng tại từng buổi, lưu sẵn điểm và chi tiêu, tách nhật ký check-in…), và các ràng buộc chưa biểu diễn được trên ER.

**Sơ đồ ER/EER** (trích từ báo cáo GĐ1, Phần C mục 2.5). Sơ đồ được chia thành 6 cụm. Thực thể vẽ khung xám nét đứt là thực thể đã mô tả đầy đủ ở hình khác; bản số ghi theo dạng (min, max) sát thực thể.

![Hình 1 – Nhân sự, chuyên hóa và lịch sử công tác](er/hinh_1.png)

![Hình 2 – Hội viên, xét hạng và điểm Loyalty](er/hinh_2.png)

![Hình 3 – Chi nhánh, dịch vụ và tồn kho](er/hinh_3.png)

![Hình 4 – Hóa đơn, bán sản phẩm và thanh toán](er/hinh_4.png)

![Hình 5 – Gói dịch vụ và lịch PT](er/hinh_5.png)

![Hình 6 – Check-in và thiết bị](er/hinh_6.png)

Tần suất của 10 kịch bản GĐ2 lấy trực tiếp từ bảng chức năng của Phần B (cột "Chức năng GĐ1" ở mục 3.1). GĐ2 chuyển ER/EER thành lược đồ quan hệ (mục 2.2), cài đặt trên SQL Server và vá các điểm bên dưới.

**Các chỗ đã vá lược đồ khi cài đặt:**

| Vá lược đồ | Lý do | Trạng thái |
| --- | --- | --- |
| Thêm `TONG_HOP_CHECKIN`, `TONG_HOP_DOANH_THU` | Bảng tổng hợp cho VĐ3 | Có trong schema |
| Thêm `DANH_GIA_PT`, `THIET_BI_CUA`, `LICH_SU_TON_KHO`, `CN_DICH_VU`, `GHI_NHAN_SUA_TRANG_THAI` | Chức năng CN07, CN28, ghi cửa/thiết bị khi check-in, CN17, CN37 | Có trong schema (tổng 27 bảng) |
| `HOI_VIEN`: Email, CCCD (UNIQUE), GioiTinh, NgaySinh, NgayDangKy | Tra cứu KB04, hồ sơ | Có |
| `CHI_NHANH`: SDT, GioMoCua, GioDongCua, SucChua | Tính tỷ lệ lấp đầy, kiểm tra giờ vào cổng | Có |
| `HOA_DON`: TongTruocGiam, GiamGia | Doanh thu, điểm | Có |
| `NHAT_KY_CHECKIN`: `MaCheckIn BIGINT IDENTITY`, PK `(ThoiGianVao, MaCheckIn)` | Phân vùng theo tháng | Có |
| CHECK cho các cột trạng thái | Ràng buộc B.2 | Có (hàng chục ràng buộc CHECK) |
| **Phát hiện trong GĐ2:** `UQ_LICH_HEN_THAYTHE UNIQUE (MaLichHenCu)` chỉ cho một giá trị NULL | Script sinh dữ liệu dừng giữa chừng | Đổi thành filtered unique index `WHERE MaLichHenCu IS NOT NULL` (có trong `01_schema (1).sql`) |

### 2.2 Thiết kế mức logic

Báo cáo GĐ1 dừng ở mức quan niệm. Mục này bổ sung phần chuyển ER/EER sang lược đồ quan hệ, xác định khóa, phụ thuộc hàm (PTH) và dạng chuẩn, theo yêu cầu của đề. Lược đồ cài đặt nằm ở `01_schema.sql`, gồm 27 quan hệ. Khóa chính được in đậm. Mọi quan hệ đều có PTH hiển nhiên *khóa → toàn bộ thuộc tính*, nên bảng dưới chỉ ghi các PTH **ngoài** điều đó.

**Quy tắc chuyển đổi đã dùng.**

- Thực thể mạnh thành quan hệ, lấy mã làm khóa.
- Chuyên hóa NHAN\_VIEN (rời nhau, toàn phần) thành ba quan hệ chung khóa `MaNV`.
- Mối kết hợp nhiều–nhiều (chi nhánh–dịch vụ, chi nhánh–sản phẩm) thành quan hệ có khóa ghép.
- Thực thể yếu (thanh toán, lịch sử điểm, lịch sử xét hạng, lịch sử công tác) lấy khóa của thực thể chủ cộng khóa riêng phần.
- Mối kết hợp một–một (quản lý chi nhánh) thành quan hệ riêng với hai khóa ứng viên.

| Quan hệ | Khóa (in đậm = khóa chính) | Khóa ngoại | PTH ngoài khóa | Dạng chuẩn |
| --- | --- | --- | --- | --- |
| CHI\_NHANH | **MaCN** | – | – | BCNF |
| DICH\_VU\_TIEN\_ICH | **MaDV**; TenDV | – | TenDV → MaDV, MoTa (khóa ứng viên) | BCNF |
| CN\_DICH\_VU | **(MaCN, MaDV)** | MaCN, MaDV | – | BCNF |
| HANG\_HOI\_VIEN | **MaHang**; TenHang | – | TenHang → … (khóa ứng viên) | BCNF |
| HOI\_VIEN | **MaHV**; SDT; CCCD; MaTheTuQR | MaHangHienTai | SDT, CCCD, MaTheTuQR → … (khóa ứng viên) | BCNF |
| LICH\_SU\_XET\_HANG | **(MaHV, KyXet)** | MaHV, MaHangMoi | – | BCNF |
| NHAN\_VIEN | **MaNV**; SDT | – | SDT → … (khóa ứng viên) | BCNF |
| HUAN\_LUYEN\_VIEN | **MaNV** | MaNV | – | BCNF |
| NV\_VAN\_HANH | **MaNV** | MaNV | – | BCNF |
| LICH\_SU\_CONG\_TAC | **(MaNV, TuNgay)** | MaNV, MaCN, NguoiDuyetMaNV | – | BCNF |
| QUAN\_LY\_CN | **MaCN**; MaNV | MaCN, MaNV | MaNV → MaCN (khóa ứng viên) | BCNF |
| GOI\_DICH\_VU | **MaGoi** | – | – | BCNF |
| SAN\_PHAM | **MaSP** | – | – | BCNF |
| TON\_KHO\_CN | **(MaCN, MaSP)** | MaCN, MaSP | – | BCNF |
| LICH\_SU\_TON\_KHO | **MaGD** | MaCN, MaSP, MaNVThucHien | – | BCNF |
| HOA\_DON | **MaHD** | MaHV, MaCNLap, MaNVLap | (TongTruocGiam, GiamGia) → TongThanhToan | **2NF** (có chủ đích) |
| DANG\_KY\_GOI | **MaDK** | MaHV, MaGoi, MaHD | (MaGoi, NgayBatDau) → NgayKetThuc (RB08, qua ThoiHanNgay của gói) | **2NF** (có chủ đích) |
| CHI\_TIET\_BAN\_SP | **(MaHD, MaSP)** | MaHD, MaSP | – (DonGiaBan là giá chốt lúc bán, không phụ thuộc MaSP) | BCNF |
| THANH\_TOAN | **(MaHD, LanTT)** | MaHD | – | BCNF |
| LICH\_SU\_DIEM | **(MaHV, MaGDDiem)** | MaHV, MaHD, MaNVDieuChinh | – | BCNF |
| LICH\_HEN\_PT | **MaLichHen** | MaDK, MaPT, MaCNDay, MaLichHenCu | (MaPT, NgayTap) → MaCNDay (RB39, RB41) | **2NF** (có chủ đích) |
| DANH\_GIA\_PT | **MaLichHen** | MaLichHen | – | BCNF |
| GHI\_NHAN\_SUA\_TRANG\_THAI | **(MaLichHen, ThoiGian)** | MaLichHen, MaNVQuanLy | – | BCNF |
| THIET\_BI\_CUA | **MaThietBi** | MaCN | – | BCNF |
| NHAT\_KY\_CHECKIN | **(ThoiGianVao, MaCheckIn)**; MaCheckIn | MaHV, MaDK, MaCN, MaThietBi, MaNVXacNhan | MaDK → MaHV | **2NF** (có chủ đích) |
| TONG\_HOP\_CHECKIN | **(MaCN, Ngay, KhungGio)** | MaCN | – | BCNF (dữ liệu dẫn xuất) |
| TONG\_HOP\_DOANH\_THU | **(MaCN, Ngay, LoaiDoanhThu)** | MaCN | – | BCNF (dữ liệu dẫn xuất) |

**Giải thích bốn quan hệ chưa đạt 3NF.** Cả bốn đều đạt 2NF, vì không có thuộc tính nào phụ thuộc vào một phần của khóa. Chúng chưa đạt 3NF vì có một thuộc tính không khóa phụ thuộc bắc cầu vào khóa. Đây là **phi chuẩn hóa có chủ đích**, mỗi trường hợp phục vụ một vấn đề của đề:

1. **HOA\_DON.TongThanhToan** = TongTruocGiam − GiamGia. Cột này được lưu sẵn để báo cáo doanh thu và việc cộng chi tiêu (KB03, KB08) không phải tính lại. Bảo vệ: thủ tục thanh toán là nơi duy nhất ghi ba cột này. Có thể chuẩn hóa hoàn toàn bằng cột tính toán (`AS (TongTruocGiam - GiamGia) PERSISTED`); nhóm ghi nhận đây là hướng cải tiến.
2. **DANG\_KY\_GOI.NgayKetThuc** suy được từ NgayBatDau và ThoiHanNgay của gói (RB08). Cột này được lưu sẵn vì KB01 lọc theo khoảng `NgayKetThuc ≥ hôm nay` qua index `(MaHV, TrangThaiGoi, NgayKetThuc)`. Nếu tính lại ở mỗi lượt quét thì truy vấn không dùng Seek được nữa.
3. **LICH\_HEN\_PT.MaCNDay** suy được từ (MaPT, NgayTap) qua LICH\_SU\_CONG\_TAC. Đây chính là lời giải của VĐ5: chi nhánh dạy được **chốt tại thời điểm hoàn thành buổi**, nên hoa hồng không đổi nếu về sau lịch sử công tác bị sửa (GĐ1, Phần C mục 5.2). Bảo vệ: `sp_KiemTraChiNhanhDay` và bất biến "chi nhánh dạy khớp lịch sử công tác" (mục 4.1).
4. **NHAT\_KY\_CHECKIN.MaHV** suy được từ MaDK. Cột này vẫn phải lưu vì hai lý do: lượt bị từ chối có MaDK = NULL nhưng vẫn phải biết ai đã quét (RB17), và index lượt đang mở theo MaHV phục vụ KB01.

**Thuộc tính dẫn xuất liên quan hệ.** Ngoài bốn PTH trên, một số cột được tính từ quan hệ khác:

- HOI\_VIEN.DiemHienTai (từ LICH\_SU\_DIEM, RB37);
- HOI\_VIEN.ChiTieuKy (từ HOA\_DON, RB36);
- DANG\_KY\_GOI.SoBuoiPTConLai (từ LICH\_HEN\_PT, RB25);
- TON\_KHO\_CN.SoLuongTon (từ LICH\_SU\_TON\_KHO, RB52);
- hai bảng TONG\_HOP\_\*.

Chúng không vi phạm dạng chuẩn của từng quan hệ, nhưng tạo dư thừa giữa các quan hệ. Mỗi cột chỉ do một thủ tục duy nhất cập nhật và có một phép đối soát; 10 bất biến ở mục 4.1 kiểm các cột này trên toàn bảng.

**Kết luận dạng chuẩn.** 23/27 quan hệ đạt BCNF; 4 quan hệ đạt 2NF do phi chuẩn hóa có chủ đích. Như vậy cả lược đồ ở dạng chuẩn **2NF**, và mỗi chỗ dư thừa đều có lý do cùng cơ chế bảo vệ như trên. Nếu bỏ bốn PTH đó (tách quan hệ hoặc tính lại khi đọc), lược đồ sẽ đạt BCNF, nhưng KB01, KB03, KB08, KB10 mất lợi ích hiệu năng đã đo ở mục 4.3.

#### Mô tả một số ràng buộc chính (bối cảnh – nội dung – bảng tầm ảnh hưởng)

Ký hiệu trong bảng tầm ảnh hưởng: **+** = thao tác có thể vi phạm, cần kiểm tra; **−** = không vi phạm; **+(cột)** = chỉ khi sửa các cột đó.

**RB19 – Chống trùng lịch PT (VĐ2).**

- Bối cảnh: LICH\_HEN\_PT.
- Nội dung: ∀ l1, l2 ∈ LICH\_HEN\_PT, l1 ≠ l2, l1.TrangThaiLich ≠ 'Hủy', l2.TrangThaiLich ≠ 'Hủy', l1.MaPT = l2.MaPT, l1.NgayTap = l2.NgayTap ⇒ l1.GioKetThuc ≤ l2.GioBatDau ∨ l2.GioKetThuc ≤ l1.GioBatDau.
- Cài đặt: khóa UPDLOCK/HOLDLOCK trong `sp_DatLichPT` chặn trường hợp chồng một phần; UNIQUE lọc `(MaPT, NgayTap, GioBatDau) WHERE TrangThaiLich <> N'Hủy'` chặn trường hợp cùng giờ bắt đầu.

| Quan hệ | Thêm | Xóa | Sửa |
| --- | --- | --- | --- |
| LICH\_HEN\_PT | + | − | +(MaPT, NgayTap, GioBatDau, GioKetThuc, TrangThaiLich) |

**RB25 + RB11 – Số buổi PT còn lại khớp lịch.**

- Bối cảnh: DANG\_KY\_GOI, GOI\_DICH\_VU, LICH\_HEN\_PT.
- Nội dung: ∀ d ∈ DANG\_KY\_GOI có gói loại 'PT 1-1': d.SoBuoiPTConLai = g.TongBuoiPT − card({l ∈ LICH\_HEN\_PT : l.MaDK = d.MaDK ∧ l.TrangThaiLich ≠ 'Hủy'}) và 0 ≤ d.SoBuoiPTConLai ≤ g.TongBuoiPT.
- Cài đặt: CHECK `SoBuoiPTConLai >= 0`; việc trừ và hoàn buổi nằm trong cùng giao dịch với việc tạo/hủy lịch (`sp_DatLichPT`, `sp_HuyLichPT`).

| Quan hệ | Thêm | Xóa | Sửa |
| --- | --- | --- | --- |
| DANG\_KY\_GOI | + | − | +(SoBuoiPTConLai, MaGoi) |
| GOI\_DICH\_VU | − | − | +(TongBuoiPT) |
| LICH\_HEN\_PT | + | + | +(MaDK, TrangThaiLich) |

**RB15 – Mỗi hội viên có tối đa một lượt check-in hợp lệ đang mở (VĐ1).**

- Bối cảnh: NHAT\_KY\_CHECKIN.
- Nội dung: ∀ n1, n2 ∈ NHAT\_KY\_CHECKIN, n1 ≠ n2, n1.MaHV = n2.MaHV, n1.KetQuaXacThuc ∈ {'Hợp lệ','Thủ công'}, n2.KetQuaXacThuc ∈ {'Hợp lệ','Thủ công'} ⇒ n1.ThoiGianRa ≠ NULL ∨ n2.ThoiGianRa ≠ NULL.
- Cài đặt: `sp_CheckIn` khóa dòng hội viên rồi kiểm tra qua index lọc lượt đang mở.

| Quan hệ | Thêm | Xóa | Sửa |
| --- | --- | --- | --- |
| NHAT\_KY\_CHECKIN | + | − | +(ThoiGianRa, KetQuaXacThuc, MaHV) |

**RB36 + RB37 – Điểm và chi tiêu lưu sẵn khớp lịch sử (VĐ4).**

- Bối cảnh: HOI\_VIEN, LICH\_SU\_DIEM, HOA\_DON.
- Nội dung: ∀ h ∈ HOI\_VIEN: h.DiemHienTai = Σ {d.SoDiemThayDoi : d ∈ LICH\_SU\_DIEM, d.MaHV = h.MaHV} ≥ 0, và h.ChiTieuKy = Σ {x.TongThanhToan : x ∈ HOA\_DON, x.MaHV = h.MaHV, x.TrangThaiHD = 'Đã thanh toán', x thuộc kỳ hiện tại}.
- Cài đặt: `sp_ThanhToanHoaDon` cộng dồn O(1) trong cùng giao dịch; `sp_DoiSoatDiemHang` đối soát.

| Quan hệ | Thêm | Xóa | Sửa |
| --- | --- | --- | --- |
| HOI\_VIEN | − | − | +(DiemHienTai, ChiTieuKy) |
| LICH\_SU\_DIEM | + | + | +(SoDiemThayDoi, MaHV) |
| HOA\_DON | − | + | +(TrangThaiHD, TongThanhToan, MaHV) |

**RB39 + RB41 – Chi nhánh dạy theo lịch sử công tác (VĐ5).**

- Bối cảnh: LICH\_HEN\_PT, LICH\_SU\_CONG\_TAC.
- Nội dung: ∀ l ∈ LICH\_HEN\_PT, ∃! c ∈ LICH\_SU\_CONG\_TAC: c.MaNV = l.MaPT ∧ c.TuNgay ≤ l.NgayTap ∧ (c.DenNgay = NULL ∨ l.NgayTap ≤ c.DenNgay) ∧ c.MaCN = l.MaCNDay. Các khoảng \[TuNgay, DenNgay\] của cùng một nhân viên không giao nhau.
- Cài đặt: `sp_DatLichPT` và `sp_HoanThanhBuoiPT` lấy chi nhánh theo ngày tập; `sp_KiemTraChiNhanhDay` kiểm tra lại.

| Quan hệ | Thêm | Xóa | Sửa |
| --- | --- | --- | --- |
| LICH\_HEN\_PT | + | − | +(MaPT, NgayTap, MaCNDay) |
| LICH\_SU\_CONG\_TAC | + | + | +(TuNgay, DenNgay, MaCN) |

**RB08 – Ngày kết thúc gói.**

- Bối cảnh: DANG\_KY\_GOI, GOI\_DICH\_VU.
- Nội dung: ∀ d ∈ DANG\_KY\_GOI, g ∈ GOI\_DICH\_VU, d.MaGoi = g.MaGoi ⇒ d.NgayKetThuc = d.NgayBatDau + g.ThoiHanNgay − 1.
- Cài đặt: thủ tục kích hoạt gói khi thanh toán tính NgayKetThuc; CHECK `NgayKetThuc >= NgayBatDau`.

| Quan hệ | Thêm | Xóa | Sửa |
| --- | --- | --- | --- |
| DANG\_KY\_GOI | + | − | +(NgayBatDau, NgayKetThuc, MaGoi) |
| GOI\_DICH\_VU | − | − | +(ThoiHanNgay) |

Các ràng buộc miền giá trị (trạng thái, phương thức thanh toán, giới tính, giờ mở/đóng cửa…) được cài bằng hàng chục CHECK trong `01_schema.sql`. Các ràng buộc liên bộ còn lại trong RB01–RB55 được kiểm tra trong thủ tục tương ứng.

## 3. Thiết kế mức vật lý

### 3.1 Mười kịch bản (6 ghi, 4 chỉ đọc, nối thành một mạch)

Tra cứu hội viên (KB04) → mua gói, thanh toán (KB03) → vào cổng, ra cổng (KB01, KB02) → đặt PT, xem lịch, hoàn thành buổi (KB05, KB06, KB09) → báo cáo vận hành (KB07, KB08, KB10).

| Mã | Kịch bản | Chức năng GĐ1 | Đọc/Ghi | Bảng chính | Tần suất (GĐ1) | Mức độ | Vấn đề |
| --- | --- | --- | --- | --- | --- | --- | --- |
| KB01 | Quét QR: xác thực quyền vào cổng, ghi lượt check-in | CN01, CN02 | Đ + G | HOI\_VIEN, DANG\_KY\_GOI, NHAT\_KY\_CHECKIN | 16.000/ngày, 10.000 trong 17h–20h | Cao | VĐ1 |
| KB02 | Check-out; tự đóng lượt quên check-out lúc đóng cửa | CN03, CN35 | G | NHAT\_KY\_CHECKIN | 13.700/ngày + 12 lần chạy nền | Cao / Thấp | VĐ1 |
| KB03 | Thanh toán hóa đơn, cộng điểm, xét nâng hạng | CN10 (trong CN08) | Đ + G | HOA\_DON, THANH\_TOAN, HOI\_VIEN, LICH\_SU\_DIEM | khoảng 510/ngày | Cao | VĐ4 |
| KB04 | Tra cứu hội viên theo SĐT, CCCD, tên | CN20 | Đ | HOI\_VIEN, DANG\_KY\_GOI | 1.500/ngày | Cao | tần suất cao |
| KB05 | Đặt lịch PT (hai hội viên bấm cùng lúc); hủy lịch | CN04, CN05 | Đ + G | LICH\_HEN\_PT, DANG\_KY\_GOI, LICH\_SU\_CONG\_TAC | 1.000/ngày + 100 hủy/ngày | Cao | VĐ2 |
| KB06 | Xem lịch của một PT trong ngày/tuần | CN31 | Đ | LICH\_HEN\_PT | 1.200/ngày | Cao | tần suất cao |
| KB07 | Báo cáo tỷ lệ lấp đầy theo khung giờ/chi nhánh | CN23 (nạp: CN36) | Đ | NHAT\_KY\_CHECKIN, TONG\_HOP\_CHECKIN | 60/ngày | TB | VĐ3 |
| KB08 | Doanh thu theo tháng của chi nhánh và toàn hệ thống | CN24, CN25 | Đ | HOA\_DON, THANH\_TOAN, TONG\_HOP\_DOANH\_THU | khoảng 70/ngày | TB / Thấp | VĐ3 |
| KB09 | Hoàn thành buổi PT, chốt hoa hồng theo chi nhánh dạy | CN06 | Đ + G | LICH\_HEN\_PT, LICH\_SU\_CONG\_TAC, HUAN\_LUYEN\_VIEN | 900/ngày | TB | VĐ5 |
| KB10 | Đối soát hoa hồng PT theo tháng; tra chi nhánh công tác tại một thời điểm | CN16, CN33 | Đ | LICH\_HEN\_PT, LICH\_SU\_CONG\_TAC | 1/tháng + 20/ngày | Thấp | VĐ5 |

KB07 có một khác biệt so với GĐ1. CN36 trong GĐ1 để ngỏ cách cập nhật TONG\_HOP\_CHECKIN (theo từng sự kiện hay theo lô). GĐ2 chọn **nạp theo lô** sau khi đóng lượt cuối ngày, vì cập nhật theo từng lượt quét bằng trigger làm check-in chậm khoảng 130 lần và gây deadlock khi chạy đồng thời (đã đo, xem Phụ lục B).

Ứng dụng có đủ các chức năng: tìm kiếm (KB04), thêm (check-in, đặt lịch), sửa (thanh toán, hoàn thành buổi), xóa/hủy (hủy lịch PT) và thống kê (KB07, KB08, KB10), gồm cả thao tác tần suất cao và thấp.

### 3.2 Ma trận tham chiếu truy vấn

Ký hiệu: Đ = đọc, G = ghi. Trong cột lọc, điều kiện bằng (=) đứng trước, điều kiện khoảng đứng sau. Cột index ghi **bản cuối cùng đã cài**.

| KB | Bảng | Cột lọc | Loại | Tần suất/ngày | Index cuối cùng | Tác động ghi |
| --- | --- | --- | --- | --- | --- | --- |
| KB01 | HOI\_VIEN | MaTheTuQR | Đ | 16.000 | UNIQUE có sẵn | không thêm |
| KB01 | DANG\_KY\_GOI | MaHV =, TrangThaiGoi =, NgayKetThuc ≥ | Đ | 16.000 | `IX_DANG_KY_GOI_MaHV_TrangThai_NgayKetThuc` | bảng ít ghi, chấp nhận được |
| KB01/02 | NHAT\_KY\_CHECKIN | MaHV =, ThoiGianRa IS NULL; MaCN = (đóng lượt) | Đ + G | 16.000 G + 13.700 G | 2 index **có điều kiện** (chỉ chứa lượt đang mở) | nhỏ, vì chỉ chứa lượt mở |
| KB01 | LICH\_HEN\_PT | MaDK =, NgayTap = | Đ | một phần của 16.000 | `IX_LICH_HEN_PT_MaDK_NgayTap` | nhẹ |
| KB03 | HOA\_DON, DANG\_KY\_GOI, HOI\_VIEN, LICH\_SU\_DIEM | MaHD = / MaHV = | Đ + G | 510 | PK; `IX_DANG_KY_GOI_MaHD` | cộng dồn O(1) |
| KB04 | HOI\_VIEN | SDT = / CCCD = / HoTen LIKE | Đ | 1.500 | UNIQUE (SDT, CCCD); `IX_HOI_VIEN_HoTen` | HOI\_VIEN ít ghi |
| KB05 + KB06 | LICH\_HEN\_PT | MaPT =, NgayTap = (khoảng), GioBatDau | Đ + G | 1.000 + 1.200 | **một** index `UX_LICH_HEN_PT_MaPT_NgayTap_Gio`: UNIQUE `(MaPT, NgayTap, GioBatDau)` INCLUDE `(GioKetThuc, TrangThaiLich, MaDK, MaCNDay)` `WHERE TrangThaiLich <> N'Hủy'` | vừa chặn trùng vừa phục vụ xem lịch |
| KB07 | NHAT\_KY\_CHECKIN / TONG\_HOP\_CHECKIN | ThoiGianVao (khoảng), MaCN | Đ | 60 | phân vùng theo tháng; bảng tổng hợp, PK `(MaCN, Ngay, KhungGio)` | nạp theo lô, không dùng trigger |
| KB08 | THANH\_TOAN / TONG\_HOP\_DOANH\_THU | ThoiGianTT (khoảng), MaCN | Đ | khoảng 70 | `IX_THANH_TOAN_ThoiGianTT_ThanhCong` (có điều kiện); trigger trên HOA\_DON | trigger chỉ chạy khi hóa đơn đổi trạng thái |
| KB09 | LICH\_HEN\_PT, LICH\_SU\_CONG\_TAC, HUAN\_LUYEN\_VIEN | MaLichHen =; MaNV =, TuNgay ≤ | Đ + G | 900 | PK có sẵn `(MaNV, TuNgay)`, không cần index mới | không thêm |
| KB10 | LICH\_HEN\_PT | NgayTap (khoảng), TrangThaiLich | Đ | 1/tháng + 20/ngày | `IX_LICH_HEN_PT_HoaHong_NgayTap` (có điều kiện: Đã hoàn thành) | nhẹ |

**Nhận xét theo bảng.**

- `NHAT_KY_CHECKIN` bị **ghi nhiều nhất** (khoảng 29.700 lần/ngày). Bảng này chỉ có 2 index phụ, cả hai đều có điều kiện: chúng chỉ chứa lượt đang mở nên luôn nhỏ và tự co lại khi hội viên check-out. Không gắn index đầy đủ nào, vì khóa clustered `(ThoiGianVao, MaCheckIn)` đã phục vụ lọc theo thời gian.
- `DANG_KY_GOI` được đọc nhiều (khoảng 17.500 lần/ngày) và ít ghi (khoảng 1.500 lần), nên đáng đầu tư index.
- `LICH_HEN_PT` có 3 nhóm truy vấn (KB01, KB05/06, KB10). Để số index không phình ra, KB05 và KB06 dùng chung **một** index. KB10 có index lọc riêng vì lọc theo ngày, không theo PT.
- Số lần đọc/ghi ở đây là tổng tần suất theo kế hoạch, không phải số đo từ DMV; chỉ dùng để xếp thứ tự ưu tiên.

### 3.3 Mẫu phân tích truy vấn

Mỗi kịch bản một mẫu, rút gọn theo 11 mục của mẫu chung. Số đo là của máy Vũ; số của máy thứ hai ở mục 4.8. Trong mẫu, "trang" là logical reads.

**KB01 – Quét QR vào cổng.** (1) 16.000 lần/ngày, mục tiêu dưới 50 ms. (2–4) Bản trước tra thẻ, rồi kiểm tra lượt đang mở và gói bằng cách quét bảng: **37,7 ms, 55.835 trang**. (5) `DANG_KY_GOI` không có index theo `MaHV`, và việc kiểm tra lượt chưa check-out phải quét 3 triệu dòng của `NHAT_KY_CHECKIN`. (6) Thêm index `DANG_KY_GOI (MaHV, TrangThaiGoi, NgayKetThuc)` (cột bằng trước, cột khoảng sau) và index lọc cho lượt đang mở. Thủ tục `sp_CheckIn` khóa dòng hội viên (UPDLOCK) trong một giao dịch ngắn. (7–8) Bản sau: **0,20 ms, 35 trang**. (10) Kết quả giống bản trước; 8 luồng quét cùng một thẻ chỉ tạo đúng 1 lượt hợp lệ. (11) Đánh đổi: thêm 2 index có điều kiện trên một bảng ghi nhiều.

**KB02 – Check-out và tự đóng lượt.** (1) 13.700 lượt check-out/ngày, cộng 12 lần chạy nền. Check-out: **59,9 ms, 54.800 trang** → **0,13 ms, 16 trang**. Tự đóng lượt cho một chi nhánh: **61,0 ms, 56.086 trang** → **7,75 ms, 4.380 trang**. (5) Bản trước lọc `ThoiGianRa IS NULL` trên toàn bảng. (6) Thêm index lọc theo `MaHV` và theo `MaCN`. `sp_TuDongDongLuot` đóng lượt theo **lô 200 dòng** và tự thử lại khi gặp deadlock. Lý do: một lệnh UPDATE lớn đi qua index theo chi nhánh sẽ deadlock với các lần check-out đang chạy (đã đo được). (11) Đóng theo lô chậm hơn một chút so với một lệnh UPDATE duy nhất, đổi lại không làm check-out bị lỗi.

**KB03 – Thanh toán, cộng điểm, xét hạng.** (1) Khoảng 510 lần/ngày. Bản trước tính lại điểm và tổng chi tiêu bằng cách quét hóa đơn: **49,9 ms, 4.864 trang**. Bản sau cộng dồn O(1) vào `HOI_VIEN`: **0,84 ms, 107 trang**. (6) `sp_ThanhToanHoaDon` làm mọi việc trong một giao dịch: khóa hóa đơn, ghi `THANH_TOAN`, kích hoạt gói, cộng điểm, và chỉ **nâng** hạng khi vượt ngưỡng (hạ hạng do `sp_ChotHangCuoiNam` đảm nhận). (10) Với mọi hội viên, điểm hiện tại bằng tổng `LICH_SU_DIEM` (bất biến kiểm trên toàn bảng). (11) Số cộng dồn có thể lệch nếu ai đó sửa dữ liệu bằng tay; có `sp_DoiSoatDiemHang` để đối soát.

**KB04 – Tra cứu hội viên.** (1) 1.500 lần/ngày. Theo SĐT: **14,7 ms, 3.106 trang** → **0,08 ms, 8 trang**. Theo CCCD: **15,2 ms, 3.106 trang** → **0,10 ms, 8 trang**. Tên bắt đầu bằng: **26,9 ms, 5.892 trang** → **0,14 ms, 18 trang**. Tên **chứa** (cùng giới hạn 50 dòng để so sánh công bằng): **219,3 ms, 309.981 trang** → **0,98 ms, 208 trang**. (5) `LIKE '%abc%'` không dùng được Seek. Phần giảm chủ yếu đến từ index trên `DANG_KY_GOI` (tra gói của từng hội viên tìm được), điều này chưa được tách riêng bằng plan. (11) Giao diện nên mặc định tìm theo "bắt đầu bằng".

**KB05 – Đặt lịch PT (chống trùng).** (1) 1.000 lần/ngày. Bản trước làm `IF EXISTS` rồi `INSERT`, không có giao dịch, và trừ buổi không kèm điều kiện: **6,86 ms, 1.561 trang**. **Lỗi chứng minh được:** khi 8 hội viên cùng đặt một PT vào một giờ, cả 8 đều "thành công" và bảng có 8 lịch trùng; một gói chỉ còn 1 buổi vẫn tạo ra được 8 lịch. (6) Bản sau có ba lớp chặn:

1. Khóa dòng gói, rồi khóa dòng hội viên (UPDLOCK), luôn theo thứ tự gói → hội viên, để hai gói PT của cùng một hội viên cũng phải xếp hàng.
2. Kiểm tra khoảng giờ chồng nhau, cả của PT và của hội viên, dưới khóa khoảng (UPDLOCK, HOLDLOCK).
3. Index UNIQUE lọc `(MaPT, NgayTap, GioBatDau) WHERE TrangThaiLich <> N'Hủy'` là lớp chặn cuối cùng trong CSDL.

**Index UNIQUE chỉ chặn được hai buổi có cùng giờ bắt đầu.** Hai khoảng chồng nhau (ví dụ 10:00–11:00 và 10:30–11:30) do lớp thứ 2 chặn. Thủ tục còn kiểm tra gói, hạn gói, PT có công tác vào ngày đó, giờ mở cửa và hội viên không bị trùng giờ. (8) Bản sau: **0,20 ms, 42 trang**. Ở KB05, điều cần so là **tính đúng**, không phải tốc độ. (11) Đánh đổi: thêm một index trên bảng ghi khoảng 1.000 lần/ngày.

**KB06 – Lịch của một PT.** (1) 1.200 lần/ngày. Hai tháng: **31,0 ms, 4.637 trang** → **2,10 ms, 3.436 trang**. Một tuần: **24,4 ms, 4.401 trang** → **0,43 ms, 515 trang**. (6) Dùng chung index với KB05: cột khóa `(MaPT, NgayTap)` đứng đầu và INCLUDE đủ các cột cần hiển thị (covering). Truy vấn phải lặp lại đúng điều kiện `TrangThaiLich <> N'Hủy'` thì optimizer mới dùng được index lọc.

**KB07 – Báo cáo lấp đầy.** (1) 60 lần/ngày. Một tháng: **36,1 ms, 8.242 trang** → **3,78 ms, 87 trang**. Ba tháng: **687,9 ms, 19.540 trang** → **38,9 ms, 152 trang**. Mười hai tháng: **1.498 ms, 39.105 trang** → **136,6 ms, 436 trang**. (6) So ba mức: bảng gốc, **chỉ phân vùng** theo tháng, và đọc bảng tổng hợp. (9) **Phân vùng không làm các truy vấn này nhanh hơn** (xem mục 4.3). Giá trị của phân vùng nằm ở bảo trì và SWITCH tháng cũ; phần giảm lớn đến từ bảng tổng hợp. (11) Số "đang tập" là ước tính cận trên, và bảng tổng hợp phải được nạp lại sau khi đóng lượt cuối ngày.

**KB08 – Doanh thu theo tháng.** (1) Khoảng 70 lần/ngày. Một tháng: **26,2 ms, 7.596 trang** → **0,75 ms, 95 trang**. Mười hai tháng: **138,2 ms, 7.596 trang** → **8,69 ms, 95 trang**. (6) Bảng `TONG_HOP_DOANH_THU` được **trigger trên `HOA_DON`** giữ cập nhật theo thời gian thực. Trigger chỉ phản ứng khi `TrangThaiHD` chuyển vào hoặc ra khỏi "Đã thanh toán". Doanh thu được ghi nhận theo ngày của lần thanh toán thành công muộn nhất; hóa đơn hỗn hợp được tách thành phần sản phẩm và phần gói. (11) Trigger không bắt được việc sửa trực tiếp một hóa đơn đã thanh toán; có thủ tục đối soát chạy hằng đêm.

**KB09 – Hoàn thành buổi PT, chốt hoa hồng.** (1) 900 lần/ngày. Bản trước gán chi nhánh **hiện tại** của PT: **0,40 ms, 18 trang**. Bản sau lấy chi nhánh PT công tác **vào ngày tập**, theo `LICH_SU_CONG_TAC`: **0,30 ms, 37 trang**. (5) Cả hai đều nhanh vì `LICH_SU_CONG_TAC` chỉ có vài trăm dòng và đã có PK `(MaNV, TuNgay)`. Điểm khác nhau là **tính đúng**: bản trước gán sai chi nhánh cho các buổi diễn ra trước khi PT điều chuyển (kiểm thử T10). (6) Chỉ cho hoàn thành **sau giờ kết thúc** buổi tập, và khóa dòng lịch để hai phiên cùng bấm "hoàn thành" không chốt hai lần: khi 6 luồng cùng bấm, 1 thành công và 5 bị chặn.

**KB10 – Đối soát hoa hồng.** (1) 1 lần/tháng, cộng 20 lần/ngày. Một tháng: **8,65 ms, 1.548 trang** → **1,34 ms, 18 trang**. Tra chi nhánh công tác tại một ngày: **0,17 ms, 2 trang** → **0,11 ms, 2 trang** (PK đã tối ưu sẵn). (6) Hoa hồng tính theo `MaCNDay` của từng buổi, nên đúng cả khi PT đã điều chuyển; thủ tục `sp_KiemTraChiNhanhDay` đối chiếu chi nhánh dạy với lịch sử công tác.

### 3.4 Giải pháp và cài đặt

| Giải pháp | File (trong gói `GD2/`) | Phục vụ |
| --- | --- | --- |
| Bản chưa tối ưu, dùng để đo "trước" | `sql/02_procs_baseline_vd1_vd4.sql`, `06_baseline_kb07_kb08_kb10.sql`, `10_baseline_kb05_kb06_kb09.sql` | KB01–KB10 |
| Phân vùng `NHAT_KY_CHECKIN` theo tháng (RANGE RIGHT, 2025-01 đến 2027-12) và thủ tục thêm phân vùng | `sql/03_partition.sql` | KB07 (bảo trì) |
| Index (có điều kiện, UNIQUE lọc, covering) | `sql/04_*`, `07_*`, `11_*` | KB01–KB10 |
| Thủ tục bản tối ưu | `sql/05_procs_vd1_vd4.sql`, `08_*`, `12_*` | KB01–KB10 |
| Bảng tổng hợp, trigger doanh thu, thủ tục nạp và đối soát | `sql/08_procs_kb07_kb08_kb10.sql` | KB07, KB08 |
| Lưu trữ tháng cũ bằng `SWITCH PARTITION` | `sql/09_luu_tru_switch.sql` | VĐ3 |
| Sinh dữ liệu | `datagen/02_seed_data_v2.py` | tất cả |

Phân vùng dùng hàm `PF_NhatKyCheckin_Thang` (DATETIME2(0), RANGE RIGHT, các mốc từ 2025-02-01 đến 2027-12-01, tổng 37 phân vùng), scheme đặt trên filegroup `PRIMARY`. Khóa chính `(ThoiGianVao, MaCheckIn)` nằm trên scheme, hai index lọc cũng nằm trên cùng scheme (aligned), nên SWITCH được. Thêm tháng mới bằng `sp_ThemPhanVungThang`.

> `sql/03_partition.sql` ở đây là bản trong gói `GD2/`, **không phải** bản `03_partition.sql` ngày 28/11 của Ngọc trong `zalo/`. Lý do không dùng bản đó: xem Phụ lục B.

## 4. Phân tích kết quả

### 4.1 Dữ liệu

| Bảng | Số dòng |
| --- | --- |
| Chi nhánh (`CHI_NHANH`) | 12 |
| Nhân viên (`NHAN_VIEN`) | 168 |
| Lịch sử công tác (`LICH_SU_CONG_TAC`) | 248 |
| Hội viên (`HOI_VIEN`) | 80.000 |
| Hóa đơn (`HOA_DON`) | 220.600 |
| Thanh toán (`THANH_TOAN`) | 224.034 |
| Đăng ký gói (`DANG_KY_GOI`) | 110.600 |
| Chi tiết bán sản phẩm (`CHI_TIET_BAN_SP`) | 157.667 |
| Lịch hẹn PT (`LICH_HEN_PT`) | 105.767 |
| Lịch sử điểm (`LICH_SU_DIEM`) | 168.028 |
| Lịch sử xét hạng (`LICH_SU_XET_HANG`) | 15.733 |
| Nhật ký check-in (`NHAT_KY_CHECKIN`) | 3.000.000 |
| Tổng hợp check-in (`TONG_HOP_CHECKIN`) | 138.584 |
| Tổng hợp doanh thu (`TONG_HOP_DOANH_THU`) | 15.447 |

Dữ liệu được chèn theo thứ tự khóa ngoại nên mọi khóa ngoại đều thỏa. Script `sql/test/check_data_invariants.sql` kiểm 10 bất biến trên toàn bảng, kỳ vọng 0 vi phạm cho mỗi bất biến:

- không hội viên nào có hai lượt đang mở, hoặc hai lượt trong cùng một ngày;
- không có lượt ở tương lai;
- không có lịch PT trùng (PT, ngày, giờ);
- chi nhánh dạy khớp lịch sử công tác;
- điểm hiện tại bằng tổng lịch sử điểm;
- hóa đơn đã thanh toán khớp tổng thanh toán;
- số buổi PT còn lại của gói bằng tổng buổi trừ số lịch chưa hủy.

### 4.2 Quy trình đo

Đo ba giai đoạn trên cùng một CSDL:

1. **Trước**: bản chưa tối ưu, không index phụ, không phân vùng. Đã REBUILD để loại ảnh hưởng của phân mảnh. Không cài index nào trước khi đo giai đoạn này.
2. **Chỉ phân vùng**.
3. **Sau**: có index, thủ tục bản tối ưu, bảng tổng hợp.

Các phép đo có ghi dữ liệu được bọc trong BEGIN TRAN … ROLLBACK để lần đo nào cũng chạy trên cùng một trạng thái. Mỗi phép đo chạy 1 lần khởi động rồi 7 lần đo, lấy trung vị. Chạy lại toàn bộ bằng `sql/benchmarks/chay_do_ba_giai_doan.sh`.

### 4.3 Kết quả trước/sau (máy của Vũ)

Mỗi ô ghi "thời gian (ms) / logical reads".

| KB | Phép đo | Trước | Chỉ phân vùng | Sau | Giảm (thời gian; reads) |
| --- | --- | --- | --- | --- | --- |
| KB01 | Quét QR vào cổng, ghi lượt check-in | 37,7 / 55.835 | 59,3 / 53.299 | 0,20 / 35 | x188,6; x1.595,3 |
| KB02a | Check-out một hội viên | 59,9 / 54.800 | 73,0 / 51.692 | 0,13 / 16 | x461,1; x3.425,0 |
| KB02b | Tự đóng lượt quên check-out lúc đóng cửa (một chi nhánh) | 61,0 / 56.086 | 73,2 / 53.550 | 7,75 / 4.380 | x7,9; x12,8 |
| KB03 | Thanh toán hóa đơn, cộng điểm, xét hạng | 49,9 / 4.864 | 53,8 / 4.864 | 0,84 / 107 | x59,4; x45,5 |
| KB04a | Tra cứu hội viên theo SĐT | 14,7 / 3.106 | 16,6 / 3.106 | 0,08 / 8 | x184,0; x388,2 |
| KB04b | Tra cứu theo CCCD | 15,2 / 3.106 | 16,7 / 3.106 | 0,10 / 8 | x151,7; x388,2 |
| KB04c | Tra cứu theo tên bắt đầu bằng | 26,9 / 5.892 | 30,3 / 5.892 | 0,14 / 18 | x191,9; x327,3 |
| KB04d | Tra cứu theo tên chứa (cùng giới hạn 50 dòng) | 219,3 / 309.981 | 210,7 / 309.986 | 0,98 / 208 | x223,8; x1.490,3 |
| KB05 | Đặt lịch PT (kiểm tra, trừ buổi) | 6,86 / 1.561 | 6,27 / 1.561 | 0,20 / 42 | x34,3; x37,2 |
| KB06a | Lịch của một PT, 2 tháng | 31,0 / 4.637 | 31,3 / 4.637 | 2,10 / 3.436 | x14,8; x1,3 |
| KB06b | Lịch của một PT, 1 tuần | 24,4 / 4.401 | 23,6 / 4.401 | 0,43 / 515 | x56,7; x8,5 |
| KB07a | Báo cáo lấp đầy, 1 tháng, 1 chi nhánh | 36,1 / 8.242 | 81,7 / 8.246 | 3,78 / 87 | x9,5; x94,7 |
| KB07b | Báo cáo lấp đầy, 3 tháng, mọi chi nhánh | 687,9 / 19.540 | 1.220 / 19.536 | 38,9 / 152 | x17,7; x128,6 |
| KB07c | Báo cáo lấp đầy, 12 tháng, mọi chi nhánh | 1.498 / 39.105 | 2.170 / 37.518 | 136,6 / 436 | x11,0; x89,7 |
| KB08a | Doanh thu 1 tháng, 1 chi nhánh | 26,2 / 7.596 | 26,2 / 7.596 | 0,75 / 95 | x34,9; x80,0 |
| KB08b | Doanh thu 12 tháng, toàn hệ thống | 138,2 / 7.596 | 133,4 / 7.596 | 8,69 / 95 | x15,9; x80,0 |
| KB09 | Hoàn thành buổi PT, chốt hoa hồng | 0,40 / 18 | 0,39 / 18 | 0,30 / 37 | x1,3; reads tăng x2,1 |
| KB10a | Đối soát hoa hồng 1 tháng | 8,65 / 1.548 | 8,34 / 1.549 | 1,34 / 18 | x6,5; x86,0 |
| KB10b | Chi nhánh công tác của 1 PT tại 1 ngày | 0,17 / 2 | 0,20 / 2 | 0,11 / 2 | x1,5; như nhau |

**Nhận xét.**

1. **Đường nóng (KB01–KB04) giảm từ hàng chục mili-giây xuống khoảng 1 ms hoặc thấp hơn**: KB03 khoảng 1 ms, các kịch bản còn lại dưới 0,5 ms. Lý do là index theo thứ tự cột bằng trước, cột khoảng sau, cộng với index lọc cho lượt đang mở. Số trang đọc giảm từ hàng chục nghìn xuống vài chục.
2. **Phân vùng không làm các truy vấn này nhanh hơn; KB07 còn chậm hơn** (cột "Chỉ phân vùng"). Nguyên nhân khả dĩ: khóa clustered của `NHAT_KY_CHECKIN` đã bắt đầu bằng `ThoiGianVao`, nên lọc theo tháng vốn đã là range seek trước khi phân vùng. Plan thực xác nhận **partition elimination có hoạt động**: KB07 một tháng chỉ đọc 3/37 phân vùng, mười hai tháng đọc 14/37. Tuy nhiên plan trước và sau có cùng dạng toán tử (DOP 8), nên **chưa xác định được vì sao chậm hơn**. Ở đây, giá trị của phân vùng là bảo trì: thêm tháng bằng SPLIT, lưu trữ tháng cũ bằng SWITCH trong vài chục mili-giây.
3. **KB07 và KB08 giảm mạnh nhờ đọc dữ liệu đã cộng sẵn**, đổi lại phải duy trì bảng tổng hợp. Bảng của KB07 phải nạp lại sau khi đóng lượt cuối ngày. Trigger của KB08 chỉ bắt thay đổi trạng thái hóa đơn, nên có thêm thủ tục đối soát (kỳ vọng 0 dòng lệch).
4. **KB09 và KB10b vốn đã nhanh**, vì `LICH_SU_CONG_TAC` rất nhỏ và đã có PK `(MaNV, TuNgay)`. Điều đáng nói ở hai kịch bản này là **tính đúng**: chi nhánh dạy được lấy theo ngày tập.
5. **KB04 tìm theo tên chứa:** chỉ so dòng "cùng giới hạn 50 dòng". Bản đầu tiên trả về 1.695 dòng nên không so được.
6. **Đo phía client, cache ấm, một người dùng.** Con số dưới 1 ms của KB01 là thời gian chạy thủ tục khi dữ liệu đã nằm trong bộ nhớ, không phải độ trễ mà người dùng cuối cảm nhận. Kết quả dao động giữa các lần chạy; không nên diễn giải chênh lệch dưới khoảng 2 lần.

### 4.3b Ảnh chụp kết quả: STATISTICS IO và execution plan thực tế

Mỗi kịch bản được chạy một lần với `SET STATISTICS IO ON`, `SET STATISTICS TIME ON` và `SET STATISTICS XML ON` (execution plan **thực tế**, không phải ước lượng), ở hai trạng thái của cùng một CSDL và với **cùng tham số**:

- **Trước:** sau khi chạy `dua_ve_truoc.sql` (bỏ index phụ, trigger, bảng tổng hợp, phân vùng) và gọi các thủ tục `*_base`.
- **Sau:** có đủ index, thủ tục tối ưu, bảng tổng hợp và phân vùng.

Trước khi đo, mỗi lệnh được chạy ấm cache 2 lần. Thủ tục có ghi dữ liệu được bọc trong `BEGIN TRAN … ROLLBACK`.

Mỗi ảnh có hai cột. Cột trái là TRƯỚC, cột phải là SAU, và mỗi cột gồm:

- lệnh gọi;
- bảng STATISTICS IO, gộp theo bảng;
- thời gian theo `STATISTICS TIME` và thời gian đo phía client;
- cây toán tử của plan thực tế. Mỗi toán tử ghi số dòng thực tế, logical reads của riêng nó và số phân vùng được đọc (nếu có). **Xanh = Seek/Lookup, đỏ = Scan.**

Script: `sql/benchmarks/chup_plan_va_io.py` (chạy và lưu `.sqlplan`), `sql/benchmarks/ve_plan_va_io.py` (vẽ ảnh). Các file `.sqlplan` mở được bằng SSMS hoặc Azure Data Studio để xem plan dạng đồ họa.

| KB | Toán tử chính – TRƯỚC | Toán tử chính – SAU | Logical reads |
| --- | --- | --- | --- |
| KB01 | Clustered Index **Scan** NHAT\_KY\_CHECKIN (54.810 reads) để tìm lượt đang mở; Scan DANG\_KY\_GOI (1.010) | Index **Seek** `IX_NHAT_KY_CHECKIN_Mo_MaHV` (2 reads), Index **Seek** `IX_DANG_KY_GOI_MaHV_TrangThai_NgayKetThuc` (3) | 55.845 → 35 |
| KB02 | Clustered Index **Scan** NHAT\_KY\_CHECKIN (54.810) | **Seek** qua index lọc lượt mở; Update 1 dòng trên 1 phân vùng (7) | 54.813 → 13 |
| KB03 | **Scan** HOA\_DON (3.426) để tính lại chi tiêu 12 tháng; Scan DANG\_KY\_GOI (1.393) | **Seek** `IX_DANG_KY_GOI_MaHD` (6); cộng dồn O(1) vào HOI\_VIEN | 4.859 → 82 |
| KB04 | **Scan** HOI\_VIEN (1.713) và DANG\_KY\_GOI (1.393) | **Seek** UNIQUE theo SĐT, Seek index gói theo MaHV | 3.106 → 8 |
| KB05 | **Scan** LICH\_HEN\_PT (1.556) để kiểm tra trùng | **Seek** trên `UX_LICH_HEN_PT_MaPT_NgayTap_Gio` | 1.571 → 43 |
| KB06 | **Scan** LICH\_HEN\_PT (1.556) | Index **Seek** `UX_LICH_HEN_PT_MaPT_NgayTap_Gio` (5 reads, covering) | 2.070 → 519 |
| KB07 | Clustered Index **Seek** theo khoảng trên NHAT\_KY\_CHECKIN, đọc 2,39 triệu dòng (43.729) | Clustered Index **Seek** TONG\_HOP\_CHECKIN, 74.450 dòng (433) | 43.731 → 437 |
| KB08 | **Scan** HOA\_DON (3.606), THANH\_TOAN (2.877), CHI\_TIET\_BAN\_SP (1.113) | Scan bảng nhỏ TONG\_HOP\_DOANH\_THU (97) | 7.596 → 97 |
| KB09 | Seek theo khóa chính (đã nhanh sẵn) | Seek theo khóa chính + LICH\_SU\_CONG\_TAC | 17 → 32 |
| KB10 | **Scan** LICH\_HEN\_PT (1.556) | Index **Seek** `IX_LICH_HEN_PT_HoaHong_NgayTap` (17) | 1.561 → 17 |

**Nhận xét từ plan.**

1. Ở KB01–KB05 và KB10, plan "trước" có toán tử **Scan** trên bảng lớn và chiếm gần hết số trang đọc. Plan "sau" thay toàn bộ các Scan đó bằng **Seek** trên đúng index đã đề xuất ở ma trận 3.2. Đây là bằng chứng trực tiếp rằng optimizer dùng các index mới.
2. Ở KB07, plan "trước" **đã là Seek** theo khoảng trên khóa clustered `(ThoiGianVao, MaCheckIn)`, nhưng phải đọc 2,39 triệu dòng. Điều này giải thích vì sao chỉ phân vùng thì không nhanh hơn (mục 4.3, nhận xét 2): việc lọc theo thời gian vốn đã hiệu quả, chỗ tốn là khối lượng dòng phải gom. Bảng tổng hợp giảm số dòng phải đọc khoảng 32 lần.
3. Index lọc lượt đang mở nằm trên scheme phân vùng (aligned), nên Seek của KB01 chạm cả 37 phân vùng nhưng chỉ tốn 2 trang, vì mỗi phân vùng của index lọc gần như rỗng.
4. KB09 là ngoại lệ đã nêu ở 4.3: reads tăng nhẹ vì bản sau đọc thêm LICH\_SU\_CONG\_TAC để lấy đúng chi nhánh tại ngày tập. Ở kịch bản này, cái đổi được là **tính đúng**.
5. Số liệu ở đây là một lần chạy trên máy thứ hai, nên thời gian khác bảng 4.3 (trung vị 7 lần). Logical reads khớp với bảng 4.3, trừ KB06, vì lần này dùng khoảng ngày khác (1 tuần của 2 tuần trước).

![Hình P1 – KB01 trước/sau: STATISTICS IO và plan](ket_qua_plan/KB01_truoc_sau.png)

![Hình P2 – KB02 trước/sau](ket_qua_plan/KB02_truoc_sau.png)

![Hình P3 – KB03 trước/sau](ket_qua_plan/KB03_truoc_sau.png)

![Hình P4 – KB04 trước/sau](ket_qua_plan/KB04_truoc_sau.png)

![Hình P5 – KB05 trước/sau](ket_qua_plan/KB05_truoc_sau.png)

![Hình P6 – KB06 trước/sau](ket_qua_plan/KB06_truoc_sau.png)

![Hình P7 – KB07 trước/sau](ket_qua_plan/KB07_truoc_sau.png)

![Hình P8 – KB08 trước/sau](ket_qua_plan/KB08_truoc_sau.png)

![Hình P9 – KB09 trước/sau](ket_qua_plan/KB09_truoc_sau.png)

![Hình P10 – KB10 trước/sau](ket_qua_plan/KB10_truoc_sau.png)

### 4.4 VĐ2 – Chống trùng lịch PT khi đặt đồng thời

Test chạy trên bản sao CSDL rồi khôi phục (`sql/benchmarks/test_dong_thoi_lich_pt.py`). Ở giai đoạn "trước", test gỡ index UNIQUE và gọi `sp_DatLichPT_base`, có chèn độ trễ 150 ms giữa bước kiểm tra và bước ghi.

| Kịch bản | Trước (không chống trùng) | Sau (`sp_DatLichPT`) |
| --- | --- | --- |
| A. 8 hội viên khác nhau cùng đặt một PT, một giờ | 8/8 "thành công", **8 lịch trùng** trong bảng | 1 thành công, 7 bị chặn; bảng có **1 lịch** |
| B. Một gói còn 1 buổi, 8 luồng đặt 8 giờ khác nhau | tạo ra **8 lịch** cho 1 buổi (lệnh trừ buổi bị CHECK từ chối nhưng lịch đã được ghi) | **1 lịch**, 7 bị chặn |
| C. 6 luồng cùng "hoàn thành" một buổi | không đo | 1 thành công, 5 bị chặn |
| D. 16 luồng x 40 thao tác đặt/hủy ngẫu nhiên trên 14 PT x 6 giờ (640 thao tác) | không đo | 180 lần đặt thành công, 124 lần hủy; chặn 274 lần trùng PT, 46 lần trùng hội viên, 9 lần hết buổi; **0 lỗi SQL lọt ra**; cả ba bất biến cuối bằng 0 |
| E. Một hội viên có hai gói PT, hai luồng đặt hai PT khác nhau vào cùng giờ (8 vòng) | không đo | **đúng 1 thành công mỗi vòng** (8/8 vòng); không giờ nào của hội viên bị đặt hơn 1 lần |
| F. Một gói: 4 luồng đặt và 4 luồng hủy liên tục | không đo | 28 lần đặt, 25 lần hủy thành công; **0 lỗi SQL**; số buổi còn lại khớp số lịch (lệch 0) |

Khi gặp deadlock, thủ tục tự thử lại tối đa 3 lần. Trong các lần chạy kịch bản D, E, F, không lỗi nào lọt ra tới người dùng.

**Giới hạn:** không thấy deadlock trong vài lần chạy trên một máy không có nghĩa là sẽ không bao giờ có deadlock. Để loại nguyên nhân chính, thứ tự khóa được thống nhất (gói → hội viên/lịch) ở cả `sp_DatLichPT` và `sp_HuyLichPT`; kịch bản F kiểm đúng tổ hợp đặt và hủy trên cùng một gói.

Kiểm thử chức năng (`sql/test/test_kb05_kb06_kb09.py`) đạt 17/17 phép, gồm:

- đặt thành công;
- trùng đúng giờ và chồng giờ một phần;
- trùng giờ của hội viên;
- đặt vào quá khứ, gói không phải gói PT, gói hết buổi;
- ngoài giờ mở cửa, kể cả buổi 23:30 vắt qua nửa đêm;
- hủy thì được hoàn buổi, và đặt lại được khung giờ đã hủy;
- hoàn thành ghi đúng chi nhánh tại ngày tập; chặn hoàn thành hai lần và chặn khi buổi chưa kết thúc;
- không hủy được buổi đã bắt đầu;
- KB06 trả kết quả trùng với bản đối chứng.

### 4.5 Kiểm thử đúng đắn và đồng thời cho các cụm khác

- **KB07, KB08, KB10:** bản "sau" cho kết quả giống hệt bản "trước": cùng số dòng, cùng tổng doanh thu, cùng tổng hoa hồng. Bộ kiểm thử độc lập có đáp án tính tay đạt 10/10, gồm lượt qua nửa đêm, hóa đơn hỗn hợp, thanh toán sai thứ tự, hoàn tiền và hủy hóa đơn. Trigger cho kết quả đúng khi thanh toán đủ, thanh toán một phần và khi hủy.
- **Đồng thời** (chạy trên bản sao CSDL):
  - 240 hóa đơn khác nhau thanh toán song song: 240/240 thành công.
  - 8 luồng cùng thanh toán một hóa đơn: đúng 1 thành công.
  - 8 luồng quét cùng một thẻ: đúng 1 lượt hợp lệ.
  - Lượt Spa cuối cùng: đúng 1 lượt được dùng, số lượt không âm.
  - Đã tìm ra và sửa hai deadlock thật: nạp lại doanh thu giữa lúc thanh toán, và đóng lượt cuối ngày giữa lúc check-out. Chi tiết ở `GD2/report/GD2_phan_Ngoc_va_ket_qua_do.md`, mục 7b.
- **SWITCH lưu trữ:** chuyển một tháng (khoảng 23.000 lượt) sang bảng lưu trữ mất vài chục mili-giây; số dòng và bảng tổng hợp không đổi; chuyển ngược lại cũng đúng.

### 4.6 Đối chiếu với 5 vấn đề của đề

| Vấn đề | Giải pháp | Bằng chứng |
| --- | --- | --- |
| VĐ1 Check-in giờ cao điểm | index theo cột bằng/khoảng, index lọc cho lượt đang mở, `sp_CheckIn` khóa dòng | KB01/KB02 dưới 1 ms; 8 luồng quét cùng thẻ không tạo lượt trùng |
| VĐ2 Trùng lịch PT khi đặt đồng thời | UPDLOCK + khóa khoảng + UNIQUE lọc; trừ buổi trong cùng giao dịch | mục 4.4: 8 lịch trùng → 1 |
| VĐ3 Log lớn, báo cáo chậm | bảng tổng hợp, trigger, phân vùng + SWITCH | KB07/KB08 giảm mạnh; phân vùng chỉ giúp bảo trì |
| VĐ4 Điểm/hạng khi thanh toán | cộng dồn O(1) trong giao dịch, chỉ nâng hạng, có đối soát | KB03 dưới 1 ms; bất biến điểm đạt |
| VĐ5 Lịch sử công tác, hoa hồng | `LICH_SU_CONG_TAC` + `MaCNDay` cho từng buổi | KB09/KB10 đúng cả khi PT điều chuyển |

### 4.7 Hạn chế

- Đây là số đo sơ bộ trên máy phát triển. Chưa đo trên cấu hình nhiều filegroup (nơi phân vùng có thể giúp giảm I/O) và chưa đo với tải người dùng thật.
- Chưa xác định được vì sao KB07 chậm hơn sau khi phân vùng. Plan chưa được chụp từ SSMS, mới chỉ xuất ra file `.sqlplan`.
- Số "đang tập" của KB07 là ước tính cận trên. Dữ liệu được sinh theo các phân phối đơn giản.
- Test đồng thời chạy trên một máy với 8–16 luồng, không phải tải thật.

### 4.8 Kiểm chứng trên máy thứ hai

Toàn bộ gói `GD2/` được dựng lại từ đầu trên một máy khác:

- **Môi trường:** SQL Server 2022 Developer chạy trong container Linux, Python 3 với ODBC Driver 18.
- **Các bước:** tạo CSDL trống, chạy schema, sinh dữ liệu bằng `02_seed_data_v2.py` (4,5 phút), đo ba giai đoạn, chạy toàn bộ kiểm thử.
- **Mục đích:** kiểm tra xem số liệu ở mục 4.3–4.5 có tái lập được hay không.

**Tính đúng: tái lập đầy đủ.**

- KB05/KB06/KB09: 17/17 đạt. Bộ kiểm thử độc lập KB07/KB08: 10/10 đạt. Trigger doanh thu: T1–T3 đạt.
- So bản "trước" với bản "sau": KB07 không lệch dòng nào; KB08 cùng tổng 367.464.738.475; KB10 cùng tổng 895.816.375. Các tổng này khác số của Vũ vì dữ liệu sinh ngẫu nhiên theo ngày chạy, nhưng hai bản luôn cho cùng một kết quả.
- 10 bất biến dữ liệu: tất cả bằng 0, trừ "lượt ở tương lai". Đây là lỗi do môi trường: container chạy giờ UTC, còn script sinh dữ liệu lấy giờ máy (+07). Không phải lỗi của code.
- VĐ2 đồng thời, giai đoạn "trước": A cho 8/8 thành công, 8 lịch trùng; B tạo 8 lịch cho gói còn 1 buổi. Giai đoạn "sau": A và B mỗi kịch bản chỉ còn 1 lịch; C có 1/6 thành công. D: 172 lần đặt, 114 lần hủy, chặn 284 lần trùng PT, 49 lần trùng hội viên, 8 lần hết buổi, **0 lỗi SQL**, ba bất biến đều bằng 0. E: 8/8 vòng, mỗi vòng đúng 1 thành công.
- Thanh toán đồng thời: 240/240 hóa đơn thành công trong 0,57 s; 8 luồng trên một hóa đơn cho 1 thành công; chạy song song với 4 lần nạp lại doanh thu, sau đó đối soát lệch 0.

**Logical reads: khớp sát** (đây là con số không phụ thuộc máy). Thời gian chậm hơn 1,5–5 lần vì chạy trong container, nhưng cùng chiều và cùng bậc. Một số dòng tiêu biểu:

| Phép đo | Reads trước → sau (Vũ) | Reads trước → sau (máy 2) | ms sau (Vũ / máy 2) |
| --- | --- | --- | --- |
| KB01 check-in | 55.835 → 35 | 53.247 → 37 | 0,20 / 0,81 |
| KB02 check-out | 54.800 → 16 | 52.174 → 21 | 0,13 / 0,38 |
| KB03 thanh toán | 4.864 → 107 | 4.888 → 129 | 0,84 / 1,22 |
| KB04 SĐT | 3.106 → 8 | 3.106 → 8 | 0,08 / 0,24 |
| KB05 đặt lịch PT | 1.561 → 42 | 1.562 → 103 | 0,20 / 0,63 |
| KB06 một tuần | 4.401 → 515 | 4.412 → 527 | 0,43 / 1,00 |
| KB07 12 tháng | 39.105 → 436 | 44.532 → 439 | 136,6 / 353,1 |
| KB08 1 tháng | 7.596 → 95 | 7.215 → 96 | 0,75 / 1,91 |
| KB10 1 tháng | 1.548 → 18 | 1.549 → 17 | 1,34 / 2,45 |

**Một điểm khác: kịch bản F gần như không được kiểm.** Trên máy thứ hai, F chỉ có 6 lần đặt thành công, 94 lần bị từ chối và **0 lần hủy**. Nguyên nhân nằm ở test, không ở thủ tục: luồng hủy gặp danh sách rỗng thì bỏ qua vòng thay vì chờ, nên chạy hết 25 vòng trước khi luồng đặt kịp tạo lịch. Phần lớn lần đặt bị từ chối vì các khung 15h–20h đã bị kịch bản D chiếm. Kết quả "28 đặt, 25 hủy" ở mục 4.4 phụ thuộc vào thời điểm chạy. **Đề xuất:** cho luồng hủy chờ đến khi có lịch, và cho F dùng một ngày riêng như kịch bản E. Sau khi sửa thì chạy lại.

> Khi chạy lại test đồng thời nhiều lần trên cùng một CSDL, cần khôi phục CSDL giữa các lần. Test để lại dữ liệu thử (`LHTEST…`, `DKTEST…`) gây lỗi trùng khóa ở lần sau, và giai đoạn "trước" gỡ index UNIQUE mà không tạo lại. Máy thứ hai đã dùng BACKUP/RESTORE giữa các lần chạy.

## 5. Ứng dụng demo

Ứng dụng viết bằng Streamlit + pyodbc. **Mọi thao tác đều gọi stored procedure**: hàm `call_proc` chỉ nhận tên bắt đầu bằng `sp_`. Chạy bằng `streamlit run GD2/app_vuanh/app_chung.py`, sau khi đặt biến môi trường `FITLIFE_SERVER` và `FITLIFE_DB`.

| Trang | Thủ tục | Kịch bản |
| --- | --- | --- |
| Check-in/out | `sp_CheckIn`, `sp_CheckOut` | KB01, KB02 |
| Thanh toán | `sp_ThanhToanHoaDon` | KB03 |
| Tra cứu hội viên | `sp_TimHoiVien` | KB04 |
| Đặt lịch PT | `sp_DatLichPT` | KB05 |
| Lịch của PT | `sp_LichCuaPT` | KB06 |
| Hoàn thành / hủy buổi PT | `sp_HoanThanhBuoiPT`, `sp_HuyLichPT` | KB09 |
| Lấp đầy | `sp_BaoCaoLapDay` | KB07 |
| Doanh thu | `sp_DoanhThuThang` | KB08 |
| Hoa hồng PT | `sp_DoiSoatHoaHong`, `sp_KiemTraChiNhanhDay` | KB10 |

Mỗi trang hiển thị thời gian xử lý. Ảnh dưới đây được chụp tự động bằng `report/chup_man_hinh.py` trên CSDL thử.

**Ảnh 1 – KB01, KB02: check-in và check-out.**

![KB01, KB02 check-in/check-out](screenshots/KB01_02_checkin_checkout.png)

**Ảnh 2 – KB03: thanh toán hóa đơn.**

![KB03 thanh toán](screenshots/KB03_thanh_toan.png)

**Ảnh 3 – KB04: tra cứu hội viên.**

![KB04 tra cứu](screenshots/KB04_tra_cuu.png)

**Ảnh 4 – KB05: đặt lịch PT thành công.**

![KB05 đặt lịch thành công](screenshots/KB05_dat_lich_thanh_cong.png)

**Ảnh 5 – KB05: đặt trùng khung giờ, bị chặn.**

![KB05 đặt trùng bị chặn](screenshots/KB05_dat_lich_trung_bi_chan.png)

**Ảnh 6 – KB06: lịch của một PT.**

![KB06 lịch của PT](screenshots/KB06_lich_cua_pt.png)

**Ảnh 7 – KB09: hoàn thành buổi PT.**

![KB09 hoàn thành buổi](screenshots/KB09_hoan_thanh_buoi.png)

**Ảnh 8 – KB07: báo cáo lấp đầy.**

![KB07 lấp đầy](screenshots/KB07_lap_day.png)

**Ảnh 9 – KB08: doanh thu theo tháng.**

![KB08 doanh thu](screenshots/KB08_doanh_thu.png)

**Ảnh 10 – KB10: đối soát hoa hồng PT.**

![KB10 hoa hồng](screenshots/KB10_hoa_hong.png)

## 6. Đánh giá cá nhân và đánh giá nhóm

Mục này do **từng thành viên tự viết**, không thể viết thay. Mỗi người nêu: thông tin cá nhân, phần việc thực tế đã làm và đã hiểu, khó khăn gặp phải, bài học rút ra, và đánh giá đóng góp của các thành viên khác.

**Vũ Anh (23127321):** **\[cần điền\]**

**Nguyễn Phạm Minh Ngọc:** **\[cần điền\]**

**Trần Nguyễn Đình Nhân:** **\[cần điền\]**

**Đánh giá chung của nhóm:** **\[cần điền\]**

## Phụ lục A. Chạy lại từ CSDL trống

```
sqlcmd -S . -E -Q "CREATE DATABASE FitLifeHub_Full"
sqlcmd -S . -E -d FitLifeHub_Full -I -f 65001 -i "01_schema (1).sql"
python GD2/datagen/02_seed_data_v2.py        # tùy chọn: FITLIFE_DB, FITLIFE_SERVER, CHECKIN_TOTAL, FITLIFE_TODAY
bash GD2/sql/benchmarks/chay_do_ba_giai_doan.sh
```

`sqlcmd` cần cờ `-I` (bật QUOTED\_IDENTIFIER, bắt buộc cho index lọc và trigger) và `-f 65001` (đọc file UTF-8). Thiếu `-I` thì gặp lỗi Msg 1934. Các kiểm thử nằm trong `sql/test/`; xem `GD2/README.md`.

Lưu ý khi chạy lại (rút ra từ lần dựng trên máy thứ hai):

- **Đổi xuống dòng kiểu Unix trước khi chạy trên Linux/macOS.** Nhiều file trong gói dùng CRLF. Riêng `chay_do_ba_giai_doan.sh` sẽ lỗi ngay ở dòng đầu (`set: -: invalid option`). Sửa bằng `sed -i 's/\r$//' <file>` hoặc `dos2unix`.
- **Tắt connection pooling của pyodbc khi chạy `test_dong_thoi_lich_pt.py`.** Script mở cursor mới trên kết nối cũ mà không đóng cursor trước, nên với ODBC Driver 18 sẽ gặp lỗi "Connection is busy with results for another command". Đặt `pyodbc.pooling = False` trước khi kết nối, hoặc sửa script để đóng cursor.
- **Khôi phục CSDL giữa các lần chạy test đồng thời** (xem ghi chú cuối mục 4.8).
- **Cho máy chủ và máy chạy script sinh dữ liệu cùng múi giờ.** Nếu không, bất biến "lượt ở tương lai" sẽ báo sai, và các lượt "đang mở hôm nay" sẽ lệch giờ.

## Phụ lục B. Đã biết và đã sửa trong lúc làm

- **Rà soát độc lập bằng ChatGPT** (hai vòng, đọc trực tiếp mã trong workspace).
  - Vòng 1 nêu 10 điểm, đã sửa:
    - hội viên có hai gói PT đặt đồng thời: khóa thêm dòng hội viên;
    - thứ tự khóa khi đặt và khi hủy khác nhau: nay hủy cũng khóa gói trước, lịch sau;
    - chỉ cho hoàn thành sau giờ kết thúc; không cho hủy buổi đã bắt đầu;
    - diễn giải lại UNIQUE và các số liệu trong báo cáo;
    - ghi rõ giới hạn của kiểm thử đồng thời trong README;
    - thêm hai kịch bản đồng thời E và F.
  - Vòng 2 nêu thêm 3 điểm:
    - **Lỗi giờ kết thúc vắt qua nửa đêm**: kiểu TIME quay về 00:xx nên buổi 23:30 lọt qua kiểm tra giờ đóng cửa. Đã sửa, có test T8b.
    - Hủy lịch khi không hoàn được buổi: nay vẫn hủy nhưng ghi rõ vào GhiChu, không chặn hủy vì dữ liệu bất thường.
    - Thủ tục được thiết kế cho cách gọi autocommit của ứng dụng; điều này đã được ghi rõ trong mã.
  - Ở vòng 2, kết luận của ChatGPT là "PLAN" (chưa chốt DONE), đưa ra trước khi các sửa trên được rà lại. Chưa có vòng 3.
- **Sức chứa chi nhánh.** Bản gốc đặt sức chứa 130–200 người. Khối lượng check-in sinh theo kế hoạch (3 triệu lượt, dồn vào giờ cao điểm, tăng dần theo số hội viên) đẩy số người có mặt lúc cao điểm các tháng gần đây lên khoảng 800–900, tức tỷ lệ lấp đầy trên 400%. Bộ sinh dữ liệu nhân sức chứa lên 5 lần (650–1.000) để tỷ lệ cao điểm quanh 80–100%. Đây chỉ là điều chỉnh dữ liệu tổng hợp, không ảnh hưởng đến thủ tục hay số đo.
- **Script sinh dữ liệu bản đầu (`02_seed_data.py` của Ngọc) và các lỗi đã sửa trong `02_seed_data_v2.py`:**
  - dừng giữa chừng ở `LICH_HEN_PT`, vì `UNIQUE (MaLichHenCu)` chỉ cho một giá trị NULL;
  - lịch PT trùng (PT, ngày, giờ): 8.840 nhóm trùng, nên không tạo được index UNIQUE (Msg 1505);
  - không có hóa đơn ở trạng thái chờ thanh toán;
  - điểm và tổng chi tiêu ngẫu nhiên, không khớp hóa đơn;
  - `SoBuoiPTConLai` ngẫu nhiên: chỉ 921/12.285 gói khớp với số lịch;
  - lượt check-in dồn vào tháng cuối.
- **Deadlock do bản nạp doanh thu cũ:** 188/240 lần thanh toán bị deadlock khi chạy song song. Tác vụ đóng lượt cuối ngày cũng deadlock với check-out. Cả hai đã sửa (mục 4.5).
- **Bản `03_partition.sql` ngày 28/11 của Ngọc (trong `zalo/`) không được dùng.** Bản này đã sửa được lỗi tính sai KB07/KB08 mà Vũ nêu: rà soát độc lập không thấy chênh lệch nào, KB07 khớp 141.551/141.551 ô, KB08 khớp tổng. Tuy vậy vẫn còn ba vấn đề:
  1. Khối chuyển index sang scheme phân vùng lỗi Msg 8711 và Msg 8124, nên index không aligned và SWITCH thất bại (Msg 7733).
  2. Có 4 trigger cập nhật bảng tổng hợp theo từng dòng. Trên máy rà soát, một lượt check-in chậm khoảng 130 lần (0,20 → 25,8 ms) và một hóa đơn chậm khoảng 1.000 lần (0,31 → 321 ms). Trên máy Vũ, KB01 chậm khoảng 50 lần và KB03 khoảng 1.500 lần.
  3. Khi có trigger, 210/240 lượt check-in đồng thời bị deadlock.

  Chi tiết ở `GD2/report/GD2_phan_Ngoc_va_ket_qua_do.md` mục 8 và tài liệu rà soát [Rà soát phần của Ngọc – GĐ2 FitLife Hub](https://claude.ai/artifact/Lp3goCW5AhSLMuobDyf9ZS). Script rà soát nằm trong repo, ở `sql/test/ra_soat_ngoc/`.
- **Lỗi của gói nộp phát hiện khi dựng lại trên máy thứ hai:** file CRLF, lỗi "Connection is busy" trong test đồng thời, test để lại dữ liệu thử, kịch bản F gần như không kiểm được phần hủy. Xem mục 4.8 và Phụ lục A. Các lỗi này chưa được sửa trong gói `GD2/`.
