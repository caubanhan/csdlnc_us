# FitLife Hub – Giai đoạn 2 (cả 10 kịch bản KB01–KB10)

**Báo cáo GĐ2 đầy đủ:** `report/Bao_cao_GD2_FitLife_Hub.md` (dựng từ số đo thật bằng `report/xay_bao_cao_gd2.py` + `report/mau_bao_cao_gd2.md`; ảnh màn hình ở `report/screenshots/`).
Chi tiết phần dữ liệu lớn, phân vùng, KB07/KB08/KB10: `report/GD2_phan_Ngoc_va_ket_qua_do.md` (dữ liệu, định nghĩa, giải pháp, số đo, hạn chế, phản hồi bản của Ngọc ở mục 8).
Báo cáo riêng KB01–KB04: `report/Vu_Anh_GD2_dac_ta_ma_tran_phan_tich.md`. Tin nhắn gửi Ngọc: `report/Tin_nhan_gui_Ngoc.md`.

## Thứ tự chạy từ CSDL trống (dùng `sqlcmd -I -f 65001`)
| Bước | File | Ghi chú |
|---|---|---|
| 1 | `../01_schema (1).sql` | schema (đã gồm bản vá `UQ_LICH_HEN_THAYTHE`); với `01_schema.sql` cũ thì thêm `sql/01a_schema_fix.sql` |
| 2 | `datagen/02_seed_data_v2.py` | 3 triệu check-in; biến môi trường `FITLIFE_DB`, `FITLIFE_SERVER`, `CHECKIN_TOTAL`, `FITLIFE_TODAY` |
| 3 | `sql/benchmarks/chay_do_ba_giai_doan.sh` | cài 02/06 (bản trước) → đo → 03 phân vùng → đo → 04/05/07/08 → đo; kết quả `ket_qua_full.json` |
| 4 | `sql/09_luu_tru_switch.sql` | lưu trữ tháng cũ bằng SWITCH (script ở bước 3 đã chạy sẵn) |
| (chỉ với CSDL nạp bằng bản seed cũ) | `sql/10a_sua_so_buoi_pt.sql` | đưa `SoBuoiPTConLai` về khớp lịch hẹn; bản `02_seed_data_v2.py` mới đã tự làm |

Bản "sau" gồm: `04_indexes_vd1_vd4.sql`, `05_procs_vd1_vd4.sql` (KB01–KB04), `03_partition.sql`, `07_indexes_kb07_kb08_kb10.sql`, `08_procs_kb07_kb08_kb10.sql` (KB07, KB08, KB10), `11_indexes_kb05_kb06_kb09.sql`, `12_procs_kb05_kb06_kb09.sql` (KB05, KB06, KB09), `09_luu_tru_switch.sql`.
Bản "trước": `02_procs_baseline_vd1_vd4.sql`, `06_baseline_kb07_kb08_kb10.sql`, `10_baseline_kb05_kb06_kb09.sql`.

## Kiểm thử (`sql/test/`)
- `test_doc_lap_kb07_kb08.sql` (đáp án tính tay, 10 phép), `test_trigger_doanh_thu.sql`, `verify_kb07_kb08_kb10.sql` (trước = sau), `check_data_invariants.sql` (9 bất biến, kỳ vọng 0), `check_data_realism.sql`, `test_switch_luu_tru.sql` (7 phép).
- `test_kb05_kb06_kb09.py` (15 phép chức năng cho KB05/KB06/KB09, chạy trong một giao dịch rồi ROLLBACK).
- `smoke_test.sql` + `seed_smoke.sql`: kiểm chức năng KB01–KB04 trên CSDL nhỏ riêng (ghi dữ liệu thật).
- Đồng thời (ghi dữ liệu thật, chạy trên snapshot hoặc bản sao): `sql/benchmarks/test_dong_thoi.py` (thanh toán, nạp doanh thu), `test_dong_thoi_checkin.py` (check-in/out, đóng lượt, Spa), `test_dong_thoi_lich_pt.py` (VĐ2: đặt lịch PT, hoàn thành buổi; `--phase base|new`).
- Execution plan: `sql/benchmarks/xuat_plan.py` → `sql/benchmarks/plans/*.sqlplan`.

## Ứng dụng
`app_vuanh/app_chung.py` (Streamlit, chín trang, chỉ gọi thủ tục; chụp ảnh tự động bằng `report/chup_man_hinh.py`): `streamlit run app_vuanh/app_chung.py`; chuỗi kết nối qua `FITLIFE_SERVER`, `FITLIFE_DB`.

## Lưu ý
- Giới hạn của các bài thử đồng thời: chạy trên một máy với 8–16 luồng; việc không thấy deadlock trong vài lần chạy **không phải bảo đảm** không deadlock. Đã kiểm: thanh toán cùng/khác hóa đơn, nạp doanh thu, check-in/out/đóng lượt, đặt lịch PT (cùng PT, cùng gói, một hội viên hai gói), đặt/hủy cùng gói, hoàn thành trùng. Chưa kiểm: tải thật nhiều chi nhánh, `sp_NapTongHopCheckin` riêng lẻ. Chi tiết ở báo cáo mục 4.4 và 4.5.
Các test đồng thời và SWITCH **ghi dữ liệu thật**: chạy trên snapshot/bản sao, không chạy trên CSDL dùng chung.
