"""Ba trang báo cáo (KB07, KB08, KB10): lấp đầy theo khung giờ, doanh thu theo tháng, đối soát hoa hồng PT.
Chỉ gọi thủ tục (sp_BaoCaoLapDay, sp_DoanhThuThang, sp_DoiSoatHoaHong), không nhúng SQL.
Chạy độc lập:  streamlit run pages_ngoc.py   hoặc xem app_chung.py (gộp cả sáu trang)."""
from datetime import date, timedelta

import pandas as pd
import streamlit as st

from db import call_proc


def _first_of_month(d: date) -> date:
    return date(d.year, d.month, 1)


def render_lap_day():
    st.header("Tỷ lệ lấp đầy ước tính (cận trên) theo khung giờ (KB07)")
    st.caption("Đọc từ bảng tổng hợp cho các ngày đã chốt; riêng hôm nay tính trực tiếp từ nhật ký check-in. "
               "Tỷ lệ = số lượt có mặt trong khung giờ / sức chứa chi nhánh (cận trên của số người đồng thời).")
    hom_nay = date.today()
    c1, c2, c3 = st.columns(3)
    tu = c1.date_input("Từ ngày", _first_of_month(hom_nay - timedelta(days=30)))
    den = c2.date_input("Đến hết ngày", hom_nay)
    cn = c3.text_input("Chi nhánh (để trống = tất cả)", value="CN01").strip() or None
    if st.button("Xem báo cáo") and tu <= den:
        rows, ms = call_proc("sp_BaoCaoLapDay", (tu, den + timedelta(days=1), cn))
        st.caption(f"{len(rows):,} dòng trong {ms:.1f} ms")
        if not rows:
            st.info("Không có dữ liệu trong khoảng này.")
            return
        df = pd.DataFrame(rows)
        df["TyLeLapDay"] = df["TyLeLapDay"].astype(float)
        theo_gio = df.groupby(["MaCN", "KhungGio"], as_index=False)["TyLeLapDay"].mean()
        st.subheader("Tỷ lệ lấp đầy ước tính (cận trên) trung bình theo khung giờ (%)")
        st.bar_chart(theo_gio.pivot(index="KhungGio", columns="MaCN", values="TyLeLapDay"))
        st.subheader("Chi tiết")
        st.dataframe(df, width='stretch')


def render_doanh_thu():
    st.header("Doanh thu theo tháng (KB08)")
    st.caption("Ghi nhận theo ngày thanh toán thành công; loại hóa đơn hủy. Đọc từ bảng tổng hợp do trigger cập nhật.")
    hom_nay = date.today()
    c1, c2, c3 = st.columns(3)
    tu = c1.date_input("Từ tháng", date(hom_nay.year - 1, hom_nay.month, 1), key="dt_tu")
    den = c2.date_input("Đến hết ngày", hom_nay, key="dt_den")
    cn = c3.text_input("Chi nhánh (để trống = toàn hệ thống)", value="", key="dt_cn").strip() or None
    if st.button("Xem doanh thu") and tu <= den:
        rows, ms = call_proc("sp_DoanhThuThang", (_first_of_month(tu), den + timedelta(days=1), cn))
        st.caption(f"{len(rows):,} dòng trong {ms:.1f} ms")
        if not rows:
            st.info("Không có doanh thu trong khoảng này.")
            return
        df = pd.DataFrame(rows)
        df["DoanhThu"] = df["DoanhThu"].astype(float)
        df["Thang"] = df["Nam"].astype(str) + "-" + df["Thang"].astype(str).str.zfill(2)
        st.subheader("Doanh thu theo tháng và loại (đồng)")
        st.bar_chart(df.groupby(["Thang", "LoaiDoanhThu"], as_index=False)["DoanhThu"]
                       .sum().pivot(index="Thang", columns="LoaiDoanhThu", values="DoanhThu"))
        st.subheader("So sánh giữa các chi nhánh")
        st.dataframe(df.groupby("MaCN", as_index=False)[["SoHoaDon", "DoanhThu"]].sum()
                       .sort_values("DoanhThu", ascending=False), width='stretch')


def render_hoa_hong():
    st.header("Đối soát hoa hồng PT theo tháng (KB10)")
    st.caption("Tính theo chi nhánh ĐÃ DẠY của từng buổi (MaCNDay), nên đúng cả với PT đã điều chuyển.")
    hom_nay = date.today()
    thang = st.date_input("Chọn một ngày trong tháng", _first_of_month(hom_nay) - timedelta(days=1), key="hh_thang")
    if st.button("Đối soát"):
        rows, ms = call_proc("sp_DoiSoatHoaHong", (_first_of_month(thang),))
        st.caption(f"{len(rows):,} dòng trong {ms:.1f} ms")
        if not rows:
            st.info("Không có buổi hoàn thành trong tháng này.")
            return
        df = pd.DataFrame(rows)
        df["TongHoaHong"] = df["TongHoaHong"].astype(float)
        st.subheader("Hoa hồng theo chi nhánh (đồng)")
        st.bar_chart(df.groupby("MaCN")["TongHoaHong"].sum())
        st.subheader("Chi tiết theo PT")
        st.dataframe(df, width='stretch')
        loi, _ = call_proc("sp_KiemTraChiNhanhDay", (_first_of_month(thang),))
        (st.success if not loi else st.error)(
            "Mọi buổi đều khớp lịch sử công tác." if not loi else f"{len(loi)} buổi có chi nhánh dạy không khớp lịch sử công tác.")


if __name__ == "__main__":
    trang = st.sidebar.radio("Trang", ["Lấp đầy", "Doanh thu", "Hoa hồng PT"])
    {"Lấp đầy": render_lap_day, "Doanh thu": render_doanh_thu, "Hoa hồng PT": render_hoa_hong}[trang]()
