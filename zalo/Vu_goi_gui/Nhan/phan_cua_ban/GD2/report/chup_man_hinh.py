"""Chụp ảnh các trang ứng dụng Streamlit (một ảnh mỗi kịch bản) vào report/screenshots/.
Chạy trên CSDL thử (FITLIFE_DB, mặc định FitLifeHub_Final): thao tác trên ứng dụng GHI dữ liệu thật (đặt lịch, thanh toán...).
    python chup_man_hinh.py        # cần: pip install playwright; dùng trình duyệt Edge có sẵn"""
import os, subprocess, sys, time, urllib.request
from datetime import date, timedelta

import pyodbc
from playwright.sync_api import sync_playwright

DB = os.getenv("FITLIFE_DB", "FitLifeHub_Final")
PORT = 8611
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "screenshots")
APP = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "app_vuanh")


def sql_conn():
    return pyodbc.connect(f"DRIVER={{ODBC Driver 18 for SQL Server}};SERVER=localhost;DATABASE={DB};Trusted_Connection=yes;TrustServerCertificate=yes;", autocommit=True)


def mau():
    cur = sql_conn().cursor()
    d = {}
    d["qr"], d["hv"] = cur.execute("""SELECT TOP 1 hv.MaTheTuQR, hv.MaHV FROM dbo.HOI_VIEN hv WHERE hv.TrangThaiThe = N'Hoạt động'
        AND EXISTS (SELECT 1 FROM dbo.DANG_KY_GOI d JOIN dbo.GOI_DICH_VU g ON g.MaGoi = d.MaGoi WHERE d.MaHV = hv.MaHV AND d.TrangThaiGoi = N'Hiệu lực' AND g.LoaiDichVu IN (N'Gym', N'Yoga') AND d.NgayKetThuc >= CAST(SYSDATETIME() AS DATE))
        AND NOT EXISTS (SELECT 1 FROM dbo.NHAT_KY_CHECKIN n WHERE n.MaHV = hv.MaHV AND n.ThoiGianRa IS NULL AND n.KetQuaXacThuc NOT IN (N'Từ chối', N'Vô hiệu')) ORDER BY hv.MaHV DESC""").fetchone()
    d["hd"] = cur.execute("SELECT TOP 1 MaHD FROM dbo.HOA_DON WHERE TrangThaiHD = N'Chờ thanh toán' ORDER BY MaHD").fetchone()[0]
    d["sdt"] = cur.execute("SELECT SDT FROM dbo.HOI_VIEN WHERE MaHV = 'HV040000'").fetchone()[0]
    ngay = date.today() + timedelta(days=1)
    d["dk"] = cur.execute("""SELECT TOP 1 d.MaDK FROM dbo.DANG_KY_GOI d JOIN dbo.GOI_DICH_VU g ON g.MaGoi = d.MaGoi
        WHERE g.LoaiDichVu = N'PT 1-1' AND d.TrangThaiGoi = N'Hiệu lực' AND d.SoBuoiPTConLai >= 3 AND d.NgayKetThuc >= ? ORDER BY d.MaDK DESC""", ngay).fetchone()[0]
    d["pt"] = cur.execute("SELECT TOP 1 h.MaNV FROM dbo.HUAN_LUYEN_VIEN h JOIN dbo.LICH_SU_CONG_TAC l ON l.MaNV = h.MaNV AND l.DenNgay IS NULL ORDER BY h.MaNV").fetchone()[0]
    dat = {int(r[0]) for r in cur.execute("SELECT DATEPART(HOUR, GioBatDau) FROM dbo.LICH_HEN_PT WHERE MaPT = ? AND NgayTap = ? AND TrangThaiLich <> N'Hủy'", d["pt"], ngay)}
    d["gio"] = next(h for h in range(8, 21) if h not in dat)           # khung giờ còn trống để chạy lại script nhiều lần
    # một buổi đã diễn ra, đang "Đã đặt", của PT đã điều chuyển, để minh họa hoàn thành đúng chi nhánh tại ngày tập
    r = cur.execute("""SELECT TOP 1 l.MaNV, DATEADD(DAY, -1, l.DenNgay), l.MaCN FROM dbo.LICH_SU_CONG_TAC l
                       WHERE l.DenNgay IS NOT NULL AND l.MaNV IN (SELECT MaNV FROM dbo.HUAN_LUYEN_VIEN) ORDER BY l.MaNV, l.TuNgay""").fetchone()
    dkh = cur.execute("""SELECT TOP 1 d.MaDK FROM dbo.DANG_KY_GOI d JOIN dbo.GOI_DICH_VU g ON g.MaGoi = d.MaGoi WHERE g.LoaiDichVu = N'PT 1-1' AND d.TrangThaiGoi = N'Hiệu lực' ORDER BY d.MaDK""").fetchone()[0]
    cur.execute("DELETE dbo.LICH_HEN_PT WHERE MaLichHen = 'LHDEMO0001'")
    cn_moi = cur.execute("SELECT MaCN FROM dbo.LICH_SU_CONG_TAC WHERE MaNV = ? AND DenNgay IS NULL", r[0]).fetchone()[0]
    cur.execute("""INSERT dbo.LICH_HEN_PT (MaLichHen, NgayTap, GioBatDau, GioKetThuc, ThoiDiemTao, TrangThaiLich, MaDK, MaPT, MaCNDay)
                   VALUES ('LHDEMO0001', ?, '09:00', '10:00', DATEADD(DAY, -2, CAST(? AS DATETIME2(0))), N'Đã đặt', ?, ?, ?)""", r[1], r[1], dkh, r[0], cn_moi)
    d["lh_demo"] = "LHDEMO0001"
    return d


def main():
    d = mau()
    env = dict(os.environ, FITLIFE_DB=DB, PYTHONIOENCODING="utf-8")
    code = ("import sys; from streamlit.web import cli; sys.argv=['streamlit','run','app_chung.py','--server.headless','true',"
            f"'--server.port','{PORT}','--browser.gatherUsageStats','false']; cli.main()")
    srv = subprocess.Popen([sys.executable, "-c", code], cwd=APP, env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    try:
        for _ in range(60):
            try:
                urllib.request.urlopen(f"http://localhost:{PORT}/_stcore/health", timeout=2)
                break
            except Exception:
                time.sleep(1)
        os.makedirs(OUT, exist_ok=True)
        with sync_playwright() as p:
            b = p.chromium.launch(channel="msedge", headless=True)
            pg = b.new_page(viewport={"width": 1300, "height": 900})
            pg.goto(f"http://localhost:{PORT}")
            pg.get_by_text("KB01-02 Check-in/out", exact=True).first.wait_for(timeout=40000)

            def vao(ten):
                pg.get_by_text(ten, exact=True).first.click()
                pg.wait_for_timeout(1200)

            def chup(ten):
                pg.wait_for_timeout(1500)
                pg.screenshot(path=os.path.join(OUT, ten + ".png"), full_page=True)
                print("da chup", ten)

            vao("KB01-02 Check-in/out")
            pg.get_by_label("Mã thẻ QR").fill(d["qr"]); pg.keyboard.press("Tab")
            pg.get_by_role("button", name="Check-in").click(); pg.wait_for_timeout(1500)
            pg.get_by_label("Mã hội viên để check-out").fill(d["hv"]); pg.keyboard.press("Tab")
            pg.get_by_role("button", name="Check-out").click(); chup("KB01_02_checkin_checkout")

            vao("KB03 Thanh toán")
            pg.get_by_label("Mã hóa đơn").fill(d["hd"]); pg.keyboard.press("Tab")
            pg.get_by_role("button", name="Thanh toán").click(); chup("KB03_thanh_toan")

            vao("KB04 Tra cứu hội viên")
            pg.get_by_label("Giá trị").fill(d["sdt"]); pg.keyboard.press("Tab")
            pg.get_by_role("button", name="Tìm").click(); chup("KB04_tra_cuu")

            vao("KB05 Đặt lịch PT")
            pg.get_by_label("Mã đăng ký gói PT (MaDK)").fill(d["dk"]); pg.keyboard.press("Tab")
            pg.get_by_label("Mã PT").fill(d["pt"]); pg.keyboard.press("Tab")
            pg.get_by_label("Giờ bắt đầu (buổi 60 phút)").click(); pg.keyboard.type(f"{d['gio']:02d}:00"); pg.keyboard.press("Enter")
            pg.get_by_role("button", name="Đặt lịch").click(); chup("KB05_dat_lich_thanh_cong")
            pg.get_by_role("button", name="Đặt lịch").click(); chup("KB05_dat_lich_trung_bi_chan")

            vao("KB06 Lịch của PT")
            pg.get_by_label("Mã PT").fill(d["pt"]); pg.keyboard.press("Tab")
            pg.get_by_role("button", name="Xem lịch").click(); chup("KB06_lich_cua_pt")

            vao("KB09 Hoàn thành / hủy buổi PT")
            pg.get_by_label("Mã lịch hẹn (MaLichHen)").fill(d["lh_demo"]); pg.keyboard.press("Tab")
            pg.get_by_role("button", name="Hoàn thành buổi").click(); chup("KB09_hoan_thanh_buoi")

            vao("KB07 Lấp đầy")
            pg.get_by_role("button", name="Xem báo cáo").click(); chup("KB07_lap_day")
            vao("KB08 Doanh thu")
            pg.get_by_role("button", name="Xem doanh thu").click(); chup("KB08_doanh_thu")
            vao("KB10 Hoa hồng PT")
            pg.get_by_role("button", name="Đối soát").click(); chup("KB10_hoa_hong")
            b.close()
    finally:
        srv.terminate()


if __name__ == "__main__":
    main()
