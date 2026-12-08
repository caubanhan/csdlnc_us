"""Ba trang của VĐ2 (KB05, KB06, KB09): đặt lịch PT (chống trùng), lịch của một PT, hoàn thành buổi + hủy lịch.
Chỉ gọi thủ tục (sp_DatLichPT, sp_LichCuaPT, sp_HoanThanhBuoiPT, sp_HuyLichPT), không nhúng SQL.
Chạy độc lập:  streamlit run pages_nhan.py   hoặc xem app_chung.py (gộp các trang)."""
from datetime import date, time, timedelta

import pandas as pd
import streamlit as st

from db import call_proc


def render_dat_lich():
    st.header("Đặt lịch PT 1-1 (KB05)")
    st.caption("Kiểm tra gói PT còn hiệu lực và còn buổi, PT có công tác ngày đó, giờ mở cửa, không trùng giờ của PT và của hội viên. "
               "Nếu hai người cùng đặt một khung giờ, chỉ một người thành công (khóa dòng + UNIQUE trong CSDL).")
    c1, c2 = st.columns(2)
    ma_dk = c1.text_input("Mã đăng ký gói PT (MaDK)", key="dl_dk")
    ma_pt = c2.text_input("Mã PT", key="dl_pt")
    c3, c4 = st.columns(2)
    ngay = c3.date_input("Ngày tập", date.today() + timedelta(days=1), key="dl_ngay")
    gio = c4.selectbox("Giờ bắt đầu (buổi 60 phút)", [time(h, 0) for h in range(5, 22)], format_func=lambda t: t.strftime("%H:%M"), key="dl_gio")
    if st.button("Đặt lịch") and ma_dk.strip() and ma_pt.strip():
        rows, ms = call_proc("sp_DatLichPT", (ma_dk.strip(), ma_pt.strip(), ngay, gio))
        r = rows[0] if rows else {}
        if r.get("KetQua") == "Thành công":
            st.success(f"Đã đặt lịch {r.get('MaLichHen')} tại chi nhánh {r.get('MaCNDay')} ({ms:.1f} ms)")
        else:
            st.error(f"{r.get('GhiChu') or 'Không đặt được'} ({ms:.1f} ms)")


def render_lich_pt():
    st.header("Lịch của một PT (KB06)")
    c1, c2, c3 = st.columns(3)
    ma_pt = c1.text_input("Mã PT", key="lp_pt")
    tu = c2.date_input("Từ ngày", date.today(), key="lp_tu")
    den = c3.date_input("Đến hết ngày", date.today() + timedelta(days=6), key="lp_den")
    if st.button("Xem lịch") and ma_pt.strip() and tu <= den:
        rows, ms = call_proc("sp_LichCuaPT", (ma_pt.strip(), tu, den))
        st.caption(f"{len(rows):,} buổi trong {ms:.1f} ms (không gồm lịch đã hủy)")
        if not rows:
            st.info("Không có buổi nào trong khoảng này.")
            return
        df = pd.DataFrame(rows)
        st.dataframe(df, width="stretch")
        st.bar_chart(df.groupby("NgayTap").size().rename("Số buổi"))


def render_hoan_thanh():
    st.header("Hoàn thành buổi PT, chốt hoa hồng (KB09) / Hủy lịch")
    st.caption("Chi nhánh dạy lấy theo lịch sử công tác của PT vào NGÀY TẬP (không phải chi nhánh hiện tại); "
               "hoa hồng = tỷ lệ của PT x giá một buổi của gói.")
    ma = st.text_input("Mã lịch hẹn (MaLichHen)", key="ht_ma")
    c1, c2 = st.columns(2)
    if c1.button("Hoàn thành buổi") and ma.strip():
        rows, ms = call_proc("sp_HoanThanhBuoiPT", (ma.strip(),))
        r = rows[0] if rows else {}
        if r.get("KetQua") == "Đã hoàn thành":
            st.success(f"Đã hoàn thành. Chi nhánh dạy {r.get('MaCNDay')}, hoa hồng {float(r.get('TienHoaHongPT')):,.0f} đ ({ms:.1f} ms)")
        else:
            st.error(r.get("GhiChu") or "Không thực hiện được")
    nguoi = c2.text_input("Người hủy", value="Lễ tân", key="ht_nguoi")
    ly_do = c2.text_input("Lý do hủy", key="ht_lydo")
    if c2.button("Hủy lịch") and ma.strip():
        rows, ms = call_proc("sp_HuyLichPT", (ma.strip(), nguoi, ly_do))
        r = rows[0] if rows else {}
        (st.success if r.get("KetQua") == "Đã hủy" else st.error)(f"{r.get('KetQua')} {r.get('GhiChu') or ''} ({ms:.1f} ms)")


if __name__ == "__main__":
    trang = st.sidebar.radio("Trang", ["Đặt lịch PT", "Lịch của PT", "Hoàn thành / hủy"])
    {"Đặt lịch PT": render_dat_lich, "Lịch của PT": render_lich_pt, "Hoàn thành / hủy": render_hoan_thanh}[trang]()
