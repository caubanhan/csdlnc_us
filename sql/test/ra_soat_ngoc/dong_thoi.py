"""8 luong x 30 lan: check-in cung chi nhanh, cung ngay (autocommit). Dem deadlock (1205) va loi khac.
Moi dong ghi vao duoc xoa o cuoi.  Dung: python dong_thoi.py <nhan>"""
import os, sys, threading, time
import pyodbc

CONN = os.environ["DB_CONN_STR"]
NHAN = sys.argv[1]
N_LUONG, N_LAN = 8, 30

c = pyodbc.connect(CONN, autocommit=True)
ngay = c.execute("SELECT MAX(CAST(ThoiGianVao AS DATE)) FROM NHAT_KY_CHECKIN").fetchval()
goi = c.execute("SELECT TOP 64 MaHV, MaDK FROM DANG_KY_GOI WHERE TrangThaiGoi = N'Hiệu lực' ORDER BY MaDK").fetchall()

kq = {"ok": 0, "deadlock": 0, "khac": 0}
khoa = threading.Lock()
loi_mau = []

def chay(k):
    cn = pyodbc.connect(CONN, autocommit=True)
    cur = cn.cursor()
    for j in range(N_LAN):
        hv, dk = goi[(k * N_LAN + j) % len(goi)]
        try:
            cur.execute(
                "INSERT INTO NHAT_KY_CHECKIN (ThoiGianVao, ThoiGianRa, KhuVucSuDung, PhuongThucGhiNhan, KetQuaXacThuc,"
                " LyDoTuChoiHoacXacNhan, MaHV, MaDK, MaCN, MaThietBi)"
                " VALUES (DATEADD(SECOND, ?, CAST(? AS DATETIME2(0))), NULL, N'Khu Gym & Cardio', N'Tự động', N'Hợp lệ',"
                " N'TEST_DONG_THOI', ?, ?, 'CN01', 'TB-CN01-01')",
                18 * 3600 + k * 100 + j, ngay, hv, dk)
            r = "ok"
        except pyodbc.Error as e:
            r = "deadlock" if "1205" in str(e) else "khac"
            if r == "khac" and len(loi_mau) < 3:
                loi_mau.append(str(e)[:200])
        with khoa:
            kq[r] += 1
    cn.close()

t0 = time.perf_counter()
ts = [threading.Thread(target=chay, args=(k,)) for k in range(N_LUONG)]
[t.start() for t in ts]
[t.join() for t in ts]
giay = time.perf_counter() - t0
c.execute("DELETE FROM NHAT_KY_CHECKIN WHERE LyDoTuChoiHoacXacNhan = N'TEST_DONG_THOI'")
print(f"{NHAN}: {N_LUONG} luong x {N_LAN} lan = {N_LUONG*N_LAN} lenh -> ok {kq['ok']}, deadlock {kq['deadlock']}, loi khac {kq['khac']}, {giay:.1f} s")
for m in loi_mau:
    print("   ", m)
