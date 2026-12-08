#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
FitLife Hub - Giai đoạn 2 (CSDLNC)
File: 02_seed_data.py
Mục đích: Sinh dữ liệu lớn chuẩn thứ tự khóa ngoại và ràng buộc CHECK của 01_schema.sql
Quy mô mặc định:
  - 12 chi nhánh, 4 dịch vụ tiện ích (TenDV trùng chữ với LoaiDichVu: Gym, Yoga, PT 1-1, Spa)
  - 80,000 hội viên (HOI_VIEN)
  - 110,000 đăng ký gói (DANG_KY_GOI)
  - 220,000 hóa đơn (HOA_DON) + chi tiết gói/sản phẩm + thanh toán + lịch sử điểm
  - ~3,000,000 dòng NHAT_KY_CHECKIN (tùy chỉnh 2,000,000 - 6,000,000 qua biến CHECKIN_TOTAL)
      * 60% dồn vào khung giờ cao điểm 17:00 - 20:00
      * ~3,500 lượt đang mở (ThoiGianRa IS NULL) trong ngày hôm nay (2026-11-27)
  - ~120,000 lịch hẹn PT (LICH_HEN_PT) khớp lịch sử điều chuyển công tác (LICH_SU_CONG_TAC)
"""

import os
import random
from datetime import datetime, date, time, timedelta
import numpy as np
import pyodbc
from dotenv import load_dotenv

# ============================================================================
# 1. CẤU HÌNH KẾT NỐI & QUY MÔ DỮ LIỆU
# ============================================================================
load_dotenv()

def _default_conn_str() -> str:
    """Chuỗi kết nối mặc định: máy hiện tại, xác thực Windows, driver ODBC mới nhất có trên máy.
    Đặt biến DB_CONN_STR (hoặc file .env) để dùng máy chủ khác."""
    drivers = [d for d in pyodbc.drivers() if "SQL Server" in d]
    driver = next((d for d in ("ODBC Driver 18 for SQL Server", "ODBC Driver 17 for SQL Server") if d in drivers),
                  drivers[-1] if drivers else "SQL Server")
    return (f"DRIVER={{{driver}}};SERVER={os.getenv('FITLIFE_SERVER', 'localhost')};"
            f"DATABASE={os.getenv('FITLIFE_DB', 'FitLifeHub')};Trusted_Connection=yes;TrustServerCertificate=yes;")


CONN_STR = os.getenv("DB_CONN_STR") or _default_conn_str()

SEED = 2026
rng = np.random.default_rng(SEED)
random.seed(SEED)

# "Hôm nay" lấy theo đồng hồ máy (đặt FITLIFE_TODAY=YYYY-MM-DD để cố định). Dữ liệu lịch sử kết thúc ở LAST_DAY
# (hôm qua) để không có lượt/hóa đơn nằm ở tương lai; chỉ các lượt "đang mở" nằm trong hôm nay.
TODAY = date.fromisoformat(os.getenv("FITLIFE_TODAY", date.today().isoformat()))
LAST_DAY = TODAY - timedelta(days=1)
START_DATE = date(2025, 1, 1)
TOTAL_DAYS = (TODAY - START_DATE).days + 1
ACTIVE_SHARE = 0.68            # tỉ lệ hội viên có gói Gym/Yoga còn hạn hôm nay (cộng thêm phần ngẫu nhiên)
N_PENDING = 600                # số hóa đơn "Chờ thanh toán" (mỗi hóa đơn kèm một đăng ký gói "Chờ thanh toán")

N_BRANCHES = 12
N_MEMBERS = 80_000
N_PKG_REGS = 110_000
N_INVOICES = 220_000          # gồm 110k hóa đơn có gói (Gói/Hỗn hợp) + 110k hóa đơn chỉ sản phẩm
N_PT_APPTS = 120_000
CHECKIN_TOTAL = int(os.getenv("CHECKIN_TOTAL", "3000000"))   # 2_000_000 .. 6_000_000
OPEN_TODAY_TARGET = 3_500     # Vài nghìn lượt đang mở (ThoiGianRa IS NULL) hôm nay
BATCH_SIZE = 20_000

HO = ["Nguyễn", "Trần", "Lê", "Phạm", "Hoàng", "Huỳnh", "Phan", "Vũ", "Võ", "Đặng", "Bùi", "Đỗ", "Hồ", "Ngô", "Dương", "Lý"]
DEM = ["Văn", "Thị", "Minh", "Hoàng", "Thanh", "Ngọc", "Quốc", "Gia", "Anh", "Hữu", "Đức", "Bảo", "Phương", "Thùy", "Xuân", "Nhật"]
TEN = ["An", "Bình", "Châu", "Dũng", "Dương", "Giang", "Hà", "Hải", "Hạnh", "Hiếu", "Hoa", "Hùng", "Huy", "Khánh", "Khoa", "Lan",
       "Linh", "Long", "Mai", "Minh", "My", "Nam", "Nga", "Ngân", "Ngọc", "Nhung", "Phong", "Phúc", "Phương", "Quân", "Quỳnh", "Sơn",
       "Tâm", "Thảo", "Thắng", "Thành", "Thu", "Thủy", "Trang", "Trinh", "Trung", "Tú", "Tuấn", "Tùng", "Uyên", "Vân", "Việt", "Vy"]


def exec_batches(cursor, sql, rows, batch_size=BATCH_SIZE, label=""):
    total = len(rows)
    if total == 0:
        return
    cursor.fast_executemany = True
    for start in range(0, total, batch_size):
        chunk = rows[start:start + batch_size]
        cursor.executemany(sql, chunk)
    if label:
        print(f"  [OK] {label}: {total:,} dòng")


def main():
    print("=== BẮT ĐẦU SINH DỮ LIỆU FITLIFE HUB (bản v2) ===")
    conn = pyodbc.connect(CONN_STR, autocommit=False)
    cur = conn.cursor()
    if cur.execute("SELECT COUNT(*) FROM CHI_NHANH").fetchval():
        raise SystemExit("CSDL đã có dữ liệu. Tạo CSDL trống, chạy 01_schema.sql + sql/01a_schema_fix.sql rồi chạy lại.")

    try:
        # --------------------------------------------------------------------
        # BƯỚC 1: DANH MỤC CƠ SỞ (CHI_NHANH, DICH_VU_TIEN_ICH, CN_DICH_VU, HANG_HOI_VIEN)
        # --------------------------------------------------------------------
        print("1. Chèn danh mục cơ sở...")
        branches = [
            ("CN01", "FitLife Hub Quận 1 - Nguyễn Huệ", "115 Nguyễn Huệ, Q.1, TP.HCM", "02838220001", time(5, 30), time(22, 30), 180, "Đang hoạt động"),
            ("CN02", "FitLife Hub Quận 3 - Võ Văn Tần", "210 Võ Văn Tần, Q.3, TP.HCM", "02838220002", time(5, 30), time(22, 30), 150, "Đang hoạt động"),
            ("CN03", "FitLife Hub Quận 5 - Nguyễn Văn Cừ", "227 Nguyễn Văn Cừ, Q.5, TP.HCM", "02838220003", time(6, 0), time(22, 0), 160, "Đang hoạt động"),
            ("CN04", "FitLife Hub Quận 7 - Phú Mỹ Hưng", "88 Nguyễn Đức Cảnh, Q.7, TP.HCM", "02838220004", time(5, 30), time(22, 30), 200, "Đang hoạt động"),
            ("CN05", "FitLife Hub Quận 10 - Sư Vạn Hạnh", "450 Sư Vạn Hạnh, Q.10, TP.HCM", "02838220005", time(6, 0), time(22, 0), 170, "Đang hoạt động"),
            ("CN06", "FitLife Hub Quận 12 - Nguyễn Ảnh Thủ", "120 Nguyễn Ảnh Thủ, Q.12, TP.HCM", "02838220006", time(6, 0), time(22, 0), 130, "Đang hoạt động"),
            ("CN07", "FitLife Hub Bình Thạnh - Điện Biên Phủ", "312 Điện Biên Phủ, Bình Thạnh, TP.HCM", "02838220007", time(5, 30), time(22, 30), 175, "Đang hoạt động"),
            ("CN08", "FitLife Hub Phú Nhuận - Phan Xích Long", "168 Phan Xích Long, Phú Nhuận, TP.HCM", "02838220008", time(5, 30), time(22, 30), 155, "Đang hoạt động"),
            ("CN09", "FitLife Hub Tân Bình - Cộng Hòa", "364 Cộng Hòa, Tân Bình, TP.HCM", "02838220009", time(6, 0), time(22, 0), 165, "Đang hoạt động"),
            ("CN10", "FitLife Hub Gò Vấp - Quang Trung", "512 Quang Trung, Gò Vấp, TP.HCM", "02838220010", time(6, 0), time(22, 0), 150, "Đang hoạt động"),
            ("CN11", "FitLife Hub Thủ Đức - Võ Văn Ngân", "190 Võ Văn Ngân, TP. Thủ Đức, TP.HCM", "02838220011", time(6, 0), time(22, 0), 160, "Đang hoạt động"),
            ("CN12", "FitLife Hub Tân Phú - Lũy Bán Bích", "620 Lũy Bán Bích, Tân Phú, TP.HCM", "02838220012", time(6, 0), time(22, 0), 140, "Đang hoạt động"),
        ]
        # Khối lượng check-in sinh theo kế hoạch (3 triệu lượt, tập trung giờ cao điểm) lớn hơn nhiều sức chứa 130-200 của bản gốc:
        # tỷ lệ lấp đầy các tháng gần đây vượt 400%. Nhân hệ số để tỷ lệ cao điểm nằm quanh 80-100% (dữ liệu tổng hợp, chỉ để minh họa).
        SUC_CHUA_HE_SO = 5
        branches = [b[:6] + (b[6] * SUC_CHUA_HE_SO,) + b[7:] for b in branches]
        branch_ids = [b[0] for b in branches]
        branch_cap = {b[0]: b[6] for b in branches}
        exec_batches(
            cur,
            "INSERT INTO CHI_NHANH (MaCN, TenCN, DiaChi, SDT, GioMoCua, GioDongCua, SucChua, TrangThaiHoatDong) VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
            branches,
            label="CHI_NHANH"
        )

        # TenDV BẮT BUỘC trùng chữ với LoaiDichVu ('Gym', 'Yoga', 'PT 1-1', 'Spa')
        services = [
            ("DV01", "Gym", "Khu tập tạ, cardio và máy tập thể hình tiêu chuẩn"),
            ("DV02", "Yoga", "Phòng tập Yoga & GroupX theo lịch lớp"),
            ("DV03", "PT 1-1", "Huấn luyện cá nhân 1 kèm 1 theo giáo án riêng"),
            ("DV04", "Spa", "Khu xông hơi, thư giãn và phục hồi sau tập"),
        ]
        exec_batches(
            cur,
            "INSERT INTO DICH_VU_TIEN_ICH (MaDV, TenDV, MoTa) VALUES (?, ?, ?)",
            services,
            label="DICH_VU_TIEN_ICH"
        )

        cn_dv = []
        for idx, b_id in enumerate(branch_ids):
            cn_dv.extend([(b_id, "DV01"), (b_id, "DV02"), (b_id, "DV03")])
            if idx < 8:  # 8 chi nhánh lớn có thêm Spa
                cn_dv.append((b_id, "DV04"))
        exec_batches(
            cur,
            "INSERT INTO CN_DICH_VU (MaCN, MaDV) VALUES (?, ?)",
            cn_dv,
            label="CN_DICH_VU"
        )

        tiers = [
            ("SILVER", "Silver", 0.00),
            ("GOLD", "Gold", 15_000_000.00),
            ("PLATINUM", "Platinum", 40_000_000.00),
        ]
        exec_batches(
            cur,
            "INSERT INTO HANG_HOI_VIEN (MaHang, TenHang, MucChiTieuToiThieu) VALUES (?, ?, ?)",
            tiers,
            label="HANG_HOI_VIEN"
        )
        conn.commit()

        # --------------------------------------------------------------------
        # BƯỚC 2: GÓI DỊCH VỤ, SẢN PHẨM & TỒN KHO CHI NHÁNH
        # --------------------------------------------------------------------
        print("2. Chèn gói dịch vụ, sản phẩm & tồn kho...")
        packages = [
            ("GOI01", "Gym Cơ Bản 1 Tháng", "Gym", 1, 30, None, None, 650_000.00),
            ("GOI02", "Gym Tiêu Chuẩn 3 Tháng", "Gym", 2, 90, None, None, 1_750_000.00),
            ("GOI03", "Gym Toàn Hệ Thống 12 Tháng", "Gym", 3, 365, None, None, 5_900_000.00),
            ("GOI04", "Yoga Linh Hoạt 1 Tháng", "Yoga", 1, 30, None, None, 850_000.00),
            ("GOI05", "Yoga Chuyên Sâu 6 Tháng", "Yoga", 2, 180, None, None, 4_200_000.00),
            ("GOI06", "PT 1-1 Khởi Động 12 Buổi", "PT 1-1", 1, 60, 12, None, 4_800_000.00),
            ("GOI07", "PT 1-1 Tăng Cơ 24 Buổi", "PT 1-1", 2, 120, 24, None, 8_880_000.00),
            ("GOI08", "PT 1-1 Chuyển Đổi 36 Buổi", "PT 1-1", 3, 180, 36, None, 12_240_000.00),
            ("GOI09", "Spa Phục Hồi 5 Lượt", "Spa", 1, 60, None, 5, 1_250_000.00),
            ("GOI10", "Spa Cao Cấp 15 Lượt", "Spa", 2, 150, None, 15, 3_300_000.00),
        ]
        pkg_map = {p[0]: p for p in packages}
        exec_batches(
            cur,
            "INSERT INTO GOI_DICH_VU (MaGoi, TenGoi, LoaiDichVu, CapDo, ThoiHanNgay, TongBuoiPT, TongSoLuotSpa, DonGiaNiemYet) VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
            packages,
            label="GOI_DICH_VU"
        )

        products = [
            ("SP01", "Nước suối tinh khiết 500ml", "Đồ uống", "Chai", 12_000.00),
            ("SP02", "Nước điện giải thể thao", "Đồ uống", "Chai", 22_000.00),
            ("SP03", "Whey Protein Isolate (1 lần dùng)", "Dinh dưỡng", "Gói", 45_000.00),
            ("SP04", "Thanh năng lượng Protein Bar", "Dinh dưỡng", "Thanh", 38_000.00),
            ("SP05", "BCAA Phục hồi cơ", "Dinh dưỡng", "Gói", 35_000.00),
            ("SP06", "Khăn tập thể thao Microfiber", "Phụ kiện", "Cái", 95_000.00),
            ("SP07", "Bình lắc Shaker FitLife 700ml", "Phụ kiện", "Cái", 140_000.00),
            ("SP08", "Găng tay tập Gym chống trượt", "Phụ kiện", "Đôi", 190_000.00),
            ("SP09", "Dây kéo lưng Lifting Straps", "Phụ kiện", "Đôi", 160_000.00),
            ("SP10", "Thảm tập Yoga TPE 6mm", "Phụ kiện", "Tấm", 320_000.00),
            ("SP11", "Áo thun tập luyện FitLife DryFit", "Trang phục", "Cái", 250_000.00),
            ("SP12", "Vé gửi khăn & tủ đồ ngày", "Tiện ích", "Lượt", 25_000.00),
        ]
        prod_map = {p[0]: p for p in products}
        exec_batches(
            cur,
            "INSERT INTO SAN_PHAM (MaSP, TenSP, NhomHang, DonViTinh, GiaBanNiemYet) VALUES (?, ?, ?, ?, ?)",
            products,
            label="SAN_PHAM"
        )

        ton_kho_rows = []
        for b_id in branch_ids:
            for p in products:
                ton_kho_rows.append((b_id, p[0], random.randint(150, 600), 30))
        exec_batches(
            cur,
            "INSERT INTO TON_KHO_CN (MaCN, MaSP, SoLuongTon, NguongCanhBaoNhap) VALUES (?, ?, ?, ?)",
            ton_kho_rows,
            label="TON_KHO_CN"
        )
        conn.commit()

        # --------------------------------------------------------------------
        # BƯỚC 3: NHÂN SỰ, CHUYÊN HÓA, LỊCH SỬ CÔNG TÁC (VĐ5) & THIẾT BỊ CỬA
        # --------------------------------------------------------------------
        print("3. Chèn nhân sự, PT, lịch sử điều chuyển & thiết bị cửa...")
        # 120 PT (NV0001..NV0120) + 48 NV vận hành (NV0121..NV0168)
        n_pts = 120
        n_ops = 48
        staff_rows = []
        pt_rows = []
        op_rows = []
        lsct_rows = []
        pt_history_map = {}  # MaPT -> list of (TuNgay, DenNgay, MaCN)

        specs = ["Tăng cơ & Sức mạnh", "Giảm mỡ & Cardio", "Phục hồi chức năng", "CrossFit & Thể lực", "Bodyweight & Core"]
        op_roles = ["Quản lý chi nhánh", "Lễ tân", "Nhân viên bán hàng"]

        for i in range(1, n_pts + n_ops + 1):
            ma_nv = f"NV{i:04d}"
            ho_ten = f"{random.choice(HO)} {random.choice(DEM)} {random.choice(TEN)}"
            sdt = f"091{i:07d}"
            ngay_vao = date(2024, 6, 1) + timedelta(days=random.randint(0, 180))
            luong = 9_500_000.00 if i <= n_pts else 8_500_000.00
            staff_rows.append((ma_nv, ho_ten, sdt, ngay_vao, luong, "Đang làm", None))

            if i <= n_pts:
                rate = round(random.choice([0.20, 0.25, 0.30, 0.35]), 4)
                pt_rows.append((ma_nv, random.choice(specs), f"CC-PT-{i:04d}", rate))

                # Lịch sử công tác: ~45% PT có 1-2 lần điều chuyển chi nhánh (phục vụ VĐ5 / KB10)
                c1 = branch_ids[(i - 1) % N_BRANCHES]
                if i % 9 == 0:
                    # 2 lần chuyển (3 giai đoạn không chồng lấn)
                    t1_end = date(2025, 7, 31)
                    t2_start = date(2025, 8, 1)
                    t2_end = date(2026, 4, 30)
                    t3_start = date(2026, 5, 1)
                    c2 = branch_ids[(i + 2) % N_BRANCHES]
                    c3 = branch_ids[(i + 5) % N_BRANCHES]
                    lsct_rows.append((ma_nv, ngay_vao, t1_end, c1, "PT chính thức", "Phân công ban đầu", None))
                    lsct_rows.append((ma_nv, t2_start, t2_end, c2, "PT chính thức", "Điều chuyển tăng cường chi nhánh", "NV0121"))
                    lsct_rows.append((ma_nv, t3_start, None, c3, "PT cao cấp", "Điều chuyển định kỳ theo nhu cầu hội viên", "NV0122"))
                    pt_history_map[ma_nv] = [(ngay_vao, t1_end, c1), (t2_start, t2_end, c2), (t3_start, date(2099, 12, 31), c3)]
                elif i % 2 == 0:
                    # 1 lần chuyển
                    cut = date(2025, 10, 1) + timedelta(days=random.randint(0, 240))
                    c2 = branch_ids[(i + 3) % N_BRANCHES]
                    lsct_rows.append((ma_nv, ngay_vao, cut - timedelta(days=1), c1, "PT chính thức", "Phân công ban đầu", None))
                    lsct_rows.append((ma_nv, cut, None, c2, "PT chính thức", "Điều chuyển nội bộ", "NV0121"))
                    pt_history_map[ma_nv] = [(ngay_vao, cut - timedelta(days=1), c1), (cut, date(2099, 12, 31), c2)]
                else:
                    lsct_rows.append((ma_nv, ngay_vao, None, c1, "PT chính thức", "Phân công cố định", None))
                    pt_history_map[ma_nv] = [(ngay_vao, date(2099, 12, 31), c1)]
            else:
                idx_op = i - n_pts - 1
                # 12 người đầu làm Quản lý chi nhánh (mỗi chi nhánh 1 quản lý)
                if idx_op < N_BRANCHES:
                    chuc_vu = "Quản lý chi nhánh"
                    cn_op = branch_ids[idx_op]
                else:
                    chuc_vu = op_roles[1 + (idx_op % 2)]
                    cn_op = branch_ids[idx_op % N_BRANCHES]
                op_rows.append((ma_nv, chuc_vu, "Vận hành chi nhánh", "Ca hành chính"))
                lsct_rows.append((ma_nv, ngay_vao, None, cn_op, chuc_vu, "Phân công vận hành", None))

        exec_batches(
            cur,
            "INSERT INTO NHAN_VIEN (MaNV, HoTen, SDT, NgayVaoLam, LuongCoBan, TrangThaiLamViec, NgayNghiViec) VALUES (?, ?, ?, ?, ?, ?, ?)",
            staff_rows,
            label="NHAN_VIEN"
        )
        exec_batches(
            cur,
            "INSERT INTO HUAN_LUYEN_VIEN (MaNV, ChuyenMon, ChungChiHanhNghe, TyLeHoaHongMacDinh) VALUES (?, ?, ?, ?)",
            pt_rows,
            label="HUAN_LUYEN_VIEN"
        )
        exec_batches(
            cur,
            "INSERT INTO NV_VAN_HANH (MaNV, ChucVu, BoPhan, CaTrucMacDinh) VALUES (?, ?, ?, ?)",
            op_rows,
            label="NV_VAN_HANH"
        )
        exec_batches(
            cur,
            "INSERT INTO LICH_SU_CONG_TAC (MaNV, TuNgay, DenNgay, MaCN, VaiTroTaiCN, LyDoDieuChuyen, NguoiDuyetMaNV) VALUES (?, ?, ?, ?, ?, ?, ?)",
            lsct_rows,
            label="LICH_SU_CONG_TAC"
        )

        ql_cn_rows = [(branch_ids[idx], f"NV{n_pts + 1 + idx:04d}") for idx in range(N_BRANCHES)]
        exec_batches(
            cur,
            "INSERT INTO QUAN_LY_CN (MaCN, MaNV) VALUES (?, ?)",
            ql_cn_rows,
            label="QUAN_LY_CN"
        )

        # Thiết bị cửa (3 thiết bị / chi nhánh = 36 thiết bị)
        gate_rows = []
        gate_by_branch = {b: [] for b in branch_ids}
        gate_types = ["Cửa quay", "Thiết bị quét QR", "Đầu đọc thẻ"]
        for b_idx, b_id in enumerate(branch_ids, start=1):
            for g_idx in range(1, 4):
                ma_tb = f"TB-{b_id}-{g_idx:02d}"
                gate_rows.append((ma_tb, f"Cổng kiểm soát {g_idx} - {b_id}", gate_types[g_idx - 1], f"Sảnh chính {b_id}", "Hoạt động", b_id))
                gate_by_branch[b_id].append(ma_tb)
        exec_batches(
            cur,
            "INSERT INTO THIET_BI_CUA (MaThietBi, TenThietBi, LoaiThietBi, ViTriLapDat, TrangThaiThietBi, MaCN) VALUES (?, ?, ?, ?, ?, ?)",
            gate_rows,
            label="THIET_BI_CUA"
        )
        conn.commit()

        # --------------------------------------------------------------------
        # BƯỚC 4: LẬP KẾ HOẠCH HỘI VIÊN VÀ SINH HÓA ĐƠN TRONG BỘ NHỚ
        #   (hội viên chỉ được ghi xuống sau khi biết điểm/chi tiêu/hạng từ hóa đơn thật)
        # --------------------------------------------------------------------
        print(f"4. Lập kế hoạch {N_MEMBERS:,} hội viên và sinh {N_INVOICES:,} hóa đơn...")
        pkg_codes = [p[0] for p in packages]
        # Trọng số chọn gói: Gym nhiều nhất, kế đến PT 1-1, Yoga, Spa
        pkg_probs = [0.22, 0.20, 0.14, 0.10, 0.06, 0.10, 0.08, 0.04, 0.04, 0.02]
        gy_codes = ["GOI01", "GOI02", "GOI03", "GOI04", "GOI05"]
        gy_probs = [0.12, 0.16, 0.36, 0.08, 0.28]      # nghiêng về gói dài để lịch sử check-in trải đều nhiều tháng
        prod_codes = [p[0] for p in products]
        pay_methods = ["VNPay", "Thẻ", "Tiền mặt"]
        spa_branches = set(branch_ids[:8])           # khớp CN_DICH_VU ở bước 1

        genders = ["Nam", "Nữ", "Khác"]
        ho_arr = rng.choice(HO, size=N_MEMBERS)
        dem_arr = rng.choice(DEM, size=N_MEMBERS)
        ten_arr = rng.choice(TEN, size=N_MEMBERS)
        gender_arr = rng.choice(genders, size=N_MEMBERS, p=[0.52, 0.46, 0.02])
        age_days_arr = rng.integers(18 * 365, 52 * 365, size=N_MEMBERS)
        reg_offset_arr = rng.integers(0, TOTAL_DAYS - 30, size=N_MEMBERS)
        home_b_idx = rng.integers(0, N_BRANCHES, size=N_MEMBERS)
        back_u = rng.random(N_MEMBERS)

        # Gói đầu tiên của mỗi hội viên; ACTIVE_SHARE hội viên được ép là gói Gym/Yoga còn hạn hôm nay
        first_pkg = rng.choice(pkg_codes, size=N_MEMBERS, p=pkg_probs)
        active_flag = rng.random(N_MEMBERS) < ACTIVE_SHARE
        gy_pick = rng.choice(gy_codes, size=N_MEMBERS, p=gy_probs)
        first_pkg = np.where(active_flag, gy_pick, first_pkg)

        member_reg_dates = []
        member_home_branch = []
        for i in range(N_MEMBERS):
            code = str(first_pkg[i])
            dur = int(pkg_map[code][4])
            if active_flag[i]:
                back = 1 + int(back_u[i] * dur)          # 1..dur ngày trước: NgayKetThuc >= hôm nay
                reg = TODAY - timedelta(days=back)
            else:
                reg = START_DATE + timedelta(days=int(reg_offset_arr[i]))
            b_idx = int(home_b_idx[i])
            if pkg_map[code][2] == "Spa" and branch_ids[b_idx] not in spa_branches:
                b_idx %= 8                                # gói Spa chỉ gắn chi nhánh có dịch vụ Spa
            member_reg_dates.append(reg)
            member_home_branch.append(branch_ids[b_idx])

        hd_rows = []
        dk_rows = []
        ctsp_rows = []
        tt_rows = []
        pt_packages = []                                  # gói PT 1-1 để sinh LICH_HEN_PT
        paid_by_member = {}                               # MaHV -> [(thời gian, MaHD, TongTruocGiam, TongThanhToan)]

        def note_paid(ma_hv, tg, ma_hd, truoc, thanh_toan):
            if ma_hv is not None:
                paid_by_member.setdefault(ma_hv, []).append((tg, ma_hd, truoc, thanh_toan))

        extra_hv = rng.integers(0, N_MEMBERS, size=N_PKG_REGS - N_MEMBERS).tolist()
        extra_pkg = rng.choice(pkg_codes, size=N_PKG_REGS - N_MEMBERS, p=pkg_probs)

        # 4A. 110,000 hóa đơn gắn với 110,000 đăng ký gói (90% Gói, 10% Hỗn hợp)
        for i in range(N_PKG_REGS):
            idx = i + 1
            if i < N_MEMBERS:
                hv_idx = i
                ma_goi = str(first_pkg[i])
                ngay_lap = member_reg_dates[hv_idx]
            else:
                hv_idx = extra_hv[i - N_MEMBERS]
                ma_goi = str(extra_pkg[i - N_MEMBERS])
                if pkg_map[ma_goi][2] == "Spa" and member_home_branch[hv_idx] not in spa_branches:
                    ma_goi = "GOI01"
                reg_base = member_reg_dates[hv_idx]
                max_extra = max(0, (LAST_DAY - reg_base).days)
                ngay_lap = reg_base + timedelta(days=int(rng.integers(0, max_extra + 1)))
            ma_hv = f"HV{hv_idx + 1:06d}"
            ma_cn = member_home_branch[hv_idx]
            gio_lap = time(int(rng.integers(7, 21)), int(rng.integers(0, 60)), int(rng.integers(0, 60)))
            tg_lap = datetime.combine(ngay_lap, gio_lap)

            p_info = pkg_map[ma_goi]
            don_gia_goi = float(p_info[7])
            giam_rieng = round(don_gia_goi * 0.05, 2) if idx % 10 == 0 else 0.0

            is_mixed = (idx % 10 == 0)
            loai_hd = "Hỗn hợp" if is_mixed else "Gói"
            ma_hd = f"HD{idx:07d}"
            ma_dk = f"DK{idx:07d}"
            ma_nv_lap = f"NV{n_pts + 1 + (idx % n_ops):04d}"

            sp_total = 0.0
            if is_mixed:
                sp_code = prod_codes[idx % len(prod_codes)]
                sp_qty = int(rng.integers(1, 3))
                sp_price = float(prod_map[sp_code][4])
                sp_total = sp_qty * sp_price
                ctsp_rows.append((ma_hd, sp_code, sp_qty, sp_price))

            tong_truoc_giam = round((don_gia_goi - giam_rieng) + sp_total, 2)
            giam_hd = round(tong_truoc_giam * 0.05, 2) if idx % 20 == 0 else 0.0
            ly_do_giam = "Ưu đãi hội viên thân thiết" if giam_hd > 0 else None
            tong_tt = round(tong_truoc_giam - giam_hd, 2)

            # ~2% hóa đơn bị Hủy để kiểm thử quy tắc loại trừ hóa đơn hủy ở KB08
            is_cancelled = (idx % 50 == 0)
            trang_thai_hd = "Hủy" if is_cancelled else "Đã thanh toán"

            ngay_bd = ngay_lap
            ngay_kt = ngay_bd + timedelta(days=int(p_info[4]))
            tong_buoi_pt = p_info[5]
            tong_luot_spa = p_info[6]

            if is_cancelled:
                tt_goi = "Hủy"
                pt_con = tong_buoi_pt
                spa_con = tong_luot_spa
            else:
                tt_goi = "Hết hạn" if ngay_kt < TODAY else "Hiệu lực"
                pt_con = max(0, tong_buoi_pt - random.randint(1, tong_buoi_pt)) if tong_buoi_pt else None
                spa_con = max(0, tong_luot_spa - random.randint(0, tong_luot_spa)) if tong_luot_spa else None

            hd_rows.append((ma_hd, tg_lap, loai_hd, tong_truoc_giam, giam_hd, ly_do_giam, tong_tt, trang_thai_hd, ma_hv, ma_cn, ma_nv_lap))
            dk_rows.append((ma_dk, don_gia_goi, giam_rieng, ngay_bd, ngay_kt, pt_con, spa_con, tt_goi, ma_hv, ma_goi, ma_hd))

            pt_method = pay_methods[idx % 3]
            tt_rows.append((ma_hd, 1, tg_lap + timedelta(minutes=2), "Thanh toán", pt_method, tong_tt, "Thành công"))
            if is_cancelled:
                tt_rows.append((ma_hd, 2, tg_lap + timedelta(hours=3), "Hoàn", pt_method, tong_tt, "Thành công"))
            else:
                note_paid(ma_hv, tg_lap, ma_hd, tong_truoc_giam, tong_tt)

            if tong_buoi_pt and not is_cancelled:
                don_gia_1_buoi = round((don_gia_goi - giam_rieng) / tong_buoi_pt, 2)
                pt_packages.append((ma_dk, ma_hv, ma_cn, ngay_bd, min(ngay_kt, LAST_DAY), tong_buoi_pt, don_gia_1_buoi))

        # 4B. 110,000 hóa đơn bán lẻ sản phẩm (LoaiHoaDon = 'Sản phẩm'), lập sau ngày đăng ký của hội viên
        n_retail = N_INVOICES - N_PKG_REGS
        sp_hv_indices = rng.integers(0, N_MEMBERS, size=n_retail)
        sp_day_u = rng.random(n_retail)
        for j in range(n_retail):
            idx = N_PKG_REGS + j + 1
            ma_hd = f"HD{idx:07d}"
            hv_idx = int(sp_hv_indices[j])
            ma_hv = f"HV{hv_idx + 1:06d}" if j % 8 != 0 else None      # có cả khách lẻ vãng lai
            ma_cn = member_home_branch[hv_idx]
            reg_base = member_reg_dates[hv_idx]
            span = max(0, (LAST_DAY - reg_base).days)
            ngay_lap = reg_base + timedelta(days=int(sp_day_u[j] * (span + 1)))
            gio_lap = time(int(rng.integers(7, 22)), int(rng.integers(0, 60)), int(rng.integers(0, 60)))
            tg_lap = datetime.combine(ngay_lap, gio_lap)
            ma_nv_lap = f"NV{n_pts + 1 + (idx % n_ops):04d}"

            sp1_code = prod_codes[idx % len(prod_codes)]
            sp1_qty = int(rng.integers(1, 4))
            sp1_price = float(prod_map[sp1_code][4])
            ctsp_rows.append((ma_hd, sp1_code, sp1_qty, sp1_price))
            tong_truoc = sp1_qty * sp1_price
            if j % 3 == 0:
                sp2_code = prod_codes[(idx + 4) % len(prod_codes)]
                sp2_qty = int(rng.integers(1, 3))
                sp2_price = float(prod_map[sp2_code][4])
                ctsp_rows.append((ma_hd, sp2_code, sp2_qty, sp2_price))
                tong_truoc += sp2_qty * sp2_price

            tong_truoc = round(tong_truoc, 2)
            is_cancelled = (j % 60 == 0)
            trang_thai_hd = "Hủy" if is_cancelled else "Đã thanh toán"
            hd_rows.append((ma_hd, tg_lap, "Sản phẩm", tong_truoc, 0.0, None, tong_truoc, trang_thai_hd, ma_hv, ma_cn, ma_nv_lap))

            pt_method = pay_methods[idx % 3]
            tt_rows.append((ma_hd, 1, tg_lap + timedelta(minutes=1), "Thanh toán", pt_method, tong_truoc, "Thành công"))
            if is_cancelled:
                tt_rows.append((ma_hd, 2, tg_lap + timedelta(hours=1), "Hoàn", pt_method, tong_truoc, "Thành công"))
            else:
                note_paid(ma_hv, tg_lap, ma_hd, tong_truoc, tong_truoc)

        # 4C. N_PENDING hóa đơn "Chờ thanh toán" kèm đăng ký gói "Chờ thanh toán" (để đo/kiểm KB03)
        eligible_hv = [h for h in range(N_MEMBERS) if h % 50 != 0]            # thẻ đang hoạt động
        pend_hv = rng.choice(eligible_hv, size=N_PENDING, replace=False)
        now_dt = datetime.now().replace(microsecond=0)
        for k in range(N_PENDING):
            hv_idx = int(pend_hv[k])
            ma_hv = f"HV{hv_idx + 1:06d}"
            ma_goi = "GOI01" if k % 2 == 0 else "GOI04"                       # Gym / Yoga 1 tháng
            p_info = pkg_map[ma_goi]
            gia = float(p_info[7])
            ma_hd = f"HD{N_INVOICES + k + 1:07d}"
            ma_dk = f"DK{N_PKG_REGS + k + 1:07d}"
            tg_lap = now_dt - timedelta(minutes=int(rng.integers(5, 300)))
            ma_nv_lap = f"NV{n_pts + 1 + ((N_INVOICES + k) % n_ops):04d}"
            hd_rows.append((ma_hd, tg_lap, "Gói", gia, 0.0, None, gia, "Chờ thanh toán", ma_hv, member_home_branch[hv_idx], ma_nv_lap))
            dk_rows.append((ma_dk, gia, 0.0, TODAY, TODAY + timedelta(days=int(p_info[4])), None, None,
                            "Chờ thanh toán", ma_hv, ma_goi, ma_hd))

        # --------------------------------------------------------------------
        # BƯỚC 5: GHI HỘI VIÊN (điểm/chi tiêu/hạng suy ra từ hóa đơn), LỊCH SỬ ĐIỂM, XÉT HẠNG, HÓA ĐƠN...
        # --------------------------------------------------------------------
        print("5. Tính điểm/chi tiêu/hạng từ hóa đơn và ghi dữ liệu...")
        prev_year = TODAY.year - 1
        tier_list = sorted(tiers, key=lambda t: t[2])
        tier_order = {t[0]: n for n, t in enumerate(tier_list)}

        def rank_of(spend):
            best = tier_list[0][0]
            for code, _, nguong in tier_list:
                if spend >= nguong:
                    best = code
            return best

        member_rows = []
        lsd_rows = []
        xet_rows = []
        for i in range(N_MEMBERS):
            idx = i + 1
            ma_hv = f"HV{idx:06d}"
            ngay_dk = member_reg_dates[i]
            ngay_sinh = ngay_dk - timedelta(days=int(age_days_arr[i]))
            balance = 0
            seq = 0
            spend_cur = 0.0
            spend_prev = 0.0
            for tg, ma_hd, truoc, thanh_toan in sorted(paid_by_member.get(ma_hv, [])):
                if tg.year == TODAY.year:
                    spend_cur += thanh_toan
                elif tg.year == prev_year:
                    spend_prev += thanh_toan
                diem = int(truoc // 100_000)              # RB34: 1 điểm / 100.000 đ trước giảm
                if diem > 0:
                    seq += 1
                    balance += diem
                    lsd_rows.append((ma_hv, seq, tg + timedelta(minutes=3), diem, balance, None, ma_hd, None))
            hang_truoc = rank_of(spend_prev)
            hang_nay = rank_of(spend_cur)
            hang = hang_truoc if tier_order[hang_truoc] > tier_order[hang_nay] else hang_nay   # chỉ nâng, hạ ở kỳ chốt
            if ngay_dk <= date(prev_year, 12, 31):
                xet_rows.append((ma_hv, prev_year, date(TODAY.year, 1, 1), spend_prev, hang_truoc))
            member_rows.append((
                ma_hv, f"{ho_arr[i]} {dem_arr[i]} {ten_arr[i]}", f"08{idx:08d}", f"0792{idx:08d}",
                f"hv{idx:06d}@fitlifehub.vn", str(gender_arr[i]), ngay_sinh, ngay_dk, f"QR-FLH-{idx:07d}",
                "Hoạt động" if i % 50 != 0 else "Bị khóa", balance, spend_cur, hang))

        exec_batches(
            cur,
            "INSERT INTO HOI_VIEN (MaHV, HoTen, SDT, CCCD, Email, GioiTinh, NgaySinh, NgayDangKy, MaTheTuQR, TrangThaiThe, DiemHienTai, ChiTieuKy, MaHangHienTai) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
            member_rows,
            label="HOI_VIEN"
        )
        exec_batches(
            cur,
            "INSERT INTO LICH_SU_XET_HANG (MaHV, KyXet, NgayThucHien, TongChiTieuChot, MaHangMoi) VALUES (?, ?, ?, ?, ?)",
            xet_rows,
            label="LICH_SU_XET_HANG"
        )
        exec_batches(
            cur,
            "INSERT INTO HOA_DON (MaHD, ThoiGianLap, LoaiHoaDon, TongTruocGiam, GiamGia, LyDoGiamGia, TongThanhToan, TrangThaiHD, MaHV, MaCNLap, MaNVLap) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
            hd_rows,
            label="HOA_DON"
        )
        exec_batches(
            cur,
            "INSERT INTO DANG_KY_GOI (MaDK, DonGiaBan, GiamGiaRieng, NgayBatDau, NgayKetThuc, SoBuoiPTConLai, SoLuotSpaConLai, TrangThaiGoi, MaHV, MaGoi, MaHD) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
            dk_rows,
            label="DANG_KY_GOI"
        )
        exec_batches(
            cur,
            "INSERT INTO CHI_TIET_BAN_SP (MaHD, MaSP, SoLuong, DonGiaBan) VALUES (?, ?, ?, ?)",
            ctsp_rows,
            label="CHI_TIET_BAN_SP"
        )
        exec_batches(
            cur,
            "INSERT INTO THANH_TOAN (MaHD, LanTT, ThoiGianTT, LoaiGiaoDich, PhuongThucTT, SoTienTT, TrangThaiTT) VALUES (?, ?, ?, ?, ?, ?, ?)",
            tt_rows,
            label="THANH_TOAN"
        )
        exec_batches(
            cur,
            "INSERT INTO LICH_SU_DIEM (MaHV, MaGDDiem, ThoiGianGhiNhan, SoDiemThayDoi, SoDuSauGD, LyDoDieuChinh, MaHD, MaNVDieuChinh) VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
            lsd_rows,
            label="LICH_SU_DIEM"
        )
        conn.commit()

        # --------------------------------------------------------------------
        # BƯỚC 6: LỊCH HẸN PT (~120,000 DÒNG KHỚP LỊCH SỬ CÔNG TÁC VĐ5 / KB10)
        # --------------------------------------------------------------------
        print(f"6. Sinh ~{N_PT_APPTS:,} lịch hẹn PT khớp chi nhánh công tác...")
        pt_rate_map = {r[0]: float(r[3]) for r in pt_rows}
        # Xây chỉ mục nhanh theo (MaCN, khoảng ngày) -> danh sách PT
        pt_slots = [6, 7, 8, 9, 10, 14, 15, 16, 17, 18, 19, 20]

        booked_pt = set()     # (MaPT, ngày, giờ): không trùng lịch PT (phải tạo được filtered unique index của KB05)
        booked_dk = set()     # (MaDK, ngày, giờ): một gói không có hai buổi cùng giờ

        def pick_pt_and_slot(ma_cn, ngay_tap, ma_dk, seed_idx):
            """PT đang công tác tại ma_cn vào ngay_tap và còn trống một khung giờ; None nếu không có."""
            start_pt = seed_idx % n_pts
            for offset in range(n_pts):
                ma_pt = f"NV{((start_pt + offset) % n_pts) + 1:04d}"
                if not any(tu <= ngay_tap <= den and cn == ma_cn for tu, den, cn in pt_history_map[ma_pt]):
                    continue
                for k in range(len(pt_slots)):
                    h = pt_slots[(seed_idx + k) % len(pt_slots)]
                    if (ma_pt, ngay_tap, h) not in booked_pt and (ma_dk, ngay_tap, h) not in booked_dk:
                        return ma_pt, h
            return None

        lhpt_rows = []
        dgpt_rows = []
        appt_seq = 0
        per_pkg_target = max(1, N_PT_APPTS // max(1, len(pt_packages)))

        for p_idx, (ma_dk, ma_hv, ma_cn, bd, kt, tong_buoi, don_gia_buoi) in enumerate(pt_packages):
            if appt_seq >= N_PT_APPTS:
                break
            span_days = max(1, (kt - bd).days + 1)
            n_sessions = min(tong_buoi, per_pkg_target + (1 if p_idx % 3 == 0 else 0))
            for s in range(n_sessions):
                if appt_seq >= N_PT_APPTS:
                    break
                ngay_tap = bd + timedelta(days=(s * max(1, span_days // max(1, n_sessions))) % span_days)
                if ngay_tap > LAST_DAY:
                    ngay_tap = LAST_DAY
                picked = pick_pt_and_slot(ma_cn, ngay_tap, ma_dk, appt_seq + s + p_idx)
                if picked is None:
                    continue
                ma_pt, h_start = picked
                booked_pt.add((ma_pt, ngay_tap, h_start))
                booked_dk.add((ma_dk, ngay_tap, h_start))
                appt_seq += 1
                ma_lh = f"LH{appt_seq:07d}"
                gio_bd = time(h_start, 0)
                gio_kt = time(h_start + 1, 0)
                tg_tao = datetime.combine(max(START_DATE, ngay_tap - timedelta(days=2)), time(10, 0))

                mod = appt_seq % 20
                if mod == 0:
                    # Hủy có lý do
                    lhpt_rows.append((ma_lh, ngay_tap, gio_bd, gio_kt, tg_tao, "Hủy", tg_tao + timedelta(hours=5), "Hội viên", "Bận công tác đột xuất", None, None, ma_dk, ma_pt, ma_cn, None))
                elif mod == 1:
                    # Không đến
                    lhpt_rows.append((ma_lh, ngay_tap, gio_bd, gio_kt, tg_tao, "Không đến", None, None, None, None, None, ma_dk, ma_pt, ma_cn, None))
                else:
                    # Đã hoàn thành -> chốt tỷ lệ và tiền hoa hồng
                    rate = pt_rate_map[ma_pt]
                    tien_hh = round(don_gia_buoi * rate, 2)
                    lhpt_rows.append((ma_lh, ngay_tap, gio_bd, gio_kt, tg_tao, "Đã hoàn thành", None, None, None, rate, tien_hh, ma_dk, ma_pt, ma_cn, None))
                    if appt_seq % 4 == 0:
                        dgpt_rows.append((ma_lh, random.choice([4, 5, 5, 5]), "PT hướng dẫn nhiệt tình, đúng kỹ thuật", datetime.combine(ngay_tap, gio_kt) + timedelta(minutes=15)))

        exec_batches(
            cur,
            "INSERT INTO LICH_HEN_PT (MaLichHen, NgayTap, GioBatDau, GioKetThuc, ThoiDiemTao, TrangThaiLich, ThoiDiemHuy, NguoiHuy, LyDoHuy, TyLeHoaHongChot, TienHoaHongPT, MaDK, MaPT, MaCNDay, MaLichHenCu) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
            lhpt_rows,
            label="LICH_HEN_PT"
        )
        exec_batches(
            cur,
            "INSERT INTO DANH_GIA_PT (MaLichHen, DiemDanhGia, NhanXet, ThoiGianDanhGia) VALUES (?, ?, ?, ?)",
            dgpt_rows,
            label="DANH_GIA_PT"
        )
        # Số buổi PT còn lại của gói = tổng buổi - số lịch chưa hủy (nếu không, SoBuoiPTConLai ngẫu nhiên không khớp lịch hẹn)
        cur.execute("""UPDATE d SET SoBuoiPTConLai = CASE WHEN g.TongBuoiPT - x.dung < 0 THEN 0 ELSE g.TongBuoiPT - x.dung END
                       FROM DANG_KY_GOI d JOIN GOI_DICH_VU g ON g.MaGoi = d.MaGoi AND g.LoaiDichVu = N'PT 1-1'
                       CROSS APPLY (SELECT COUNT(*) AS dung FROM LICH_HEN_PT l WHERE l.MaDK = d.MaDK AND l.TrangThaiLich <> N'Hủy') x
                       WHERE d.TrangThaiGoi <> N'Hủy'""")
        conn.commit()

        # --------------------------------------------------------------------
        # BƯỚC 7: 2–6 TRIỆU DÒNG NHAT_KY_CHECKIN (60% VÀO 17H-20H, ~3,500 LƯỢT MỞ HÔM NAY)
        # --------------------------------------------------------------------
        print(f"7. Sinh {CHECKIN_TOTAL:,} dòng NHAT_KY_CHECKIN (60% khung 17h-20h, {OPEN_TODAY_TARGET:,} lượt đang mở hôm nay)...")
        # Lọc các đăng ký gói có trạng thái Hiệu lực hoặc Hết hạn để gắn MaDK hợp lệ
        valid_dk = [(r[0], r[8], r[3], min(r[4], LAST_DAY)) for r in dk_rows
                    if r[7] in ("Hiệu lực", "Hết hạn") and r[3] <= LAST_DAY]
        n_valid_dk = len(valid_dk)
        dk_cum = np.cumsum([(kt - bd).days + 1 for _, _, bd, kt in valid_dk], dtype=np.float64)

        # Phân bố khung giờ:
        #   - 60% rơi vào 17:00 - 19:59 (giờ 17, 18, 19)
        #   - 40% còn lại rơi vào các giờ 06..16 và 20..21
        off_peak_hours = [6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 20, 21]
        off_peak_probs = [0.08, 0.10, 0.08, 0.06, 0.05, 0.04, 0.04, 0.05, 0.06, 0.08, 0.14, 0.14, 0.08]
        peak_hours = [17, 18, 19]
        peak_probs = [0.30, 0.42, 0.28]

        khu_vuc_list = ["Khu Gym & Cardio", "Phòng Yoga", "Khu Functional", "Khu Spa & Xông hơi"]

        sql_checkin = """
            INSERT INTO NHAT_KY_CHECKIN (
                ThoiGianVao, ThoiGianRa, KhuVucSuDung, PhuongThucGhiNhan,
                KetQuaXacThuc, LyDoTuChoiHoacXacNhan, MaHV, MaDK, MaCN, MaThietBi, MaNVXacNhan
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        """

        cur.fast_executemany = True
        hist_target = CHECKIN_TOTAL - OPEN_TODAY_TARGET
        inserted_ci = 0
        visited = set()
        printed_ci = 0

        # 7A. Sinh các lượt check-in lịch sử (từ 2025-01-01 đến hôm nay) theo từng lô
        while inserted_ci < hist_target:
            cur_chunk = min(BATCH_SIZE, hist_target - inserted_ci)
            # Chọn đăng ký gói tỉ lệ với số ngày hiệu lực (người-ngày), ngày vào rải đều trong thời hạn gói
            dk_idxs = np.minimum(np.searchsorted(dk_cum, rng.random(size=cur_chunk) * dk_cum[-1], side="right"), n_valid_dk - 1)
            day_u = rng.random(size=cur_chunk)
            is_peak = rng.random(size=cur_chunk) < 0.60
            peak_h = rng.choice(peak_hours, size=cur_chunk, p=peak_probs)
            off_h = rng.choice(off_peak_hours, size=cur_chunk, p=off_peak_probs)
            hours_arr = np.where(is_peak, peak_h, off_h)
            mins_arr = rng.integers(0, 60, size=cur_chunk)
            secs_arr = rng.integers(0, 60, size=cur_chunk)
            dur_mins_arr = rng.integers(40, 115, size=cur_chunk)
            status_roll = rng.random(size=cur_chunk)
            kv_idxs = rng.integers(0, len(khu_vuc_list), size=cur_chunk)

            batch_rows = []
            for k in range(cur_chunk):
                dk_id, hv_id, bd, kt = valid_dk[int(dk_idxs[k])]
                hv_num = int(hv_id[2:])
                cn_id = member_home_branch[hv_num - 1]
                span = max(0, (kt - bd).days)
                ngay_ci = bd + timedelta(days=int(day_u[k] * (span + 1)))
                visit_key = hv_num * 100_000 + (ngay_ci - START_DATE).days
                if visit_key in visited:                  # mỗi hội viên tối đa một lượt/ngày: không có lượt chồng thời gian
                    continue
                visited.add(visit_key)

                h = int(hours_arr[k])
                m = int(mins_arr[k])
                s = int(secs_arr[k])
                tg_vao = datetime(ngay_ci.year, ngay_ci.month, ngay_ci.day, h, m, s)

                # Giới hạn thời gian ra không vượt quá 22:25 cùng ngày
                max_ra = datetime(ngay_ci.year, ngay_ci.month, ngay_ci.day, 22, 25, 0)
                tg_ra_raw = tg_vao + timedelta(minutes=int(dur_mins_arr[k]))
                tg_ra = tg_ra_raw if tg_ra_raw <= max_ra else max_ra
                if tg_ra <= tg_vao:
                    tg_ra = tg_vao + timedelta(minutes=15)

                roll = float(status_roll[k])
                tb_id = gate_by_branch[cn_id][k % 3]
                kv = khu_vuc_list[int(kv_idxs[k])]

                if roll < 0.93:
                    # 93% Hợp lệ tự động
                    batch_rows.append((tg_vao, tg_ra, kv, "Tự động", "Hợp lệ", None, hv_id, dk_id, cn_id, tb_id, None))
                elif roll < 0.96:
                    # 3% Thủ công hợp lệ
                    nv_xn = f"NV{n_pts + 1 + (k % n_ops):04d}"
                    batch_rows.append((tg_vao, tg_ra, kv, "Thủ công", "Thủ công", "Hội viên quên mang thẻ/điện thoại", hv_id, dk_id, cn_id, None, nv_xn))
                elif roll < 0.99:
                    # 3% Từ chối (ThoiGianRa IS NULL)
                    batch_rows.append((tg_vao, None, kv, "Tự động", "Từ chối", "Gói không áp dụng khung giờ hoặc chi nhánh", hv_id, dk_id, cn_id, tb_id, None))
                else:
                    # 1% Vô hiệu (ThoiGianRa = ThoiGianVao theo RB18)
                    batch_rows.append((tg_vao, tg_vao, kv, "Tự động", "Vô hiệu", "Quét nhầm hai lần liên tiếp", hv_id, dk_id, cn_id, tb_id, None))

            cur.executemany(sql_checkin, batch_rows)
            inserted_ci += len(batch_rows)
            conn.commit()
            if inserted_ci - printed_ci >= 200_000 or inserted_ci >= hist_target:
                printed_ci = inserted_ci
                print(f"    -> Đã chèn {inserted_ci:,} / {CHECKIN_TOTAL:,} dòng check-in...")

        # 7B. Sinh ~3,500 lượt ĐANG MỞ (ThoiGianRa IS NULL) trong ngày hôm nay.
        # Chỉ chọn: thẻ đang hoạt động, gói Gym/Yoga Hiệu lực còn hạn (không PT/Spa: các gói đó cần lịch/lượt riêng), mỗi hội viên một lượt,
        # giờ vào nằm giữa 06:00 và (bây giờ - 5 phút) để không có lượt ở tương lai.
        pkg_loai = {p[0]: p[2] for p in packages}
        dk_status = {r[0]: (r[7], r[9], r[4]) for r in dk_rows}
        open_candidates = []
        seen_hv = set()
        for dk_id, hv_id, _, _ in valid_dk:
            trang_thai, ma_goi, kt_that = dk_status[dk_id]
            hv_num = int(hv_id[2:])
            if (trang_thai == "Hiệu lực" and kt_that >= TODAY and pkg_loai[ma_goi] in ("Gym", "Yoga")
                    and (hv_num - 1) % 50 != 0 and hv_id not in seen_hv):
                seen_hv.add(hv_id)
                open_candidates.append((dk_id, hv_id))
        if len(open_candidates) < OPEN_TODAY_TARGET:
            raise SystemExit(f"Không đủ ứng viên cho lượt mở hôm nay: {len(open_candidates)} < {OPEN_TODAY_TARGET}")
        pick_idx = rng.choice(len(open_candidates), size=OPEN_TODAY_TARGET, replace=False)

        day_start = datetime.combine(TODAY, time(6, 0, 0))
        day_end = max(day_start + timedelta(minutes=30), datetime.now().replace(microsecond=0) - timedelta(minutes=5))
        span_sec = int((day_end - day_start).total_seconds())
        open_rows = []
        for k in range(OPEN_TODAY_TARGET):
            dk_id, hv_id = open_candidates[int(pick_idx[k])]
            cn_id = member_home_branch[int(hv_id[2:]) - 1]
            tg_vao = day_start + timedelta(seconds=int(rng.integers(0, span_sec)))
            tb_id = gate_by_branch[cn_id][k % 3]
            kv = "Phòng Yoga" if pkg_loai[dk_status[dk_id][1]] == "Yoga" else "Khu Gym & Cardio"
            open_rows.append((tg_vao, None, kv, "Tự động", "Hợp lệ", None, hv_id, dk_id, cn_id, tb_id, None))

        cur.executemany(sql_checkin, open_rows)
        conn.commit()
        print(f"  [OK] Đã chèn thêm {OPEN_TODAY_TARGET:,} lượt đang mở hôm nay ({TODAY}).")
        print("=== HOÀN TẤT SINH DỮ LIỆU FITLIFE HUB ===")

    except Exception as e:
        conn.rollback()
        print("[LỖI] Đã rollback giao dịch:", e)
        raise
    finally:
        cur.close()
        conn.close()


if __name__ == "__main__":
    main()
