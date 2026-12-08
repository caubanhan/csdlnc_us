/* ============================================================================
   08_procs_kb07_kb08_kb10.sql - bản "SAU" của KB07, KB08, KB10: bảng tổng hợp + trigger + thủ tục đọc
   Cần có: 06_baseline (hàm fn_LapDayTuNhatKy dùng để nạp), 07_indexes. Định nghĩa số liệu: xem đầu 06.
   ============================================================================ */
SET QUOTED_IDENTIFIER ON;
GO

/* ---- KB07: nạp lại TONG_HOP_CHECKIN cho khoảng [@Tu, @Den). Chạy sau khi đóng lượt cuối ngày (sp_TuDongDongLuot),
        mỗi đêm cho ngày hôm qua; chạy lại cùng khoảng cho kết quả giống hệt (xóa rồi chèn trong một transaction). ---- */
CREATE OR ALTER PROCEDURE dbo.sp_NapTongHopCheckin
    @Tu  DATE,
    @Den DATE
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @Now DATETIME2(0) = SYSDATETIME();
    BEGIN TRAN;
    DELETE FROM dbo.TONG_HOP_CHECKIN WHERE Ngay >= @Tu AND Ngay < @Den;
    INSERT INTO dbo.TONG_HOP_CHECKIN (MaCN, Ngay, KhungGio, SoLuotCheckin, SoLuotDangTapToiDa)
    SELECT f.MaCN, f.Ngay,
           RIGHT('0' + CAST(f.Gio AS VARCHAR(2)), 2) + ':00-' + RIGHT('0' + CAST(f.Gio + 1 AS VARCHAR(2)), 2) + ':00',
           f.SoLuotCheckin, f.SoCoMat
    FROM dbo.fn_LapDayTuNhatKy(@Tu, @Den, NULL, @Now) f;
    DECLARE @So INT = @@ROWCOUNT;
    COMMIT TRAN;
    SELECT @So AS SoDongTongHop;
END;
GO

/* ---- KB07: báo cáo lấp đầy. Ngày đã chốt đọc từ TONG_HOP_CHECKIN; hôm nay (chưa chốt) tính trực tiếp từ nhật ký
        (một ngày, ~vài chục nghìn dòng, seek theo ThoiGianVao). ---- */
CREATE OR ALTER PROCEDURE dbo.sp_BaoCaoLapDay
    @Tu   DATE,                 -- gồm
    @Den  DATE,                 -- không gồm
    @MaCN VARCHAR(20) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Hom DATE = CAST(SYSDATETIME() AS DATE);
    DECLARE @DenDaChot DATE = CASE WHEN @Den < @Hom THEN @Den ELSE @Hom END;
    DECLARE @Now DATETIME2(0) = SYSDATETIME();

    SELECT r.MaCN, r.Ngay, r.KhungGio, r.SoLuotCheckin, r.SoLuotDangTapToiDa,
           CAST(100.0 * r.SoLuotDangTapToiDa / c.SucChua AS DECIMAL(6,1)) AS TyLeLapDay
    FROM (SELECT t.MaCN, t.Ngay, t.KhungGio, t.SoLuotCheckin, t.SoLuotDangTapToiDa
          FROM dbo.TONG_HOP_CHECKIN t
          WHERE t.Ngay >= @Tu AND t.Ngay < @DenDaChot AND (@MaCN IS NULL OR t.MaCN = @MaCN)
          UNION ALL
          SELECT f.MaCN, f.Ngay,
                 RIGHT('0' + CAST(f.Gio AS VARCHAR(2)), 2) + ':00-' + RIGHT('0' + CAST(f.Gio + 1 AS VARCHAR(2)), 2) + ':00',
                 f.SoLuotCheckin, f.SoCoMat
          FROM dbo.fn_LapDayTuNhatKy(CASE WHEN @Tu > @Hom THEN @Tu ELSE @Hom END, @Den, @MaCN, @Now) f
          WHERE @Den > @Hom) r
    JOIN dbo.CHI_NHANH c ON c.MaCN = r.MaCN
    ORDER BY r.MaCN, r.Ngay, r.KhungGio;
END;
GO

/* ---- KB08: nạp lại TONG_HOP_DOANH_THU cho khoảng ngày thanh toán [@Tu, @Den) bằng index trên THANH_TOAN.
        Không deadlock với thanh toán đang chạy: (1) tính TRƯỚC vào bảng tạm, không giữ khóa nào trên bảng tổng hợp
        trong lúc đọc HOA_DON/THANH_TOAN (thanh toán khóa theo thứ tự HOA_DON -> tổng hợp, nên nạp không được
        đi ngược thứ tự); (2) giao dịch ghi chỉ chạm bảng tổng hợp và rất ngắn.
        Hôm nay do trigger giữ theo thời gian thực: mặc định @Den bị cắt về đầu hôm nay, vì một thanh toán xong giữa lúc
        tính và lúc ghi sẽ bị ghi đè (mất cập nhật). @BaoGomHomNay = 1 chỉ dùng khi KHÔNG có thanh toán (nạp ban đầu). ---- */
CREATE OR ALTER PROCEDURE dbo.sp_NapTongHopDoanhThu
    @Tu  DATE,
    @Den DATE,
    @BaoGomHomNay BIT = 0
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF @BaoGomHomNay = 0 AND @Den > CAST(SYSDATETIME() AS DATE) SET @Den = CAST(SYSDATETIME() AS DATE);

    CREATE TABLE #Moi (MaCN VARCHAR(20) NOT NULL, Ngay DATE NOT NULL, Loai NVARCHAR(30) NOT NULL,
                       SoHoaDon INT NOT NULL, DoanhThu DECIMAL(18,2) NOT NULL);
    INSERT INTO #Moi (MaCN, Ngay, Loai, SoHoaDon, DoanhThu)
    SELECT x.MaCNLap, x.Ngay, v.Loai, COUNT(*), SUM(v.SoTien)
    FROM (SELECT hd.MaCNLap, CAST(tt.ThoiGianTT AS DATE) AS Ngay, hd.TongThanhToan,
                 ISNULL(sp.PhanSP, 0) AS PhanSP
          FROM dbo.THANH_TOAN tt
          JOIN dbo.HOA_DON hd ON hd.MaHD = tt.MaHD AND hd.TrangThaiHD = N'Đã thanh toán'
          OUTER APPLY (SELECT SUM(c.SoLuong * c.DonGiaBan) AS PhanSP FROM dbo.CHI_TIET_BAN_SP c WHERE c.MaHD = hd.MaHD) sp
          WHERE tt.LoaiGiaoDich = N'Thanh toán' AND tt.TrangThaiTT = N'Thành công'
            AND tt.ThoiGianTT >= @Tu AND tt.ThoiGianTT < @Den
            AND NOT EXISTS (SELECT 1 FROM dbo.THANH_TOAN t2          -- chỉ lần thanh toán thành công MUỘN NHẤT (cùng thời điểm: LanTT lớn hơn)
                            WHERE t2.MaHD = tt.MaHD AND t2.LoaiGiaoDich = N'Thanh toán' AND t2.TrangThaiTT = N'Thành công'
                              AND (t2.ThoiGianTT > tt.ThoiGianTT OR (t2.ThoiGianTT = tt.ThoiGianTT AND t2.LanTT > tt.LanTT)))) x
    CROSS APPLY (VALUES (N'Gói', x.TongThanhToan - x.PhanSP), (N'Sản phẩm', x.PhanSP)) v(Loai, SoTien)
    WHERE v.SoTien > 0
    GROUP BY x.MaCNLap, x.Ngay, v.Loai;

    DECLARE @So INT = @@ROWCOUNT;
    BEGIN TRAN;
    DELETE FROM dbo.TONG_HOP_DOANH_THU WHERE Ngay >= @Tu AND Ngay < @Den;
    INSERT INTO dbo.TONG_HOP_DOANH_THU (MaCN, Ngay, LoaiDoanhThu, SoHoaDon, DoanhThu)
    SELECT MaCN, Ngay, Loai, SoHoaDon, DoanhThu FROM #Moi;
    COMMIT TRAN;
    SELECT @So AS SoDongTongHop;
END;
GO

/* ---- KB08: giữ TONG_HOP_DOANH_THU đúng theo thời gian thực. Chỉ phản ứng khi TrangThaiHD đổi vào/ra 'Đã thanh toán'
        (thanh toán xong, hoặc hủy hóa đơn đã thanh toán). Hóa đơn tạo thẳng ở trạng thái 'Đã thanh toán' (INSERT) không
        đi qua trigger này: đường chuẩn là Chờ thanh toán -> Đã thanh toán (sp_ThanhToanHoaDon) hoặc nạp lại bằng
        sp_NapTongHopDoanhThu. THANH_TOAN phải được ghi TRƯỚC khi đổi trạng thái (sp_ThanhToanHoaDon đã làm vậy). ---- */
CREATE OR ALTER TRIGGER dbo.TR_HOA_DON_TongHopDoanhThu
ON dbo.HOA_DON
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT UPDATE(TrangThaiHD) RETURN;

    DECLARE @Delta TABLE (MaCN VARCHAR(20) NOT NULL, Ngay DATE NOT NULL, Loai NVARCHAR(30) NOT NULL,
                          DSoHD INT NOT NULL, DTien DECIMAL(18,2) NOT NULL, PRIMARY KEY (MaCN, Ngay, Loai));

    INSERT INTO @Delta (MaCN, Ngay, Loai, DSoHD, DTien)
    SELECT o.MaCNLap, o.Ngay, v.Loai, SUM(o.Dau), SUM(o.Dau * v.SoTien)
    FROM (SELECT i.MaHD, i.MaCNLap, i.TongThanhToan,
                 (CASE WHEN i.TrangThaiHD = N'Đã thanh toán' THEN 1 ELSE 0 END)
               - (CASE WHEN d.TrangThaiHD = N'Đã thanh toán' THEN 1 ELSE 0 END) AS Dau,
                 ISNULL(CAST((SELECT MAX(tt.ThoiGianTT) FROM dbo.THANH_TOAN tt
                              WHERE tt.MaHD = i.MaHD AND tt.LoaiGiaoDich = N'Thanh toán' AND tt.TrangThaiTT = N'Thành công') AS DATE),
                        CAST(SYSDATETIME() AS DATE)) AS Ngay,
                 ISNULL((SELECT SUM(c.SoLuong * c.DonGiaBan) FROM dbo.CHI_TIET_BAN_SP c WHERE c.MaHD = i.MaHD), 0) AS PhanSP
          FROM inserted i JOIN deleted d ON d.MaHD = i.MaHD
          WHERE (i.TrangThaiHD = N'Đã thanh toán' AND d.TrangThaiHD <> N'Đã thanh toán')
             OR (i.TrangThaiHD <> N'Đã thanh toán' AND d.TrangThaiHD = N'Đã thanh toán')) o
    CROSS APPLY (VALUES (N'Gói', o.TongThanhToan - o.PhanSP), (N'Sản phẩm', o.PhanSP)) v(Loai, SoTien)
    WHERE v.SoTien > 0
    GROUP BY o.MaCNLap, o.Ngay, v.Loai;

    IF NOT EXISTS (SELECT 1 FROM @Delta) RETURN;

    MERGE dbo.TONG_HOP_DOANH_THU WITH (HOLDLOCK) AS t
    USING @Delta AS s ON t.MaCN = s.MaCN AND t.Ngay = s.Ngay AND t.LoaiDoanhThu = s.Loai
    WHEN MATCHED THEN UPDATE SET SoHoaDon = t.SoHoaDon + s.DSoHD, DoanhThu = t.DoanhThu + s.DTien
    WHEN NOT MATCHED THEN INSERT (MaCN, Ngay, LoaiDoanhThu, SoHoaDon, DoanhThu) VALUES (s.MaCN, s.Ngay, s.Loai, s.DSoHD, s.DTien);
END;
GO

/* ---- KB08: doanh thu theo tháng, đọc từ bảng tổng hợp ---- */
CREATE OR ALTER PROCEDURE dbo.sp_DoanhThuThang
    @Tu   DATE,
    @Den  DATE,
    @MaCN VARCHAR(20) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SELECT YEAR(Ngay) AS Nam, MONTH(Ngay) AS Thang, MaCN, LoaiDoanhThu,
           SUM(SoHoaDon) AS SoHoaDon, SUM(DoanhThu) AS DoanhThu
    FROM dbo.TONG_HOP_DOANH_THU
    WHERE Ngay >= @Tu AND Ngay < @Den AND (@MaCN IS NULL OR MaCN = @MaCN)
    GROUP BY YEAR(Ngay), MONTH(Ngay), MaCN, LoaiDoanhThu
    ORDER BY Nam, Thang, MaCN, LoaiDoanhThu;
END;
GO

/* ---- KB10: đối soát hoa hồng theo chi nhánh ĐÃ DẠY (MaCNDay chốt lúc hoàn thành buổi), đúng cả khi PT điều chuyển ---- */
CREATE OR ALTER PROCEDURE dbo.sp_DoiSoatHoaHong
    @Thang DATE                 -- ngày đầu tháng
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Den DATE = DATEADD(MONTH, 1, @Thang);
    SELECT l.MaCNDay AS MaCN, l.MaPT, COUNT(*) AS SoBuoi, SUM(l.TienHoaHongPT) AS TongHoaHong
    FROM dbo.LICH_HEN_PT l
    WHERE l.TrangThaiLich = N'Đã hoàn thành' AND l.NgayTap >= @Thang AND l.NgayTap < @Den
    GROUP BY l.MaCNDay, l.MaPT
    ORDER BY l.MaCNDay, l.MaPT;
END;
GO

/* ---- KB10: kiểm tra MaCNDay của buổi đã dạy khớp lịch sử công tác tại ngày tập (kỳ vọng 0 dòng) ---- */
CREATE OR ALTER PROCEDURE dbo.sp_KiemTraChiNhanhDay
    @Thang DATE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Den DATE = DATEADD(MONTH, 1, @Thang);
    SELECT l.MaLichHen, l.MaPT, l.NgayTap, l.MaCNDay
    FROM dbo.LICH_HEN_PT l
    WHERE l.NgayTap >= @Thang AND l.NgayTap < @Den AND l.TrangThaiLich = N'Đã hoàn thành'
      AND NOT EXISTS (SELECT 1 FROM dbo.LICH_SU_CONG_TAC s
                      WHERE s.MaNV = l.MaPT AND s.MaCN = l.MaCNDay AND s.TuNgay <= l.NgayTap
                        AND (s.DenNgay IS NULL OR s.DenNgay >= l.NgayTap));
END;
GO

/* ---- Đối soát bảng tổng hợp với dữ liệu gốc (trigger chỉ theo dõi đổi TrangThaiHD; sửa THANH_TOAN, số tiền hóa đơn hay dòng
        sản phẩm của hóa đơn ĐÃ thanh toán không được trigger bắt. Quy tắc nghiệp vụ: hóa đơn đã thanh toán không sửa tiền;
        mọi điều chỉnh đi qua hủy + lập hóa đơn mới. Thủ tục này là lưới an toàn: chạy mỗi đêm, kỳ vọng 0 dòng.) ---- */
CREATE OR ALTER PROCEDURE dbo.sp_DoiSoatTongHopDoanhThu
    @Tu  DATE,
    @Den DATE
AS
BEGIN
    SET NOCOUNT ON;
    SELECT COALESCE(s.MaCN, f.MaCN) AS MaCN, COALESCE(s.Ngay, f.Ngay) AS Ngay, COALESCE(s.LoaiDoanhThu, f.LoaiDoanhThu) AS Loai,
           s.SoHoaDon AS SoHD_TongHop, f.SoHoaDon AS SoHD_TinhLai, s.DoanhThu AS Tien_TongHop, f.DoanhThu AS Tien_TinhLai
    FROM (SELECT * FROM dbo.TONG_HOP_DOANH_THU WHERE Ngay >= @Tu AND Ngay < @Den) s
    FULL JOIN dbo.fn_DoanhThuNgayTuHoaDon(@Tu, @Den, NULL) f
           ON f.MaCN = s.MaCN AND f.Ngay = s.Ngay AND f.LoaiDoanhThu = s.LoaiDoanhThu
    WHERE ISNULL(s.SoHoaDon, 0) <> ISNULL(f.SoHoaDon, 0) OR ISNULL(s.DoanhThu, 0) <> ISNULL(f.DoanhThu, 0);
END;
GO

CREATE OR ALTER PROCEDURE dbo.sp_DoiSoatTongHopCheckin
    @Tu  DATE,
    @Den DATE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Now DATETIME2(0) = SYSDATETIME();
    SELECT COALESCE(s.MaCN, f.MaCN) AS MaCN, COALESCE(s.Ngay, f.Ngay) AS Ngay, COALESCE(s.KhungGio, f.KhungGio) AS KhungGio,
           s.SoLuotCheckin AS Luot_TongHop, f.SoLuotCheckin AS Luot_TinhLai, s.SoLuotDangTapToiDa AS CoMat_TongHop, f.SoCoMat AS CoMat_TinhLai
    FROM (SELECT * FROM dbo.TONG_HOP_CHECKIN WHERE Ngay >= @Tu AND Ngay < @Den) s
    FULL JOIN (SELECT MaCN, Ngay, SoLuotCheckin, SoCoMat,
                      RIGHT('0' + CAST(Gio AS VARCHAR(2)), 2) + ':00-' + RIGHT('0' + CAST(Gio + 1 AS VARCHAR(2)), 2) + ':00' AS KhungGio
               FROM dbo.fn_LapDayTuNhatKy(@Tu, @Den, NULL, @Now)) f
           ON f.MaCN = s.MaCN AND f.Ngay = s.Ngay AND f.KhungGio = s.KhungGio
    WHERE ISNULL(s.SoLuotCheckin, 0) <> ISNULL(f.SoLuotCheckin, 0) OR ISNULL(s.SoLuotDangTapToiDa, 0) <> ISNULL(f.SoCoMat, 0);
END;
GO
