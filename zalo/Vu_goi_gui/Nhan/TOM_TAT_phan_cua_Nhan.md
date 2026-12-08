# Tóm tắt phần của Nhân – GĐ2 FitLife Hub

> Gửi Nhân. Gói này gồm các file thuộc **cụm VĐ2 (chống trùng lịch PT khi đặt đồng thời)**, kịch bản **KB05, KB06, KB09**, cùng hai vai trò chung của Nhân: **khung ứng dụng Streamlit** và **ghép báo cáo cuối**. Phần này do Vũ Anh hoàn thiện cùng trợ lý AI để không chậm tiến độ; Nhân cần **đọc, chạy lại và hiểu** để coi đây là phần của mình, và sửa báo cáo cho đúng thực tế đóng góp. Chỗ nào Nhân không đồng ý hoặc thấy sai thì báo lại.

## 1. Nhân phụ trách gì

| Hạng mục | Nội dung |
|---|---|
| KB05 | Đặt lịch PT khi hai hội viên bấm cùng lúc: không được trùng giờ của PT, không bán quá số buổi của gói |
| KB06 | Xem lịch của một PT theo ngày/tuần |
| KB09 | Hoàn thành buổi PT, chốt hoa hồng theo **chi nhánh PT công tác vào ngày tập** |
| Khung app | Streamlit nhiều trang, mọi thao tác gọi stored procedure |
| Báo cáo | Ghép báo cáo GĐ2 cuối |

## 2. Danh sách file (thư mục `phan_cua_ban/GD2/` giữ nguyên cấu trúc `GD2/`)

| File | Làm gì |
|---|---|
| `sql/10_baseline_kb05_kb06_kb09.sql` | Bản **ngây thơ** (để đo "trước" và chứng minh lỗi): `IF EXISTS` rồi `INSERT`, không giao dịch, trừ buổi không điều kiện |
| `sql/11_indexes_kb05_kb06_kb09.sql` | **Một** index `UX_LICH_HEN_PT_MaPT_NgayTap_Gio` (UNIQUE lọc `WHERE TrangThaiLich <> N'Hủy'`, INCLUDE các cột hiển thị) dùng cho cả KB05 (chống trùng) và KB06 (xem lịch); `SEQUENCE` mã lịch |
| `sql/12_procs_kb05_kb06_kb09.sql` | `sp_DatLichPT`, `sp_LichCuaPT`, `sp_HoanThanhBuoiPT`, `sp_HuyLichPT` (bản tối ưu) |
| `sql/10a_sua_so_buoi_pt.sql` | Sửa `SoBuoiPTConLai` cho khớp lịch (bản seed cũ để ngẫu nhiên) |
| `sql/test/test_kb05_kb06_kb09.py` | 17 phép kiểm thử chức năng, chạy trong một giao dịch rồi ROLLBACK |
| `sql/benchmarks/test_dong_thoi_lich_pt.py` | Thử đồng thời: `--phase base` chứng minh lỗi, `--phase new` chứng minh đã chặn |
| `app_vuanh/pages_nhan.py` | Ba trang: đặt lịch, lịch của PT, hoàn thành/hủy |
| `app_vuanh/app_chung.py`, `db.py` | Khung app chung (9 trang) và hàm `call_proc` |
| `report/Bao_cao_GD2_FitLife_Hub.md` | **Báo cáo GĐ2 đầy đủ**; dựng bằng `report/xay_bao_cao_gd2.py` từ `mau_bao_cao_gd2.md` và các file số đo |
| `report/chup_man_hinh.py`, `report/screenshots/` | Chụp ảnh app tự động bằng Playwright (Edge) |

`dung_chung_de_chay/` là các file của người khác cần để chạy; **gộp cả hai thư mục vào cùng một thư mục `GD2/`**.

## 3. Cách chạy

Trên CSDL đã dựng (xem `README.md`): 
```
python GD2/sql/test/test_kb05_kb06_kb09.py --db FitLifeHub_Full                  # 17 phép, kỳ vọng OK hết
streamlit run GD2/app_vuanh/app_chung.py                                          # đặt FITLIFE_DB nếu CSDL không tên FitLifeHub
python GD2/sql/benchmarks/test_dong_thoi_lich_pt.py --phase base                  # GHI dữ liệu: chạy trên SNAPSHOT/bản sao rồi khôi phục
python GD2/sql/benchmarks/test_dong_thoi_lich_pt.py --phase new
python GD2/report/xay_bao_cao_gd2.py                                              # dựng lại báo cáo từ số đo
```
Bài thử đồng thời có `--phase base` còn **gỡ index UNIQUE** để cho thấy lỗi, nên bắt buộc dùng snapshot (`CREATE DATABASE ... AS SNAPSHOT OF ...`, rồi `RESTORE ... FROM DATABASE_SNAPSHOT`); snapshot không tạo được trên ổ exFAT, đặt file `.ss` ở ổ NTFS.

## 4. Kết quả chính

**Lỗi trùng lịch tái hiện được (bản chưa chống, `--phase base`):**
- 8 hội viên cùng đặt **một PT một giờ**: 8/8 đều "thành công", trong bảng có **8 lịch trùng**.
- Một gói chỉ còn 1 buổi, 8 luồng đặt 8 giờ khác nhau: tạo ra **8 lịch** (7 lệnh trừ buổi bị CHECK từ chối nhưng lịch đã ghi).

**Sau khi chống trùng (`--phase new`):**

| Kịch bản | Kết quả |
|---|---|
| A. 8 hội viên cùng đặt một PT một giờ | 1 thành công, 7 bị chặn; 1 lịch trong bảng |
| B. Gói còn 1 buổi, 8 luồng | 1 lịch, 7 bị chặn |
| C. 6 luồng cùng "hoàn thành" một buổi | 1 thành công, 5 bị chặn |
| D. 16 luồng x 40 thao tác đặt/hủy ngẫu nhiên | 180 đặt, 124 hủy, 0 lỗi SQL lọt ra; bất biến cuối đạt |
| E. Một hội viên hai gói PT, hai PT khác nhau cùng giờ | đúng 1 thành công mỗi vòng (8/8 vòng) |
| F. Một gói: 4 luồng đặt + 4 luồng hủy | 28 đặt, 25 hủy, 0 lỗi SQL; số buổi khớp lịch |

**Số đo (ms / logical reads, trung vị 7 lần, máy phát triển, một người dùng):**

| Phép đo | Trước | Chỉ phân vùng | Sau |
|---|---|---|---|
| KB05 đặt lịch PT | 6,86 ms / 1.561 | 6,27 ms / 1.561 | 0,20 ms / 42 |
| KB06 lịch của 1 PT, 2 tháng | 31,0 ms / 4.637 | 31,3 ms / 4.637 | 2,10 ms / 3.436 |
| KB06 lịch của 1 PT, 1 tuần | 24,4 ms / 4.401 | 23,6 ms / 4.401 | 0,43 ms / 515 |
| KB09 hoàn thành buổi PT | 0,40 ms / 18 | 0,39 ms / 18 | 0,30 ms / 37 |

**Ở KB05 thứ cần so là tính đúng, không phải tốc độ.** KB09 gần như không đổi về tốc độ (`LICH_SU_CONG_TAC` chỉ vài trăm dòng và đã có PK `(MaNV, TuNgay)`); điểm khác là **đúng chi nhánh tại ngày tập** (kiểm thử T10: PT đã điều chuyển, bản "trước" gán sai chi nhánh hiện tại).

## 5. Quyết định thiết kế (và lý do)

1. **Ba lớp chặn trùng khi đặt lịch**: (1) khóa dòng gói (UPDLOCK) rồi dòng hội viên (thứ tự gói → hội viên, để hai gói PT của cùng một hội viên cũng xếp hàng); (2) kiểm tra chồng khoảng giờ của PT và của hội viên dưới khóa khoảng `(UPDLOCK, HOLDLOCK)`; (3) index UNIQUE `(MaPT, NgayTap, GioBatDau)` là **lớp cuối trong CSDL** (lỗi 2601/2627 được bắt và trả "Trùng lịch"). **UNIQUE chỉ chặn hai buổi cùng giờ bắt đầu**; chặn hai khoảng chồng nhau (10:00–11:00 và 10:30–11:30) dựa vào bước (2).
2. **Vì sao `IF EXISTS` trong code Python là không đủ**: hai phiên cùng kiểm tra "còn trống", cùng thấy trống, rồi cùng ghi (race condition). Chỉ ràng buộc trong CSDL và khóa mới chặn được.
3. **Thứ tự khóa thống nhất** (gói → hội viên/lịch) ở `sp_DatLichPT` và `sp_HuyLichPT` để không deadlock với nhau; deadlock (1205) được thủ tục tự thử lại tối đa 3 lần khi tự mở giao dịch.
4. **Một index cho KB05 và KB06** thay vì hai: cột khóa `(MaPT, NgayTap, ...)` đứng đầu phục vụ seek lịch của PT; INCLUDE đủ cột hiển thị (covering); điều kiện lọc `<> N'Hủy'` lặp lại đúng ở truy vấn thì optimizer mới dùng index lọc.
5. **Luật nghiệp vụ trong `sp_DatLichPT`**: gói PT 1-1 đang "Hiệu lực", ngày tập trong hạn gói, còn buổi; PT có công tác ngày đó (`LICH_SU_CONG_TAC`), `MaCNDay` lấy từ đó; trong giờ mở cửa (kể cả buổi vắt qua nửa đêm bị chặn); không đặt quá khứ; không trùng giờ của PT và của hội viên.
6. **Hoàn thành buổi**: chỉ sau giờ kết thúc; chi nhánh dạy theo lịch sử công tác tại ngày tập; hoa hồng = tỷ lệ của PT x giá một buổi của gói. **Hủy lịch**: chỉ buổi "Đã đặt" chưa bắt đầu, hoàn lại một buổi (không vượt tổng buổi).

## 6. Hạn chế (nên ghi thẳng)

- Việc không thấy deadlock trong vài lần chạy trên một máy với 8–16 luồng **không phải bảo đảm** không bao giờ deadlock; đã thống nhất thứ tự khóa và có kịch bản F kiểm đặt/hủy cùng gói.
- Thủ tục thiết kế cho cách gọi autocommit của ứng dụng; khi người gọi tự mở giao dịch ngoài, một lỗi SQL làm hỏng cả giao dịch ngoài và người gọi phải ROLLBACK.
- Hủy lịch khi gói đã đủ tổng buổi (dữ liệu bất thường) vẫn hủy và báo trong `GhiChu`.
- Số đo sơ bộ, máy phát triển, một người dùng.
- Ảnh app chụp trên CSDL thử; ảnh KB06 chụp khi biểu đồ chưa kịp hiện (bảng dữ liệu có).

## 7. Rà soát độc lập bằng ChatGPT (hai vòng)

Vòng 1 nêu 10 điểm; đã sửa: hội viên có hai gói PT, thứ tự khóa đặt/hủy, hoàn thành chỉ sau giờ kết thúc, không hủy buổi đã bắt đầu, diễn giải UNIQUE, số liệu báo cáo, giới hạn kiểm thử đồng thời. Vòng 2 nêu thêm 3 điểm: **lỗi giờ vắt qua nửa đêm** (kiểu `TIME` quay về 00:xx nên 23:30 lọt qua kiểm tra giờ đóng cửa) đã sửa; hủy khi không hoàn được buổi vẫn hủy nhưng báo trong `GhiChu`; ghi rõ kiểu gọi autocommit. Kết luận cuối của ChatGPT là "PLAN" tại vòng 2; các sửa cuối chưa được rà lại.

## 8. Câu hỏi có thể bị hỏi

- *Vì sao cần UNIQUE nếu đã kiểm tra trong thủ tục?* Kiểm tra là lớp chính; UNIQUE là lớp cuối trong CSDL, kể cả khi có ai ghi trực tiếp vào bảng hoặc thủ tục có lỗi.
- *UNIQUE có chặn lịch chồng giờ không?* Không, chỉ chặn cùng giờ bắt đầu; chồng khoảng được chặn bằng kiểm tra có khóa (mục 5).
- *Vì sao khóa cả hội viên?* Một hội viên có hai gói PT có thể đặt hai PT khác nhau cùng giờ; khóa gói không đủ vì hai gói là hai dòng khác nhau.
- *KB06 nhanh hơn bao nhiêu và vì sao?* Xem bảng số đo: seek theo `(MaPT, NgayTap)` thay vì quét bảng 105.000 lịch; covering nên không phải quay lại bảng cho các cột lịch (vẫn tra `DANG_KY_GOI` và `HOI_VIEN` theo khóa chính cho tên hội viên).
- *KB09 sao không nhanh hơn?* Vì ngay bản "trước" cũng chỉ đọc vài trang (bảng nhỏ, đã có PK); mục tiêu của KB09 là đúng đắn (chi nhánh tại ngày tập).
- *Deadlock xử lý thế nào?* Thứ tự khóa thống nhất; nếu vẫn bị chọn làm nạn nhân (1205) thì tự thử lại tối đa 3 lần.

## 9. Nhân cần làm

1. Đọc `sql/12_procs_kb05_kb06_kb09.sql` (có chú thích đầu file), mục 3.3 (KB05, KB06, KB09) và 4.4 của `report/Bao_cao_GD2_FitLife_Hub.md`.
2. Chạy `test_kb05_kb06_kb09.py` và xem demo trên app (trang KB05 đặt hai lần liên tiếp để thấy bị chặn).
3. Với vai trò ghép báo cáo: đọc toàn bộ báo cáo cuối, **sửa mục 1** (phân công, mức độ hoàn thành) cho đúng thực tế, chèn ảnh board GitHub (T1–T5), phần **đánh giá cá nhân và nhóm** (mục 6) để từng người tự viết.
4. Đẩy các file lên repo nhóm (không đẩy file `.json` lớn hay `__pycache__`).
5. Quay video demo dự phòng (chạy `streamlit run GD2/app_vuanh/app_chung.py`, đi qua 9 trang).
