/* ============================================================================
   FitLife Hub - GD2: VĐ2 (chống trùng lịch PT, giao dịch đồng thời) + VĐ5 (hoa hồng theo chi nhánh dạy)
   File: 10_baseline_kb05_kb06_kb09.sql   (KB05, KB06, KB09)  -  BẢN CHƯA TỐI ƯU, chỉ để đo "trước"/chứng minh lỗi.
   Cố ý làm theo cách ngây thơ: kiểm tra trùng bằng IF EXISTS rồi mới INSERT, không transaction, không khóa,
   trừ buổi không điều kiện; hoàn thành buổi gán chi nhánh HIỆN TẠI của PT thay vì chi nhánh tại ngày tập.
   Tham số @DoTreMs chỉ để mô phỏng độ trễ giữa "kiểm tra" và "ghi" khi demo lỗi (0 = không chờ).
   ============================================================================ */
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE dbo.sp_DatLichPT_base
    @MaDK       VARCHAR(30),
    @MaPT       VARCHAR(20),
    @NgayTap    DATE,
    @GioBatDau  TIME(0),
    @ThoiDiem   DATETIME2(0) = NULL,
    @DoTreMs    INT = 0
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Now DATETIME2(0) = ISNULL(@ThoiDiem, SYSDATETIME());
    DECLARE @GioKetThuc TIME(0) = DATEADD(HOUR, 1, @GioBatDau);
    DECLARE @MaCN VARCHAR(20) = (SELECT TOP 1 MaCN FROM dbo.LICH_SU_CONG_TAC WHERE MaNV = @MaPT AND DenNgay IS NULL);

    IF @MaCN IS NULL BEGIN SELECT N'Lỗi' AS KetQua, N'PT không còn công tác' AS GhiChu, CAST(NULL AS VARCHAR(30)) AS MaLichHen; RETURN; END;

    IF EXISTS (SELECT 1 FROM dbo.LICH_HEN_PT
               WHERE MaPT = @MaPT AND NgayTap = @NgayTap AND TrangThaiLich <> N'Hủy'
                 AND GioBatDau < @GioKetThuc AND GioKetThuc > @GioBatDau)
    BEGIN SELECT N'Lỗi' AS KetQua, N'PT đã có lịch trong khung giờ này' AS GhiChu, CAST(NULL AS VARCHAR(30)) AS MaLichHen; RETURN; END;

    IF @DoTreMs > 0
    BEGIN
        DECLARE @d CHAR(12) = '00:00:' + RIGHT('0' + CAST(@DoTreMs / 1000 AS VARCHAR(2)), 2) + '.' + RIGHT('000' + CAST(@DoTreMs % 1000 AS VARCHAR(3)), 3);
        WAITFOR DELAY @d;
    END;

    DECLARE @Ma VARCHAR(30) = 'LB' + RIGHT('00000000' + CAST(ABS(CHECKSUM(NEWID())) AS VARCHAR(10)), 8);
    INSERT INTO dbo.LICH_HEN_PT (MaLichHen, NgayTap, GioBatDau, GioKetThuc, ThoiDiemTao, TrangThaiLich, MaDK, MaPT, MaCNDay)
    VALUES (@Ma, @NgayTap, @GioBatDau, @GioKetThuc, @Now, N'Đã đặt', @MaDK, @MaPT, @MaCN);

    UPDATE dbo.DANG_KY_GOI SET SoBuoiPTConLai = SoBuoiPTConLai - 1 WHERE MaDK = @MaDK;   -- không kiểm tra điều kiện
    SELECT N'Thành công' AS KetQua, CAST(NULL AS NVARCHAR(200)) AS GhiChu, @Ma AS MaLichHen;
END;
GO

/* KB06 - lịch của một PT trong khoảng ngày (không có index riêng theo PT) */
CREATE OR ALTER PROCEDURE dbo.sp_LichCuaPT_base
    @MaPT VARCHAR(20),
    @Tu   DATE,
    @Den  DATE            -- hết ngày @Den (bao gồm)
AS
BEGIN
    SET NOCOUNT ON;
    SELECT l.MaLichHen, l.NgayTap, l.GioBatDau, l.GioKetThuc, l.TrangThaiLich, l.MaCNDay, hv.MaHV, hv.HoTen
    FROM dbo.LICH_HEN_PT l
    JOIN dbo.DANG_KY_GOI d ON d.MaDK = l.MaDK
    JOIN dbo.HOI_VIEN hv ON hv.MaHV = d.MaHV
    WHERE l.MaPT = @MaPT AND l.NgayTap >= @Tu AND l.NgayTap <= @Den AND l.TrangThaiLich <> N'Hủy'
    ORDER BY l.NgayTap, l.GioBatDau;
END;
GO

/* KB09 - hoàn thành buổi, chốt hoa hồng: chi nhánh = chi nhánh HIỆN TẠI của PT (sai khi PT đã điều chuyển sau buổi tập) */
CREATE OR ALTER PROCEDURE dbo.sp_HoanThanhBuoiPT_base
    @MaLichHen VARCHAR(30),
    @ThoiDiem  DATETIME2(0) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @MaPT VARCHAR(20), @MaDK VARCHAR(30), @TrangThai NVARCHAR(30);
    SELECT @MaPT = MaPT, @MaDK = MaDK, @TrangThai = TrangThaiLich FROM dbo.LICH_HEN_PT WHERE MaLichHen = @MaLichHen;
    IF @TrangThai IS NULL OR @TrangThai <> N'Đã đặt' BEGIN SELECT N'Lỗi' AS KetQua, N'Lịch không ở trạng thái Đã đặt' AS GhiChu; RETURN; END;

    DECLARE @CN VARCHAR(20) = (SELECT TOP 1 MaCN FROM dbo.LICH_SU_CONG_TAC WHERE MaNV = @MaPT AND DenNgay IS NULL);
    DECLARE @Rate DECIMAL(5,4) = (SELECT TyLeHoaHongMacDinh FROM dbo.HUAN_LUYEN_VIEN WHERE MaNV = @MaPT);
    DECLARE @GiaBuoi DECIMAL(18,2) = (SELECT (d.DonGiaBan - d.GiamGiaRieng) / g.TongBuoiPT
                                      FROM dbo.DANG_KY_GOI d JOIN dbo.GOI_DICH_VU g ON g.MaGoi = d.MaGoi WHERE d.MaDK = @MaDK);
    UPDATE dbo.LICH_HEN_PT
    SET TrangThaiLich = N'Đã hoàn thành', MaCNDay = @CN, TyLeHoaHongChot = @Rate, TienHoaHongPT = ROUND(@GiaBuoi * @Rate, 2)
    WHERE MaLichHen = @MaLichHen;
    SELECT N'Đã hoàn thành' AS KetQua, @CN AS MaCNDay;
END;
GO
