"""Khung chung gộp tất cả các trang của 10 kịch bản (KB01 đến KB10): check-in/out, thanh toán, tra cứu, đặt lịch PT,
lịch của PT, hoàn thành/hủy buổi, lấp đầy, doanh thu, hoa hồng. Mọi thao tác chỉ gọi stored procedure.
Chạy:  streamlit run app_chung.py   (đặt FITLIFE_DB nếu CSDL không tên FitLifeHub)."""
import streamlit as st

from pages_ngoc import render_doanh_thu, render_hoa_hong, render_lap_day
from pages_nhan import render_dat_lich, render_hoan_thanh, render_lich_pt
from pages_vuanh import render_checkin, render_thanh_toan, render_tra_cuu

st.set_page_config(page_title="FitLife Hub - GĐ2", layout="wide")
TRANG = {
    "KB01-02 Check-in/out": render_checkin,
    "KB03 Thanh toán": render_thanh_toan,
    "KB04 Tra cứu hội viên": render_tra_cuu,
    "KB05 Đặt lịch PT": render_dat_lich,
    "KB06 Lịch của PT": render_lich_pt,
    "KB09 Hoàn thành / hủy buổi PT": render_hoan_thanh,
    "KB07 Lấp đầy": render_lap_day,
    "KB08 Doanh thu": render_doanh_thu,
    "KB10 Hoa hồng PT": render_hoa_hong,
}
TRANG[st.sidebar.radio("Trang", list(TRANG))]()
