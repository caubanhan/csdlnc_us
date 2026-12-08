/* ============================================================================
   FitLife Hub - GD2: lưu trữ nhật ký check-in theo tháng bằng ALTER TABLE ... SWITCH PARTITION
   Chạy sau 03_partition.sql và 08_procs_kb07_kb08_kb10.sql.
   Ý tưởng: tháng cũ được "chuyển" sang bảng lưu trữ cùng cấu trúc, cùng sơ đồ phân vùng, chỉ đổi siêu dữ liệu
   (không ghi lại dòng nào), nên gần như tức thì dù tháng đó có hàng trăm nghìn lượt.
   Bảng TONG_HOP_CHECKIN giữ nguyên, nên báo cáo lấp đầy (KB07) cho tháng đã lưu trữ vẫn đọc được.
   Lưu ý: sp_DoiSoatTongHopCheckin tính lại từ NHAT_KY_CHECKIN nên sẽ báo lệch cho tháng đã lưu trữ (chỉ đối soát tháng còn trong bảng chính).
   ============================================================================ */
SET QUOTED_IDENTIFIER ON;
GO
IF OBJECT_ID(N'dbo.NHAT_KY_CHECKIN_LUU_TRU') IS NULL
BEGIN
    CREATE TABLE dbo.NHAT_KY_CHECKIN_LUU_TRU (
        ThoiGianVao           DATETIME2(0)  NOT NULL,
        MaCheckIn             BIGINT        IDENTITY(1,1) NOT NULL,
        ThoiGianRa            DATETIME2(0)  NULL,
        KhuVucSuDung          NVARCHAR(100) NULL,
        PhuongThucGhiNhan     NVARCHAR(30)  NOT NULL,
        KetQuaXacThuc         NVARCHAR(30)  NOT NULL,
        LyDoTuChoiHoacXacNhan NVARCHAR(255) NULL,
        MaHV                  VARCHAR(20)   NOT NULL,
        MaDK                  VARCHAR(30)   NULL,
        MaCN                  VARCHAR(20)   NOT NULL,
        MaThietBi             VARCHAR(30)   NULL,
        MaNVXacNhan           VARCHAR(20)   NULL
    ) ON PS_NhatKyCheckin_Thang (ThoiGianVao);
    ALTER TABLE dbo.NHAT_KY_CHECKIN_LUU_TRU ADD CONSTRAINT PK_NHAT_KY_CHECKIN_LUU_TRU
        PRIMARY KEY CLUSTERED (ThoiGianVao, MaCheckIn) ON PS_NhatKyCheckin_Thang (ThoiGianVao);
    CREATE INDEX IX_NHAT_KY_CHECKIN_Mo_MaHV ON dbo.NHAT_KY_CHECKIN_LUU_TRU (MaHV) INCLUDE (MaCN)
        WHERE ThoiGianRa IS NULL AND KetQuaXacThuc <> N'Từ chối' AND KetQuaXacThuc <> N'Vô hiệu'
        ON PS_NhatKyCheckin_Thang (ThoiGianVao);
    CREATE INDEX IX_NHAT_KY_CHECKIN_Mo_MaCN ON dbo.NHAT_KY_CHECKIN_LUU_TRU (MaCN) INCLUDE (MaHV)
        WHERE ThoiGianRa IS NULL AND KetQuaXacThuc <> N'Từ chối' AND KetQuaXacThuc <> N'Vô hiệu'
        ON PS_NhatKyCheckin_Thang (ThoiGianVao);
    -- SWITCH ngược (khôi phục) yêu cầu bảng nguồn có cùng khóa ngoại với bảng đích; thêm cả CHECK để dữ liệu luôn hợp lệ.
    ALTER TABLE dbo.NHAT_KY_CHECKIN_LUU_TRU ADD
        CONSTRAINT FK_NKCI_HV_LT   FOREIGN KEY (MaHV)        REFERENCES dbo.HOI_VIEN (MaHV),
        CONSTRAINT FK_NKCI_DKGOI_LT FOREIGN KEY (MaDK)       REFERENCES dbo.DANG_KY_GOI (MaDK),
        CONSTRAINT FK_NKCI_CN_LT   FOREIGN KEY (MaCN)        REFERENCES dbo.CHI_NHANH (MaCN),
        CONSTRAINT FK_NKCI_TBC_LT  FOREIGN KEY (MaThietBi)   REFERENCES dbo.THIET_BI_CUA (MaThietBi),
        CONSTRAINT FK_NKCI_NVXN_LT FOREIGN KEY (MaNVXacNhan) REFERENCES dbo.NHAN_VIEN (MaNV),
        CONSTRAINT CK_NKCI_PHUONGTHUC_LT CHECK (PhuongThucGhiNhan IN (N'Thủ công', N'Tự động')),
        CONSTRAINT CK_NKCI_KETQUA_LT CHECK (KetQuaXacThuc IN (N'Hợp lệ', N'Thủ công', N'Từ chối', N'Vô hiệu')),
        CONSTRAINT CK_NKCI_THOIGIANRA_LT CHECK (ThoiGianRa IS NULL
            OR (KetQuaXacThuc = N'Vô hiệu' AND ThoiGianRa = ThoiGianVao) OR (KetQuaXacThuc <> N'Vô hiệu' AND ThoiGianRa > ThoiGianVao)),
        CONSTRAINT CK_NKCI_THUCONG_LT CHECK (PhuongThucGhiNhan <> N'Thủ công' OR (MaNVXacNhan IS NOT NULL AND LyDoTuChoiHoacXacNhan IS NOT NULL));
END;
GO

/* Chuyển một tháng (ngày đầu tháng) sang bảng lưu trữ. Chỉ cho tháng cũ hơn @GiuLaiThang tháng, đã có số liệu tổng hợp,
   và không còn lượt đang mở. Trả về số dòng đã chuyển. */
CREATE OR ALTER PROCEDURE dbo.sp_LuuTruThangCheckin
    @Thang DATE,
    @GiuLaiThang INT = 12
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF DAY(@Thang) <> 1 THROW 50020, N'@Thang phải là ngày đầu tháng', 1;
    IF @Thang >= DATEADD(MONTH, -@GiuLaiThang, DATEFROMPARTS(YEAR(SYSDATETIME()), MONTH(SYSDATETIME()), 1))
        THROW 50021, N'Tháng này còn trong thời hạn phải giữ ở bảng chính', 1;

    DECLARE @P INT = $PARTITION.PF_NhatKyCheckin_Thang(CAST(@Thang AS DATETIME2(0)));
    DECLARE @Den DATE = DATEADD(MONTH, 1, @Thang);
    IF NOT EXISTS (SELECT 1 FROM dbo.TONG_HOP_CHECKIN WHERE Ngay >= @Thang AND Ngay < @Den)
        THROW 50022, N'Tháng chưa có số liệu tổng hợp (chạy sp_NapTongHopCheckin trước), lưu trữ sẽ làm mất báo cáo', 1;
    IF EXISTS (SELECT 1 FROM dbo.NHAT_KY_CHECKIN WHERE ThoiGianVao >= @Thang AND ThoiGianVao < @Den AND ThoiGianRa IS NULL
                 AND KetQuaXacThuc NOT IN (N'Từ chối', N'Vô hiệu'))
        THROW 50023, N'Còn lượt đang mở trong tháng này', 1;
    IF EXISTS (SELECT 1 FROM dbo.NHAT_KY_CHECKIN_LUU_TRU WHERE ThoiGianVao >= @Thang AND ThoiGianVao < @Den)
        THROW 50024, N'Bảng lưu trữ đã có dữ liệu của tháng này', 1;

    DECLARE @So BIGINT = (SELECT COUNT_BIG(*) FROM dbo.NHAT_KY_CHECKIN WHERE ThoiGianVao >= @Thang AND ThoiGianVao < @Den);
    ALTER TABLE dbo.NHAT_KY_CHECKIN SWITCH PARTITION @P TO dbo.NHAT_KY_CHECKIN_LUU_TRU PARTITION @P;
    SELECT @So AS SoDongDaChuyen, @P AS PhanVung;
END;
GO

/* Chuyển ngược một tháng từ bảng lưu trữ về bảng chính (cần phân vùng đích đang trống). */
CREATE OR ALTER PROCEDURE dbo.sp_KhoiPhucThangCheckin
    @Thang DATE
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    IF DAY(@Thang) <> 1 THROW 50020, N'@Thang phải là ngày đầu tháng', 1;
    DECLARE @P INT = $PARTITION.PF_NhatKyCheckin_Thang(CAST(@Thang AS DATETIME2(0)));
    DECLARE @Den DATE = DATEADD(MONTH, 1, @Thang);
    IF EXISTS (SELECT 1 FROM dbo.NHAT_KY_CHECKIN WHERE ThoiGianVao >= @Thang AND ThoiGianVao < @Den)
        THROW 50025, N'Bảng chính đã có dữ liệu của tháng này', 1;
    DECLARE @So BIGINT = (SELECT COUNT_BIG(*) FROM dbo.NHAT_KY_CHECKIN_LUU_TRU WHERE ThoiGianVao >= @Thang AND ThoiGianVao < @Den);
    ALTER TABLE dbo.NHAT_KY_CHECKIN_LUU_TRU SWITCH PARTITION @P TO dbo.NHAT_KY_CHECKIN PARTITION @P;
    SELECT @So AS SoDongDaChuyen, @P AS PhanVung;
END;
GO
