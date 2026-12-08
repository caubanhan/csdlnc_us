/* ============================================================================
   07_indexes_kb07_kb08_kb10.sql - index cho KB07, KB08, KB10 (chạy SAU 03_partition.sql và sau khi đo "trước")
   Mọi index ở đây không UNIQUE hoặc là filtered, nên tạo được trên bảng đã phân vùng (aligned) và không đụng PK.
   Truy vấn phải lặp lại ĐÚNG điều kiện của filtered index thì optimizer mới dùng được nó.
   ============================================================================ */
SET QUOTED_IDENTIFIER ON;
GO

/* KB08 - tìm các lần thanh toán thành công theo khoảng ngày (doanh thu ghi nhận theo ngày thanh toán).
   Filtered: chỉ các dòng "Thanh toán/Thành công" (bỏ Hoàn, thất bại) nên nhỏ hơn bảng. */
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_THANH_TOAN_ThoiGianTT_ThanhCong' AND object_id = OBJECT_ID(N'dbo.THANH_TOAN'))
    CREATE NONCLUSTERED INDEX IX_THANH_TOAN_ThoiGianTT_ThanhCong
        ON dbo.THANH_TOAN (ThoiGianTT) INCLUDE (MaHD, LanTT, SoTienTT)
        WHERE LoaiGiaoDich = N'Thanh toán' AND TrangThaiTT = N'Thành công';
GO

/* KB10 - đối soát hoa hồng theo tháng: chỉ cần các buổi "Đã hoàn thành" trong khoảng ngày, kèm PT/chi nhánh/tiền.
   Cùng bảng với index (MaPT, NgayTap) của KB06 (Nhân); hai index phục vụ hai truy vấn khác nhau, không trùng. */
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_LICH_HEN_PT_HoaHong_NgayTap' AND object_id = OBJECT_ID(N'dbo.LICH_HEN_PT'))
    CREATE NONCLUSTERED INDEX IX_LICH_HEN_PT_HoaHong_NgayTap
        ON dbo.LICH_HEN_PT (NgayTap) INCLUDE (MaPT, MaCNDay, TienHoaHongPT)
        WHERE TrangThaiLich = N'Đã hoàn thành';
GO

/* KB07 không cần index mới: khóa clustered (ThoiGianVao, MaCheckIn) đã phục vụ lọc theo tháng, và đọc bảng tổng hợp
   dùng khóa chính (MaCN, Ngay, KhungGio). LICH_SU_CONG_TAC đã có PK (MaNV, TuNgay) đúng như kế hoạch yêu cầu.

   -- Hoàn tác:
   -- DROP INDEX IX_THANH_TOAN_ThoiGianTT_ThanhCong ON dbo.THANH_TOAN;
   -- DROP INDEX IX_LICH_HEN_PT_HoaHong_NgayTap ON dbo.LICH_HEN_PT; */
