"""Do phia client: 1 check-in (KB01) va 1 hoa don goi = HOA_DON + DANG_KY_GOI (KB03), moi lan ROLLBACK.
In trung vi cua 50 lan (sau 5 lan khoi dong), co va khong co 4 trigger."""
import os, statistics, time
import pyodbc

c = pyodbc.connect(os.environ["DB_CONN_STR"], autocommit=False)
cur = c.cursor()
ngay = cur.execute("SELECT MAX(CAST(ThoiGianVao AS DATE)) FROM NHAT_KY_CHECKIN").fetchval()
hv, dk = cur.execute("SELECT TOP 1 MaHV, MaDK FROM DANG_KY_GOI WHERE TrangThaiGoi = N'Hiệu lực' ORDER BY MaDK").fetchone()
c.rollback()
TRIG = [("TR_NHAT_KY_CHECKIN_TongHop", "NHAT_KY_CHECKIN"), ("TR_HOA_DON_TongHopDoanhThu", "HOA_DON"),
        ("TR_DANG_KY_GOI_TongHopDoanhThu", "DANG_KY_GOI"), ("TR_CHI_TIET_BAN_SP_TongHopDoanhThu", "CHI_TIET_BAN_SP")]

def bat_tat(lenh):
    for t, b in TRIG:
        cur.execute(f"{lenh} TRIGGER {t} ON {b}")
    c.commit()

def checkin(i):
    cur.execute("INSERT INTO NHAT_KY_CHECKIN (ThoiGianVao, ThoiGianRa, KhuVucSuDung, PhuongThucGhiNhan, KetQuaXacThuc, MaHV, MaDK, MaCN, MaThietBi)"
                " VALUES (DATEADD(SECOND, ?, CAST(? AS DATETIME2(0))), NULL, N'Khu Gym & Cardio', N'Tự động', N'Hợp lệ', ?, ?, 'CN01', 'TB-CN01-01')",
                18 * 3600 + i, ngay, hv, dk)

def hoa_don(i):
    cur.execute("INSERT INTO HOA_DON (MaHD, ThoiGianLap, LoaiHoaDon, TongTruocGiam, GiamGia, TongThanhToan, TrangThaiHD, MaHV, MaCNLap, MaNVLap)"
                " VALUES (?, DATEADD(HOUR, 10, CAST(? AS DATETIME2(0))), N'Gói', 650000, 0, 650000, N'Đã thanh toán', ?, 'CN01', 'NV0121')",
                f"HDT{i}", ngay, hv)
    cur.execute("INSERT INTO DANG_KY_GOI (MaDK, DonGiaBan, GiamGiaRieng, NgayBatDau, NgayKetThuc, TrangThaiGoi, MaHV, MaGoi, MaHD)"
                " VALUES (?, 650000, 0, ?, DATEADD(DAY, 30, CAST(? AS DATE)), N'Hiệu lực', ?, 'GOI01', ?)",
                f"DKT{i}", ngay, ngay, hv, f"HDT{i}")

def do(ham):
    kq = []
    for i in range(55):
        t0 = time.perf_counter()
        ham(i)
        kq.append((time.perf_counter() - t0) * 1000)
        c.rollback()
    return statistics.median(kq[5:])

for che_do, lenh in (("khong trigger", "DISABLE"), ("co 4 trigger", "ENABLE")):
    bat_tat(lenh)
    print(f"{che_do:14s} check-in {do(checkin):8.2f} ms | hoa don goi {do(hoa_don):8.2f} ms")
bat_tat("ENABLE")
