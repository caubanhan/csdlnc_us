# Báo cáo Giai đoạn 2 – FitLife Hub (Cơ sở dữ liệu nâng cao)

> **Cách đọc số liệu.** Mọi số đo trong báo cáo là **số đo sơ bộ trên một máy phát triển, một người dùng, cache ấm**, đo ở phía client (gồm cả thời gian nhận kết quả), trung vị của 7 lần chạy sau 1 lần khởi động. Số "logical reads" lấy từ bộ đếm phiên của SQL Server. Dữ liệu là **dữ liệu tổng hợp** do script sinh, nên tỷ lệ (ví dụ 98% hội viên hạng Silver) chỉ để minh họa. Bảng số đo trong mục 4 được dựng tự động từ file kết quả (`sql/benchmarks/*.json`) bằng `report/xay_bao_cao_gd2.py`.

## 1. Thông tin nhóm, phân công, mức độ hoàn thành

| Thành viên | Cụm vấn đề | Kịch bản | Vai trò chung |
|---|---|---|---|
| Vũ Anh (23127321) | VĐ1 Check-in giờ cao điểm, VĐ4 Điểm/hạng khi thanh toán | KB01, KB02, KB03, KB04 | Ma trận tham chiếu và mẫu phân tích truy vấn |
| Nguyễn Phạm Minh Ngọc | VĐ3 Log lớn và báo cáo chậm, VĐ5 Lịch sử công tác và hoa hồng | KB07, KB08, KB10 | Script tạo CSDL, sinh dữ liệu |
| Trần Nguyễn Đình Nhân | VĐ2 Chống trùng lịch PT (giao dịch đồng thời) | KB05, KB06, KB09 | Khung ứng dụng Streamlit, ghép báo cáo |

**Mức độ hoàn thành** (theo lộ trình T1–T5 trong kế hoạch):

| Hạng mục | Trạng thái | Ghi chú |
|---|---|---|
| Lược đồ SQL Server (27 bảng), script chạy từ CSDL trống | Xong | `01_schema (1).sql` (bản vá của Ngọc ngày 28/11) |
| Sinh dữ liệu lớn (80.000 hội viên, 3 triệu lượt check-in) | Xong | `GD2/datagen/02_seed_data_v2.py` |
| Phân vùng, bảng tổng hợp, trigger, thủ tục (KB01–KB10) | Xong | `GD2/sql/*.sql` |
| Đo trước/sau cho cả 10 kịch bản, kiểm thử đúng đắn, thử đồng thời | Xong, số đo sơ bộ | mục 4 |
| Ứng dụng Streamlit (9 trang, mọi thao tác gọi stored procedure) | Xong | mục 5 |
| Ảnh execution plan chụp từ SSMS, ảnh board GitHub, video demo | **Nhóm tự làm** | file `.sqlplan` đã xuất sẵn; chưa có ảnh chụp |
| Đánh giá cá nhân, đánh giá nhóm | **Từng thành viên tự viết** | mục 6 |

> **Ghi chú trung thực về công việc.** Phần dữ liệu lớn, phân vùng, KB07/KB08/KB10 (của Ngọc) và phần VĐ2 (KB05/KB06/KB09, của Nhân) được Vũ Anh hoàn thiện cùng trợ lý AI để không chậm tiến độ; file gốc của Ngọc (`01_schema.sql`, `02_seed_data.py`, `03_partition.sql`) được giữ nguyên, nhận xét về bản của Ngọc ở `GD2/report/GD2_phan_Ngoc_va_ket_qua_do.md` mục 8. Từng thành viên cần đọc và hiểu phần đã làm thay mình trước khi nộp, và sửa mục này cho đúng thực tế đóng góp.

**Ảnh board GitHub qua các tuần:** *(nhóm chèn ảnh T1–T5; không thể tạo tự động)*.

## 2. Tóm tắt GĐ1 và các chỗ đã vá lược đồ

GĐ1 cho ra EER 21 bảng, phân tích tần suất và ràng buộc, cùng 5 vấn đề: VĐ1 check-in giờ cao điểm, VĐ2 trùng lịch PT khi đặt đồng thời, VĐ3 log lớn và báo cáo chậm, VĐ4 điểm/hạng khi thanh toán, VĐ5 lịch sử công tác và hoa hồng. GĐ2 cài đặt thành CSDL SQL Server và chứng minh bằng số đo.

| Vá lược đồ | Lý do | Trạng thái |
|---|---|---|
| Thêm `TONG_HOP_CHECKIN`, `TONG_HOP_DOANH_THU` | Bảng tổng hợp cho VĐ3 | Có trong schema |
| Thêm `DANH_GIA_PT`, `THIET_BI_CUA`, `LICH_SU_TON_KHO`, `CN_DICH_VU`, `GHI_NHAN_SUA_TRANG_THAI` | Chức năng CN07, CN28, check-in ghi cửa/thiết bị, CN17, CN37 | Có trong schema (tổng 27 bảng) |
| `HOI_VIEN`: Email, CCCD (UNIQUE), GioiTinh, NgaySinh, NgayDangKy | Tra cứu KB04, hồ sơ | Có |
| `CHI_NHANH`: SDT, GioMoCua, GioDongCua, SucChua | Tính tỷ lệ lấp đầy, kiểm tra giờ vào cổng | Có |
| `HOA_DON`: TongTruocGiam, GiamGia | Doanh thu, điểm | Có |
| `NHAT_KY_CHECKIN`: `MaCheckIn BIGINT IDENTITY`, PK `(ThoiGianVao, MaCheckIn)` | Phân vùng theo tháng | Có |
| CHECK cho các cột trạng thái | Ràng buộc B.2 | Có (hàng chục ràng buộc CHECK) |
| **Phát hiện trong GĐ2:** `UQ_LICH_HEN_THAYTHE UNIQUE (MaLichHenCu)` chỉ cho một giá trị NULL | Script sinh dữ liệu dừng giữa chừng | Đổi thành filtered unique index `WHERE MaLichHenCu IS NOT NULL` (có trong `01_schema (1).sql`) |

## 3. Thiết kế mức vật lý

### 3.1 Mười kịch bản (6 ghi, 4 chỉ đọc, nối thành một mạch)

Tra cứu hội viên (KB04) → mua gói, thanh toán (KB03) → vào cổng, ra cổng (KB01, KB02) → đặt PT, xem lịch, hoàn thành buổi (KB05, KB06, KB09) → báo cáo vận hành (KB07, KB08, KB10).

| Mã | Kịch bản | Đọc/Ghi | Bảng chính | Tần suất | Vấn đề |
|---|---|---|---|---|---|
| KB01 | Quét QR: xác thực quyền vào cổng, ghi lượt check-in | Đ + G | HOI_VIEN, DANG_KY_GOI, NHAT_KY_CHECKIN | 16.000/ngày, 10.000 trong 17h–20h | VĐ1 |
| KB02 | Check-out; tự đóng lượt quên check-out lúc đóng cửa | G | NHAT_KY_CHECKIN | 13.700/ngày + 12 lần chạy nền | VĐ1 |
| KB03 | Thanh toán hóa đơn, cộng điểm, xét nâng hạng | Đ + G | HOA_DON, THANH_TOAN, HOI_VIEN, LICH_SU_DIEM | khoảng 510/ngày | VĐ4 |
| KB04 | Tra cứu hội viên theo SĐT, CCCD, tên | Đ | HOI_VIEN, DANG_KY_GOI | 1.500/ngày | tần suất cao |
| KB05 | Đặt lịch PT (hai hội viên bấm cùng lúc) | Đ + G | LICH_HEN_PT, DANG_KY_GOI, LICH_SU_CONG_TAC | 1.000/ngày | VĐ2 |
| KB06 | Xem lịch của một PT trong ngày/tuần | Đ | LICH_HEN_PT | 1.200/ngày | tần suất cao |
| KB07 | Báo cáo tỷ lệ lấp đầy theo khung giờ/chi nhánh | Đ | NHAT_KY_CHECKIN, TONG_HOP_CHECKIN | 60/ngày | VĐ3 |
| KB08 | Doanh thu theo tháng của chi nhánh và toàn hệ thống | Đ | HOA_DON, THANH_TOAN, TONG_HOP_DOANH_THU | khoảng 70/ngày | VĐ3 |
| KB09 | Hoàn thành buổi PT, chốt hoa hồng theo chi nhánh dạy | Đ + G | LICH_HEN_PT, LICH_SU_CONG_TAC, HUAN_LUYEN_VIEN | 900/ngày | VĐ5 |
| KB10 | Đối soát hoa hồng PT theo tháng, tra chi nhánh công tác tại một thời điểm | Đ | LICH_HEN_PT, LICH_SU_CONG_TAC | 1/tháng + 20/ngày | VĐ5 |

Chức năng tìm kiếm (KB04), thêm (check-in, đặt lịch), sửa (thanh toán, hoàn thành buổi), xóa/hủy (hủy lịch PT) và thống kê (KB07, KB08, KB10) đều có trên ứng dụng, gồm cả tần suất cao và thấp.

### 3.2 Ma trận tham chiếu truy vấn (cột lọc, loại, tần suất, index cuối cùng)

Ký hiệu: Đ = đọc, G = ghi. Cột lọc: điều kiện bằng (=) trước, khoảng sau. Index là **bản cuối cùng đã cài**.

| KB | Bảng | Cột lọc | Loại | Tần suất/ngày | Index cuối cùng | Tác động ghi |
|---|---|---|---|---|---|---|
| KB01 | HOI_VIEN | MaTheTuQR | Đ | 16.000 | UNIQUE có sẵn | không thêm |
| KB01 | DANG_KY_GOI | MaHV =, TrangThaiGoi =, NgayKetThuc ≥ | Đ | 16.000 | `IX_DANG_KY_GOI_MaHV_TrangThai_NgayKetThuc` | bảng ghi ít, chấp nhận |
| KB01/02 | NHAT_KY_CHECKIN | MaHV =, ThoiGianRa IS NULL; MaCN = (đóng lượt) | Đ + G | 16.000 G + 13.700 G | 2 index **có điều kiện** (chỉ lượt đang mở) | nhỏ vì chỉ chứa lượt mở |
| KB01 | LICH_HEN_PT | MaDK =, NgayTap = | Đ | một phần của 16.000 | `IX_LICH_HEN_PT_MaDK_NgayTap` | nhẹ |
| KB03 | HOA_DON, DANG_KY_GOI, HOI_VIEN, LICH_SU_DIEM | MaHD = / MaHV = | Đ + G | 510 | PK; `IX_DANG_KY_GOI_MaHD` | cộng dồn O(1) |
| KB04 | HOI_VIEN | SDT = / CCCD = / HoTen LIKE | Đ | 1.500 | UNIQUE (SDT, CCCD); `IX_HOI_VIEN_HoTen` | HOI_VIEN ghi ít |
| KB05 + KB06 | LICH_HEN_PT | MaPT =, NgayTap = (khoảng), GioBatDau | Đ + G | 1.000 + 1.200 | **một** index `UX_LICH_HEN_PT_MaPT_NgayTap_Gio`: UNIQUE `(MaPT, NgayTap, GioBatDau)` INCLUDE `(GioKetThuc, TrangThaiLich, MaDK, MaCNDay)` `WHERE TrangThaiLich <> N'Hủy'` | vừa chặn trùng vừa phục vụ xem lịch |
| KB07 | NHAT_KY_CHECKIN / TONG_HOP_CHECKIN | ThoiGianVao (khoảng), MaCN | Đ | 60 | partition theo tháng; bảng tổng hợp (PK `(MaCN, Ngay, KhungGio)`) | nạp theo lô, không trigger |
| KB08 | THANH_TOAN / TONG_HOP_DOANH_THU | ThoiGianTT (khoảng), MaCN | Đ | khoảng 70 | `IX_THANH_TOAN_ThoiGianTT_ThanhCong` (có điều kiện); trigger trên HOA_DON | chỉ chạy khi hóa đơn đổi trạng thái |
| KB09 | LICH_HEN_PT, LICH_SU_CONG_TAC, HUAN_LUYEN_VIEN | MaLichHen =; MaNV =, TuNgay ≤ | Đ + G | 900 | PK có sẵn `(MaNV, TuNgay)`, không cần index mới | không thêm |
| KB10 | LICH_HEN_PT | NgayTap (khoảng), TrangThaiLich | Đ | 1/tháng + 20/ngày | `IX_LICH_HEN_PT_HoaHong_NgayTap` (có điều kiện: Đã hoàn thành) | nhẹ |

**Nhận xét (tổng hợp theo bảng).**
- `NHAT_KY_CHECKIN` bị **ghi nhiều nhất** (khoảng 29.700 lần/ngày), nên chỉ gắn 2 index và cả hai đều có điều kiện (chỉ chứa lượt đang mở, nhỏ và tự thu nhỏ khi check-out). Không gắn index đầy đủ nào lên bảng này; khóa clustered `(ThoiGianVao, MaCheckIn)` đã phục vụ lọc theo thời gian.
- `DANG_KY_GOI` đọc nhiều (khoảng 17.500/ngày) và ghi ít (khoảng 1.500), nên đầu tư index là đáng.
- `LICH_HEN_PT` có 3 nhóm truy vấn (KB01, KB05/06, KB10). Để không phình số index, KB05 và KB06 dùng chung **một** index; KB10 dùng index có điều kiện riêng vì lọc theo ngày chứ không theo PT.
- Các số đọc/ghi là phép cộng tần suất kế hoạch, không phải số đo DMV; chỉ dùng để quyết định thứ tự ưu tiên.

### 3.3 Mẫu phân tích truy vấn (mỗi kịch bản một mẫu, rút gọn theo 11 mục của mẫu chung)

**KB01 – Quét QR vào cổng.** (1) 16.000 lần/ngày, mục tiêu dưới 50 ms. (2–4) Bản trước: tra thẻ, kiểm tra lượt mở và gói bằng quét bảng; **37,7 ms, 55.835 trang**. (5) Không có index trên `DANG_KY_GOI` theo `MaHV`; kiểm tra lượt chưa check-out phải quét `NHAT_KY_CHECKIN` 3 triệu dòng. (6) Index `DANG_KY_GOI (MaHV, TrangThaiGoi, NgayKetThuc)` (cột bằng trước, khoảng sau) và filtered index lượt đang mở; thủ tục `sp_CheckIn` khóa dòng hội viên (UPDLOCK) trong giao dịch ngắn. (7–8) Bản sau: **0,20 ms, 35 trang**. (10) Kết quả giống bản trước; bài thử 8 luồng quét cùng một thẻ cho đúng 1 lượt hợp lệ. (11) Đánh đổi: thêm 2 index có điều kiện trên bảng ghi nhiều.

**KB02 – Check-out và tự đóng lượt.** (1) 13.700 check-out/ngày + 12 lần chạy nền. Check-out: bản trước **59,9 ms, 54.800 trang**, bản sau **0,13 ms, 16 trang**. Tự đóng lượt (một chi nhánh): bản trước **61,0 ms, 56.086 trang**, bản sau **7,75 ms, 4.380 trang**. (5) Bản trước lọc `ThoiGianRa IS NULL` trên cả bảng. (6) Filtered index theo `MaHV` và theo `MaCN`; `sp_TuDongDongLuot` đóng theo **lô 200 dòng** (một lệnh UPDATE lớn đi qua index theo chi nhánh sẽ deadlock với check-out đang chạy, đã đo) và thử lại khi bị deadlock. (11) Đóng theo lô làm thủ tục này chậm hơn một chút so với một lệnh UPDATE, đổi lại không gây lỗi cho check-out.

**KB03 – Thanh toán, cộng điểm, xét hạng.** (1) khoảng 510/ngày. Bản trước: tính lại điểm/chi tiêu bằng quét hóa đơn **49,9 ms, 4.864 trang**; bản sau cộng dồn O(1) vào `HOI_VIEN`: **0,84 ms, 107 trang**. (6) `sp_ThanhToanHoaDon` trong một giao dịch: khóa hóa đơn, ghi `THANH_TOAN`, kích hoạt gói, cộng điểm, chỉ **nâng** hạng khi vượt ngưỡng (hạ hạng làm ở `sp_ChotHangCuoiNam`). (10) Điểm hiện tại = tổng `LICH_SU_DIEM` cho mọi hội viên (bất biến kiểm trên toàn bảng). (11) Số liệu cộng dồn có thể lệch nếu sửa tay; đã có `sp_DoiSoatDiemHang`.

**KB04 – Tra cứu hội viên.** (1) 1.500/ngày. SĐT: **14,7 ms, 3.106 trang** → **0,08 ms, 8 trang**; CCCD: **15,2 ms, 3.106 trang** → **0,10 ms, 8 trang**; tên bắt đầu bằng: **26,9 ms, 5.892 trang** → **0,14 ms, 18 trang**. Tên **chứa** (cùng giới hạn 50 dòng, so sánh công bằng): **219,3 ms, 309.981 trang** → **0,98 ms, 208 trang**. (5) `LIKE '%abc%'` không dùng được Seek; phần giảm đến chủ yếu từ index trên `DANG_KY_GOI` (tra gói của từng hội viên tìm được), chưa tách riêng bằng plan. (11) Giao diện nên mặc định "bắt đầu bằng".

**KB05 – Đặt lịch PT (chống trùng).** (1) 1.000/ngày. Bản trước: `IF EXISTS` rồi `INSERT`, không giao dịch, trừ buổi không điều kiện: **6,86 ms, 1.561 trang**. **Lỗi chứng minh được:** 8 hội viên cùng đặt một PT một giờ, cả 8 đều "thành công" (8 lịch trùng trong bảng); một gói chỉ còn 1 buổi tạo ra 8 lịch. (6) Ba lớp chặn: (1) khóa dòng gói rồi khóa dòng hội viên (UPDLOCK; thứ tự gói → hội viên, để hai gói PT của cùng một hội viên cũng xếp hàng); (2) kiểm tra chồng khoảng giờ của PT và của hội viên dưới khóa khoảng (UPDLOCK, HOLDLOCK); (3) index UNIQUE lọc `(MaPT, NgayTap, GioBatDau) WHERE TrangThaiLich <> N'Hủy'` là lớp cuối trong CSDL. **UNIQUE chỉ chặn hai buổi cùng giờ bắt đầu**; việc chặn hai khoảng chồng nhau (ví dụ 10:00–11:00 và 10:30–11:30) dựa vào bước (2). Thủ tục còn kiểm tra gói, hạn gói, PT có công tác ngày đó, giờ mở cửa, hội viên không trùng giờ. (8) Bản sau: **0,20 ms, 42 trang**; thứ cần so ở KB05 là **tính đúng**, không phải tốc độ. (11) Đánh đổi: thêm một index (bảng ghi khoảng 1.000/ngày).

**KB06 – Lịch của một PT.** (1) 1.200/ngày. Hai tháng: **31,0 ms, 4.637 trang** → **2,10 ms, 3.436 trang**; một tuần: **24,4 ms, 4.401 trang** → **0,43 ms, 515 trang**. (6) Cùng index với KB05, cột khóa `(MaPT, NgayTap)` đứng đầu và INCLUDE đủ cột hiển thị (covering). Truy vấn lặp lại đúng `TrangThaiLich <> N'Hủy'` để optimizer dùng được index lọc.

**KB07 – Báo cáo lấp đầy.** (1) 60/ngày. Một tháng: **36,1 ms, 8.242 trang** → **3,78 ms, 87 trang**; ba tháng: **687,9 ms, 19.540 trang** → **38,9 ms, 152 trang**; mười hai tháng: **1.498 ms, 39.105 trang** → **136,6 ms, 436 trang**. (6) Ba mức so sánh: bảng gốc, **chỉ phân vùng** theo tháng, và đọc bảng tổng hợp. (9) **Phân vùng không làm các truy vấn này nhanh hơn** (xem mục 4.3); giá trị của nó là bảo trì và SWITCH tháng cũ. Phần giảm lớn đến từ bảng tổng hợp. (11) Số "đang tập" là ước tính (cận trên), và bảng tổng hợp phải nạp lại sau khi đóng lượt cuối ngày.

**KB08 – Doanh thu theo tháng.** (1) khoảng 70/ngày. Một tháng: **26,2 ms, 7.596 trang** → **0,75 ms, 95 trang**; mười hai tháng: **138,2 ms, 7.596 trang** → **8,69 ms, 95 trang**. (6) Bảng `TONG_HOP_DOANH_THU` do **trigger trên `HOA_DON`** giữ theo thời gian thực, chỉ phản ứng khi `TrangThaiHD` đổi vào/ra "Đã thanh toán". Doanh thu ghi nhận theo ngày thanh toán thành công muộn nhất; hóa đơn hỗn hợp tách phần sản phẩm và phần gói. (11) Trigger không bắt được sửa trực tiếp hóa đơn đã thanh toán; có thủ tục đối soát chạy đêm.

**KB09 – Hoàn thành buổi PT, chốt hoa hồng.** (1) 900/ngày. Bản trước gán chi nhánh **hiện tại** của PT: **0,40 ms, 18 trang**; bản sau lấy chi nhánh công tác **vào ngày tập** theo `LICH_SU_CONG_TAC`: **0,30 ms, 37 trang**. (5) Cả hai nhanh vì `LICH_SU_CONG_TAC` chỉ vài trăm dòng và đã có PK `(MaNV, TuNgay)`; điểm khác là **tính đúng** (bản trước gán sai chi nhánh cho buổi diễn ra trước khi PT điều chuyển, kiểm thử T10). (6) Chỉ cho hoàn thành **sau giờ kết thúc** buổi tập. Khóa dòng lịch để hai phiên cùng bấm "hoàn thành" không chốt hai lần: 1 thành công, 5 bị chặn khi 6 luồng cùng bấm.

**KB10 – Đối soát hoa hồng.** (1) 1/tháng + 20/ngày. Một tháng: **8,65 ms, 1.548 trang** → **1,34 ms, 18 trang**; tra chi nhánh công tác tại một ngày: **0,17 ms, 2 trang** → **0,11 ms, 2 trang** (đã tối ưu sẵn bằng PK). (6) Hoa hồng theo `MaCNDay` của từng buổi (đúng cả khi PT đã điều chuyển); có thủ tục `sp_KiemTraChiNhanhDay` kiểm tra chi nhánh dạy so với lịch sử công tác.

### 3.4 Giải pháp và cài đặt

| Giải pháp | File | Phục vụ |
|---|---|---|
| Bản chưa tối ưu (để đo "trước") | `sql/02_procs_baseline_vd1_vd4.sql`, `06_baseline_kb07_kb08_kb10.sql`, `10_baseline_kb05_kb06_kb09.sql` | KB01–KB10 |
| Phân vùng `NHAT_KY_CHECKIN` theo tháng (RANGE RIGHT, 2025-01 đến 2027-12), thủ tục thêm phân vùng | `sql/03_partition.sql` | KB07 (bảo trì) |
| Index (có điều kiện, UNIQUE lọc, covering) | `sql/04_*`, `07_*`, `11_*` | KB01–KB10 |
| Thủ tục bản tối ưu | `sql/05_procs_vd1_vd4.sql`, `08_*`, `12_*` | KB01–KB10 |
| Bảng tổng hợp, trigger doanh thu, thủ tục nạp và đối soát | `sql/08_procs_kb07_kb08_kb10.sql` | KB07, KB08 |
| Lưu trữ tháng cũ bằng `SWITCH PARTITION` | `sql/09_luu_tru_switch.sql` | VĐ3 |
| Dữ liệu | `datagen/02_seed_data_v2.py` | tất cả |

Phân vùng: `PF_NhatKyCheckin_Thang` (DATETIME2(0), RANGE RIGHT, từ 2025-02-01 đến 2027-12-01, 37 phân vùng), scheme cùng filegroup `PRIMARY`; khóa chính `(ThoiGianVao, MaCheckIn)` nằm trên scheme, hai index lọc cùng scheme (aligned) nên SWITCH được. Thêm tháng mới bằng `sp_ThemPhanVungThang`.

## 4. Phân tích kết quả

### 4.1 Dữ liệu

| Bảng | Số dòng |
|---|---|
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

Khóa ngoại được thỏa vì chèn theo thứ tự khóa ngoại; kiểm tra bằng 10 bất biến trên toàn bảng (`sql/test/check_data_invariants.sql`, kỳ vọng 0 vi phạm): không hội viên nào có hai lượt đang mở hoặc hai lượt trong cùng một ngày; không lượt ở tương lai; không lịch PT trùng (PT, ngày, giờ); chi nhánh dạy khớp lịch sử công tác; điểm hiện tại bằng tổng lịch sử điểm; hóa đơn đã thanh toán khớp tổng thanh toán; số buổi PT còn lại của gói bằng tổng buổi trừ số lịch chưa hủy.

### 4.2 Quy trình đo
Ba giai đoạn trên cùng CSDL: **trước** (bản chưa tối ưu, không index phụ, không phân vùng, đã REBUILD để loại ảnh hưởng của phân mảnh), **chỉ phân vùng**, **sau** (index, thủ tục, bảng tổng hợp). Không cài index trước khi đo "trước". Các phép đo ghi dữ liệu được bọc BEGIN TRAN … ROLLBACK để mỗi lượt đo chạy trên cùng trạng thái. Chạy lại toàn bộ bằng `sql/benchmarks/chay_do_ba_giai_doan.sh`.

### 4.3 Kết quả trước/sau

| KB | Phép đo | Trước: ms / reads | Chỉ phân vùng: ms / reads | Sau: ms / reads | Giảm (thời gian; reads) |
|---|---|---|---|---|---|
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
| KB09 | Hoàn thành buổi PT, chốt hoa hồng | 0,40 / 18 | 0,39 / 18 | 0,30 / 37 | x1,3; nhiều hơn x2,1 |
| KB10a | Đối soát hoa hồng 1 tháng | 8,65 / 1.548 | 8,34 / 1.549 | 1,34 / 18 | x6,5; x86,0 |
| KB10b | Chi nhánh công tác của 1 PT tại 1 ngày | 0,17 / 2 | 0,20 / 2 | 0,11 / 2 | x1,5; ≈ như nhau |

**Nhận xét.**
1. **Đường nóng (KB01–KB04) giảm từ hàng chục mili-giây xuống khoảng 1 ms hoặc thấp hơn (KB03 khoảng 1 ms, các kịch bản còn lại dưới 0,5 ms)** nhờ index theo cột bằng trước, khoảng sau và index lọc cho lượt đang mở; số trang đọc giảm từ hàng chục nghìn xuống vài chục.
2. **Phân vùng không làm các truy vấn này nhanh hơn, KB07 còn chậm hơn** (cột "chỉ phân vùng"). Nguyên nhân khả dĩ: khóa clustered của `NHAT_KY_CHECKIN` đã bắt đầu bằng `ThoiGianVao`, nên lọc theo tháng đã là range seek trước khi phân vùng. Plan thực xác nhận **partition elimination hoạt động** (KB07 một tháng đọc 3/37 phân vùng, mười hai tháng đọc 14/37) nhưng plan trước và sau cùng dạng toán tử (DOP 8), nên **nguyên nhân chậm hơn chưa được xác định**. Giá trị của phân vùng ở đây là bảo trì: thêm tháng bằng SPLIT, lưu trữ tháng cũ bằng SWITCH trong vài chục mili-giây.
3. **KB07/KB08 giảm mạnh nhờ đọc dữ liệu đã cộng sẵn**, đổi lại phải duy trì: bảng KB07 nạp lại sau khi đóng lượt cuối ngày; trigger KB08 chỉ bắt thay đổi trạng thái hóa đơn, nên có thủ tục đối soát (kỳ vọng 0 dòng lệch).
4. **KB09, KB10b nhanh sẵn** vì `LICH_SU_CONG_TAC` rất nhỏ và đã có PK `(MaNV, TuNgay)`; điểm đáng nói là **đúng đắn** (chi nhánh dạy tại ngày tập).
5. **KB04 "tên chứa":** dòng so sánh công bằng là dòng "cùng giới hạn 50 dòng"; bản đầu trả 1.695 dòng nên không so được.
6. **Đo ở phía client, cache ấm, một người dùng:** thời gian KB01 dưới 1 ms là của thủ tục khi dữ liệu đã nằm trong bộ nhớ, không phải độ trễ người dùng cuối. Có dao động giữa các lần chạy; chênh lệch dưới khoảng 2 lần không nên diễn giải.

### 4.4 VĐ2 – Chống trùng lịch PT (đúng đắn khi đồng thời)

Chạy trên snapshot rồi khôi phục (`sql/benchmarks/test_dong_thoi_lich_pt.py`). "Trước": gỡ index UNIQUE và gọi `sp_DatLichPT_base` với độ trễ giữa kiểm tra và ghi 150 ms.

| Kịch bản | Trước (không chống trùng) | Sau (`sp_DatLichPT`) |
|---|---|---|
| A. 8 hội viên khác nhau cùng đặt một PT, một giờ | 8/8 "thành công", **8 lịch trùng** trong bảng | 1 thành công, 7 bị chặn; **1 lịch** trong bảng |
| B. Một gói còn 1 buổi, 8 luồng đặt 8 giờ khác nhau | tạo ra **8 lịch** cho 1 buổi (các lệnh trừ buổi bị CHECK từ chối nhưng lịch đã ghi) | **1 lịch**, 7 bị chặn |
| C. 6 luồng cùng "hoàn thành" một buổi | (không đo) | 1 thành công, 5 bị chặn |
| E. Một hội viên có hai gói PT, hai luồng đặt hai PT khác nhau cùng giờ (8 vòng, x3 lần chạy) | (không đo) | **đúng 1 thành công mỗi vòng** (8/8 vòng), 0 giờ bị đặt hơn 1 lần |
| F. Một gói: 4 luồng đặt + 4 luồng hủy liên tục | (không đo) | 28 đặt, 25 hủy thành công; **0 lỗi SQL**; số buổi còn lại khớp lịch (lệch 0) |
| D. 16 luồng x 40 thao tác đặt/hủy ngẫu nhiên trên 14 PT x 6 giờ (640 thao tác) | (không đo) | 180 đặt thành công, 124 hủy; chặn 274 trùng PT, 46 trùng hội viên, 9 hết buổi; **0 lỗi SQL lọt ra**; bất biến cuối: khung_gio_bi_dat_hon_1_lan = 0, goi_am_buoi = 0, goi_lech_so_buoi_voi_lich = 0 |

Deadlock (nếu có) được thủ tục tự thử lại tối đa 3 lần; trong các lần chạy các kịch bản D, E, F không có lỗi nào lọt ra người dùng. **Giới hạn:** việc không thấy deadlock trong vài lần chạy trên một máy không phải là bảo đảm không bao giờ deadlock; thứ tự khóa đã được thống nhất (gói → hội viên/lịch) ở cả `sp_DatLichPT` và `sp_HuyLichPT` để loại nguyên nhân chính, và kịch bản F kiểm đúng tổ hợp đặt/hủy cùng gói. Kiểm thử chức năng (`sql/test/test_kb05_kb06_kb09.py`): 17/17 phép đạt (đặt thành công, trùng đúng giờ và chồng giờ một phần, trùng hội viên, quá khứ, gói không phải PT, hết buổi, ngoài giờ (kể cả buổi 23:30 vắt qua nửa đêm), hủy hoàn buổi và đặt lại khung đã hủy, hoàn thành đúng chi nhánh tại ngày tập, chặn hoàn thành hai lần và khi buổi chưa kết thúc, không hủy buổi đã bắt đầu, KB06 trùng bản đối chứng).

### 4.5 Kiểm thử đúng đắn và đồng thời cho các cụm khác
- **KB07/KB08/KB10:** bản "sau" cho kết quả giống hệt bản "trước" (cùng số dòng, cùng tổng doanh thu, cùng tổng hoa hồng); bộ kiểm thử độc lập có đáp án tính tay 10/10 (lượt qua nửa đêm, hóa đơn hỗn hợp, thanh toán sai thứ tự, hoàn tiền, hủy hóa đơn); trigger đúng khi thanh toán đủ, một phần và hủy.
- **Đồng thời (snapshot):** 240 hóa đơn khác nhau thanh toán song song: 240/240 thành công; 8 luồng cùng thanh toán một hóa đơn: đúng 1 thành công. Quét 8 luồng cùng một thẻ: đúng 1 lượt hợp lệ; lượt Spa cuối cùng: đúng 1 lượt, số lượt không âm. Hai deadlock thật đã được tìm ra và sửa (nạp lại doanh thu giữa lúc thanh toán; đóng lượt cuối ngày giữa lúc check-out): chi tiết ở `GD2/report/GD2_phan_Ngoc_va_ket_qua_do.md` mục 7b.
- **SWITCH lưu trữ:** chuyển một tháng (khoảng 23.000 lượt) sang bảng lưu trữ trong vài chục mili-giây, số dòng và bảng tổng hợp không đổi, chuyển ngược đúng.

### 4.6 Đối chiếu với 5 vấn đề của đề

| Vấn đề | Giải pháp | Bằng chứng |
|---|---|---|
| VĐ1 Check-in giờ cao điểm | index cột bằng/khoảng, filtered index lượt mở, `sp_CheckIn` khóa dòng | KB01/KB02 dưới 1 ms; không trùng lượt khi 8 luồng quét cùng thẻ |
| VĐ2 Trùng lịch PT khi đồng thời | UPDLOCK + khóa khoảng + UNIQUE lọc, giao dịch trừ buổi | mục 4.4: 8 lịch trùng → 1 |
| VĐ3 Log lớn, báo cáo chậm | bảng tổng hợp, trigger, phân vùng + SWITCH | KB07/KB08 giảm mạnh; phân vùng chỉ giúp bảo trì |
| VĐ4 Điểm/hạng khi thanh toán | cộng dồn O(1) trong giao dịch, chỉ nâng hạng, đối soát | KB03 xuống dưới 1 ms; bất biến điểm đạt |
| VĐ5 Lịch sử công tác, hoa hồng | `LICH_SU_CONG_TAC` + `MaCNDay` theo từng buổi | KB09/KB10 đúng cả khi PT điều chuyển |

### 4.7 Hạn chế
- Số đo sơ bộ trên máy phát triển; chưa đo trên cấu hình nhiều filegroup (nơi phân vùng có thể giúp I/O), chưa đo với tải người dùng thật.
- Nguyên nhân KB07 chậm hơn sau phân vùng chưa xác định; plan chưa chụp từ SSMS (đã xuất file `.sqlplan`).
- Số "đang tập" (KB07) là ước tính cận trên. Dữ liệu sinh theo phân phối đơn giản.
- Thử đồng thời chạy trên một máy với 8–16 luồng, không phải tải thật.

## 5. Ứng dụng demo

Streamlit + pyodbc, **mọi thao tác gọi stored procedure** (hàm `call_proc` chỉ nhận tên `sp_*`). Chạy: `streamlit run GD2/app_vuanh/app_chung.py` (đặt `FITLIFE_SERVER`, `FITLIFE_DB`).

| Trang | Thủ tục | Kịch bản |
|---|---|---|
| Check-in/out | `sp_CheckIn`, `sp_CheckOut` | KB01, KB02 |
| Thanh toán | `sp_ThanhToanHoaDon` | KB03 |
| Tra cứu hội viên | `sp_TimHoiVien` | KB04 |
| Đặt lịch PT | `sp_DatLichPT` | KB05 |
| Lịch của PT | `sp_LichCuaPT` | KB06 |
| Hoàn thành / hủy buổi PT | `sp_HoanThanhBuoiPT`, `sp_HuyLichPT` | KB09 |
| Lấp đầy | `sp_BaoCaoLapDay` | KB07 |
| Doanh thu | `sp_DoanhThuThang` | KB08 |
| Hoa hồng PT | `sp_DoiSoatHoaHong`, `sp_KiemTraChiNhanhDay` | KB10 |

Mỗi trang hiển thị thời gian xử lý. Ảnh chụp các màn hình (chụp tự động bằng `report/chup_man_hinh.py` trên CSDL thử, ảnh nằm ở `GD2/report/screenshots/`):

| Kịch bản | Ảnh |
|---|---|
| KB01, KB02 | ![KB01-02](screenshots/KB01_02_checkin_checkout.png) |
| KB03 | ![KB03](screenshots/KB03_thanh_toan.png) |
| KB04 | ![KB04](screenshots/KB04_tra_cuu.png) |
| KB05 thành công | ![KB05 thành công](screenshots/KB05_dat_lich_thanh_cong.png) |
| KB05 bị chặn do trùng | ![KB05 trùng](screenshots/KB05_dat_lich_trung_bi_chan.png) |
| KB06 | ![KB06](screenshots/KB06_lich_cua_pt.png) |
| KB09 | ![KB09](screenshots/KB09_hoan_thanh_buoi.png) |
| KB07 | ![KB07](screenshots/KB07_lap_day.png) |
| KB08 | ![KB08](screenshots/KB08_doanh_thu.png) |
| KB10 | ![KB10](screenshots/KB10_hoa_hong.png) |

## 6. Đánh giá cá nhân và đánh giá nhóm

*(Mục này do từng thành viên tự viết: thông tin cá nhân, phần việc thực tế đã làm và đã hiểu, khó khăn, bài học, đánh giá đóng góp của các thành viên khác. Không thể điền thay.)*

## Phụ lục A. Chạy lại từ CSDL trống

```
sqlcmd -S . -E -Q "CREATE DATABASE FitLifeHub_Full"
sqlcmd -S . -E -d FitLifeHub_Full -I -f 65001 -i "01_schema (1).sql"
python GD2/datagen/02_seed_data_v2.py        # FITLIFE_DB, FITLIFE_SERVER, CHECKIN_TOTAL, FITLIFE_TODAY tùy chọn
bash GD2/sql/benchmarks/chay_do_ba_giai_doan.sh
```
`sqlcmd` cần `-I` (QUOTED_IDENTIFIER, cho index lọc và trigger) và `-f 65001` (file UTF-8). Kiểm thử: `sql/test/` (xem `GD2/README.md`).

## Phụ lục B. Đã biết và đã sửa trong lúc làm
- **Rà soát độc lập bằng ChatGPT (hai vòng, đọc trực tiếp mã trong workspace).** Vòng 1 nêu 10 điểm; đã sửa: hội viên có hai gói PT đặt đồng thời (khóa thêm dòng hội viên), thứ tự khóa đặt/hủy khác nhau (hủy nay khóa gói trước lịch), hoàn thành chỉ sau giờ kết thúc, không hủy buổi đã bắt đầu, diễn giải UNIQUE và số liệu trong báo cáo, giới hạn của kiểm thử đồng thời ở README, thêm hai kịch bản đồng thời E và F. Vòng 2 nêu thêm 3 điểm: **lỗi giờ kết thúc vắt qua nửa đêm** (kiểu TIME quay về 00:xx nên buổi 23:30 lọt qua kiểm tra giờ đóng cửa) đã sửa và có test T8b; hủy lịch khi không hoàn được buổi nay vẫn hủy nhưng báo rõ trong GhiChu (không chặn hủy vì dữ liệu bất thường); thủ tục thiết kế cho cách gọi autocommit của ứng dụng và đã ghi rõ trong mã. Kết luận cuối của ChatGPT là "PLAN" (chưa chốt DONE) tại thời điểm vòng 2, trước khi các sửa này được rà lại; chưa có vòng 3.
- **Sức chứa chi nhánh:** bản gốc đặt 130–200 người, trong khi khối lượng check-in sinh theo kế hoạch (3 triệu lượt, dồn vào giờ cao điểm và tăng dần theo số hội viên) đưa số người có mặt cao điểm các tháng gần đây lên khoảng 800–900, tức tỷ lệ lấp đầy trên 400%. Bộ sinh dữ liệu nhân sức chứa lên 5 lần (650–1.000) để tỷ lệ cao điểm nằm quanh 80–100%; đây là điều chỉnh của dữ liệu tổng hợp, không ảnh hưởng đến thủ tục hay số đo.
- Script sinh dữ liệu ban đầu dừng ở `LICH_HEN_PT` do `UNIQUE (MaLichHenCu)` chỉ cho một NULL; lịch PT trùng (PT, ngày, giờ), không có hóa đơn chờ, điểm và chi tiêu ngẫu nhiên không khớp hóa đơn, `SoBuoiPTConLai` ngẫu nhiên (chỉ 921/12.285 gói khớp lịch), lượt check-in dồn vào tháng cuối: đã sửa trong `02_seed_data_v2.py`.
- Bản nạp doanh thu cũ gây 188/240 thanh toán bị deadlock khi chạy song song; tác vụ đóng lượt cuối ngày gây deadlock với check-out: đã sửa (mục 4.5).
- Bản `03_partition.sql` của Ngọc ngày 28/11 có 4 trigger làm KB01 chậm khoảng 50 lần, KB03 khoảng 1.500 lần và deadlock; nhận xét ở `GD2/report/GD2_phan_Ngoc_va_ket_qua_do.md` mục 8, không dùng cả file.
