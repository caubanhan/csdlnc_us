SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

DECLARE @sqlToPrimary NVARCHAR(MAX) = N'';

SELECT @sqlToPrimary = @sqlToPrimary +
    N'CREATE ' +
    CASE WHEN i.is_unique = 1 THEN N'UNIQUE ' ELSE N'' END +
    N'NONCLUSTERED INDEX ' + QUOTENAME(i.name) +
    N' ON dbo.NHAT_KY_CHECKIN (' + cols.KeyCols + N')' +
    CASE WHEN cols.IncCols IS NOT NULL THEN N' INCLUDE (' + cols.IncCols + N')' ELSE N'' END +
    CASE WHEN i.has_filter = 1 THEN N' WHERE ' + i.filter_definition ELSE N'' END +
    N' WITH (DROP_EXISTING = ON) ON [PRIMARY];' + CHAR(10)
FROM sys.indexes i
JOIN sys.partition_schemes ps ON i.data_space_id = ps.data_space_id
CROSS APPLY (
    SELECT
        STRING_AGG(CASE WHEN ic.key_ordinal > 0 THEN QUOTENAME(c.name) + CASE WHEN ic.is_descending_key = 1 THEN N' DESC' ELSE N' ASC' END END, N', ') WITHIN GROUP (ORDER BY ic.key_ordinal) AS KeyCols,
        STRING_AGG(CASE WHEN ic.is_included_column = 1 THEN QUOTENAME(c.name) END, N', ') WITHIN GROUP (ORDER BY ic.index_column_id) AS IncCols
    FROM sys.index_columns ic
    JOIN sys.columns c ON ic.object_id = c.object_id AND ic.column_id = c.column_id
    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id
) cols
WHERE i.object_id = OBJECT_ID(N'dbo.NHAT_KY_CHECKIN')
  AND i.type = 2
  AND ps.name = N'ps_CheckIn_TheoThang';

IF LEN(@sqlToPrimary) > 0
    EXEC sp_executesql @sqlToPrimary;
GO

IF EXISTS (
    SELECT 1
    FROM sys.indexes i
    JOIN sys.partition_schemes ps ON i.data_space_id = ps.data_space_id
    WHERE i.object_id = OBJECT_ID(N'dbo.NHAT_KY_CHECKIN')
      AND i.name = N'PK_NHAT_KY_CHECKIN'
      AND ps.name = N'ps_CheckIn_TheoThang'
)
BEGIN
    ALTER TABLE dbo.NHAT_KY_CHECKIN DROP CONSTRAINT PK_NHAT_KY_CHECKIN;
    ALTER TABLE dbo.NHAT_KY_CHECKIN
        ADD CONSTRAINT PK_NHAT_KY_CHECKIN PRIMARY KEY CLUSTERED (ThoiGianVao, MaCheckIn) ON [PRIMARY];
END
GO

IF EXISTS (SELECT 1 FROM sys.partition_schemes WHERE name = N'ps_CheckIn_TheoThang')
    DROP PARTITION SCHEME ps_CheckIn_TheoThang;
GO

IF EXISTS (SELECT 1 FROM sys.partition_functions WHERE name = N'pf_CheckIn_TheoThang')
    DROP PARTITION FUNCTION pf_CheckIn_TheoThang;
GO

CREATE PARTITION FUNCTION pf_CheckIn_TheoThang (DATETIME2(0))
AS RANGE RIGHT FOR VALUES (
    '2025-02-01T00:00:00',
    '2025-03-01T00:00:00',
    '2025-04-01T00:00:00',
    '2025-05-01T00:00:00',
    '2025-06-01T00:00:00',
    '2025-07-01T00:00:00',
    '2025-08-01T00:00:00',
    '2025-09-01T00:00:00',
    '2025-10-01T00:00:00',
    '2025-11-01T00:00:00',
    '2025-12-01T00:00:00',
    '2026-01-01T00:00:00',
    '2026-02-01T00:00:00',
    '2026-03-01T00:00:00',
    '2026-04-01T00:00:00',
    '2026-05-01T00:00:00',
    '2026-06-01T00:00:00',
    '2026-07-01T00:00:00',
    '2026-08-01T00:00:00',
    '2026-09-01T00:00:00',
    '2026-10-01T00:00:00',
    '2026-11-01T00:00:00',
    '2026-12-01T00:00:00',
    '2027-01-01T00:00:00'
);
GO

CREATE PARTITION SCHEME ps_CheckIn_TheoThang
AS PARTITION pf_CheckIn_TheoThang
ALL TO ([PRIMARY]);
GO

ALTER TABLE dbo.NHAT_KY_CHECKIN
DROP CONSTRAINT PK_NHAT_KY_CHECKIN;
GO

ALTER TABLE dbo.NHAT_KY_CHECKIN
ADD CONSTRAINT PK_NHAT_KY_CHECKIN PRIMARY KEY CLUSTERED (ThoiGianVao, MaCheckIn)
ON ps_CheckIn_TheoThang (ThoiGianVao);
GO

DECLARE @sqlAlign NVARCHAR(MAX) = N'';

SELECT @sqlAlign = @sqlAlign +
    N'CREATE ' +
    CASE WHEN i.is_unique = 1 THEN N'UNIQUE ' ELSE N'' END +
    N'NONCLUSTERED INDEX ' + QUOTENAME(i.name) +
    N' ON dbo.NHAT_KY_CHECKIN (' +
    cols.KeyCols +
    CASE WHEN i.is_unique = 1 AND cols.HasPartColInKey = 0 THEN N', [ThoiGianVao] ASC' ELSE N'' END +
    N')' +
    CASE WHEN cols.IncCols IS NOT NULL THEN N' INCLUDE (' + cols.IncCols + N')' ELSE N'' END +
    CASE WHEN i.has_filter = 1 THEN N' WHERE ' + i.filter_definition ELSE N'' END +
    N' WITH (DROP_EXISTING = ON) ON ps_CheckIn_TheoThang (ThoiGianVao);' + CHAR(10)
FROM sys.indexes i
CROSS APPLY (
    SELECT
        STRING_AGG(CASE WHEN ic.key_ordinal > 0 THEN QUOTENAME(c.name) + CASE WHEN ic.is_descending_key = 1 THEN N' DESC' ELSE N' ASC' END END, N', ') WITHIN GROUP (ORDER BY ic.key_ordinal) AS KeyCols,
        STRING_AGG(CASE WHEN ic.is_included_column = 1 AND NOT (i.is_unique = 1 AND c.name = N'ThoiGianVao') THEN QUOTENAME(c.name) END, N', ') WITHIN GROUP (ORDER BY ic.index_column_id) AS IncCols,
        MAX(CASE WHEN ic.key_ordinal > 0 AND c.name = N'ThoiGianVao' THEN 1 ELSE 0 END) AS HasPartColInKey
    FROM sys.index_columns ic
    JOIN sys.columns c ON ic.object_id = c.object_id AND ic.column_id = c.column_id
    WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id
) cols
WHERE i.object_id = OBJECT_ID(N'dbo.NHAT_KY_CHECKIN')
  AND i.type = 2;

IF LEN(@sqlAlign) > 0
    EXEC sp_executesql @sqlAlign;
GO

CREATE OR ALTER PROCEDURE dbo.sp_ThemPhanVungCheckInTheoThang
    @DenThang DATE
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @MocCuoi DATETIME2(0);
    DECLARE @MocTiepTheo DATETIME2(0);
    DECLARE @Dich DATETIME2(0) = CAST(DATEFROMPARTS(YEAR(@DenThang), MONTH(@DenThang), 1) AS DATETIME2(0));

    SELECT @MocCuoi = MAX(CAST(prv.value AS DATETIME2(0)))
    FROM sys.partition_functions pf
    JOIN sys.partition_range_values prv ON pf.function_id = prv.function_id
    WHERE pf.name = N'pf_CheckIn_TheoThang';

    IF @MocCuoi IS NULL
        RETURN;

    SET @MocTiepTheo = DATEADD(MONTH, 1, @MocCuoi);

    WHILE @MocTiepTheo <= @Dich
    BEGIN
        ALTER PARTITION SCHEME ps_CheckIn_TheoThang NEXT USED [PRIMARY];
        ALTER PARTITION FUNCTION pf_CheckIn_TheoThang() SPLIT RANGE (@MocTiepTheo);
        SET @MocTiepTheo = DATEADD(MONTH, 1, @MocTiepTheo);
    END
END
GO

EXEC dbo.sp_ThemPhanVungCheckInTheoThang @DenThang = '2028-01-01';
GO

IF TYPE_ID(N'dbo.tt_CNNgay') IS NULL
BEGIN
    CREATE TYPE dbo.tt_CNNgay AS TABLE (
        MaCN VARCHAR(20) NOT NULL,
        Ngay DATE        NOT NULL,
        PRIMARY KEY (MaCN, Ngay)
    );
END
GO

CREATE OR ALTER PROCEDURE dbo.sp_DongBoTongHopCheckIn
    @DanhSach dbo.tt_CNNgay READONLY
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM @DanhSach)
        RETURN;

    DELETE th
    FROM dbo.TONG_HOP_CHECKIN th
    JOIN @DanhSach ds ON th.MaCN = ds.MaCN AND th.Ngay = ds.Ngay;

    ;WITH GioTrongNgay AS (
        SELECT v.Gio
        FROM (VALUES
            (0),(1),(2),(3),(4),(5),(6),(7),(8),(9),(10),(11),
            (12),(13),(14),(15),(16),(17),(18),(19),(20),(21),(22),(23)
        ) v(Gio)
    ),
    PhienTap AS (
        SELECT
            nk.MaCN,
            nk.MaHV,
            t1.Ngay,
            t1.GioBD,
            CASE
                WHEN CAST(t1.ThoiGianRaTinh AS DATE) > t1.Ngay THEN 23
                WHEN DATEPART(MINUTE, t1.ThoiGianRaTinh) = 0
                 AND DATEPART(SECOND, t1.ThoiGianRaTinh) = 0
                 AND t1.ThoiGianRaTinh > nk.ThoiGianVao
                    THEN DATEPART(HOUR, t1.ThoiGianRaTinh) - 1
                ELSE DATEPART(HOUR, t1.ThoiGianRaTinh)
            END AS GioKT
        FROM dbo.NHAT_KY_CHECKIN nk
        JOIN dbo.CHI_NHANH cn ON nk.MaCN = cn.MaCN
        JOIN @DanhSach ds
            ON nk.MaCN = ds.MaCN
           AND nk.ThoiGianVao >= CAST(ds.Ngay AS DATETIME2(0))
           AND nk.ThoiGianVao < CAST(DATEADD(DAY, 1, ds.Ngay) AS DATETIME2(0))
        CROSS APPLY (
            SELECT
                ds.Ngay,
                DATEPART(HOUR, nk.ThoiGianVao) AS GioBD,
                CASE
                    WHEN nk.ThoiGianRa IS NOT NULL THEN nk.ThoiGianRa
                    WHEN DATEADD(SECOND, DATEDIFF(SECOND, CAST('00:00:00' AS TIME(0)), cn.GioDongCua), CAST(ds.Ngay AS DATETIME2(0))) > nk.ThoiGianVao
                        THEN DATEADD(SECOND, DATEDIFF(SECOND, CAST('00:00:00' AS TIME(0)), cn.GioDongCua), CAST(ds.Ngay AS DATETIME2(0)))
                    ELSE DATEADD(SECOND, 1, nk.ThoiGianVao)
                END AS ThoiGianRaTinh
        ) t1
        WHERE nk.KetQuaXacThuc IN (N'Hợp lệ', N'Thủ công')
    )
    INSERT INTO dbo.TONG_HOP_CHECKIN (
        MaCN,
        Ngay,
        KhungGio,
        SoLuotCheckin,
        SoLuotDangTapToiDa
    )
    SELECT
        p.MaCN,
        p.Ngay,
        RIGHT('0' + CAST(g.Gio AS VARCHAR(2)), 2) + ':00-' +
        RIGHT('0' + CAST(g.Gio + 1 AS VARCHAR(2)), 2) + ':00' AS KhungGio,
        SUM(CASE WHEN g.Gio = p.GioBD THEN 1 ELSE 0 END) AS SoLuotCheckin,
        COUNT(DISTINCT p.MaHV) AS SoLuotDangTapToiDa
    FROM PhienTap p
    JOIN GioTrongNgay g ON g.Gio BETWEEN p.GioBD AND p.GioKT
    GROUP BY p.MaCN, p.Ngay, g.Gio;
END
GO

CREATE OR ALTER PROCEDURE dbo.sp_DongBoTongHopDoanhThu
    @DanhSach dbo.tt_CNNgay READONLY
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM @DanhSach)
        RETURN;

    DELETE th
    FROM dbo.TONG_HOP_DOANH_THU th
    JOIN @DanhSach ds ON th.MaCN = ds.MaCN AND th.Ngay = ds.Ngay;

    ;WITH GoiTheoHD AS (
        SELECT
            dk.MaHD,
            SUM(dk.DonGiaBan - dk.GiamGiaRieng) AS TienGoi
        FROM dbo.DANG_KY_GOI dk
        JOIN dbo.HOA_DON hd ON dk.MaHD = hd.MaHD
        JOIN @DanhSach ds
            ON hd.MaCNLap = ds.MaCN
           AND hd.ThoiGianLap >= CAST(ds.Ngay AS DATETIME2(0))
           AND hd.ThoiGianLap < CAST(DATEADD(DAY, 1, ds.Ngay) AS DATETIME2(0))
        WHERE hd.TrangThaiHD = N'Đã thanh toán'
        GROUP BY dk.MaHD
    ),
    SPTheoHD AS (
        SELECT
            ct.MaHD,
            SUM(ct.SoLuong * ct.DonGiaBan) AS TienSP
        FROM dbo.CHI_TIET_BAN_SP ct
        JOIN dbo.HOA_DON hd ON ct.MaHD = hd.MaHD
        JOIN @DanhSach ds
            ON hd.MaCNLap = ds.MaCN
           AND hd.ThoiGianLap >= CAST(ds.Ngay AS DATETIME2(0))
           AND hd.ThoiGianLap < CAST(DATEADD(DAY, 1, ds.Ngay) AS DATETIME2(0))
        WHERE hd.TrangThaiHD = N'Đã thanh toán'
        GROUP BY ct.MaHD
    ),
    HoaDonPhanBo AS (
        SELECT
            hd.MaHD,
            hd.MaCNLap AS MaCN,
            ds.Ngay,
            ISNULL(g.TienGoi, 0) AS TienGoiGoc,
            ISNULL(s.TienSP, 0) AS TienSPGoc,
            CASE
                WHEN ISNULL(g.TienGoi, 0) > 0 AND ISNULL(s.TienSP, 0) = 0 THEN hd.TongThanhToan
                WHEN ISNULL(g.TienGoi, 0) > 0 AND ISNULL(s.TienSP, 0) > 0
                    THEN ISNULL(g.TienGoi, 0) - ROUND(hd.GiamGia * (ISNULL(g.TienGoi, 0) / NULLIF(ISNULL(g.TienGoi, 0) + ISNULL(s.TienSP, 0), 0)), 2)
                ELSE CAST(0 AS DECIMAL(18,2))
            END AS DoanhThuGoi,
            CASE
                WHEN ISNULL(s.TienSP, 0) > 0 AND ISNULL(g.TienGoi, 0) = 0 THEN hd.TongThanhToan
                WHEN ISNULL(g.TienGoi, 0) > 0 AND ISNULL(s.TienSP, 0) > 0
                    THEN hd.TongThanhToan - (ISNULL(g.TienGoi, 0) - ROUND(hd.GiamGia * (ISNULL(g.TienGoi, 0) / NULLIF(ISNULL(g.TienGoi, 0) + ISNULL(s.TienSP, 0), 0)), 2))
                ELSE CAST(0 AS DECIMAL(18,2))
            END AS DoanhThuSP
        FROM dbo.HOA_DON hd
        JOIN @DanhSach ds
            ON hd.MaCNLap = ds.MaCN
           AND hd.ThoiGianLap >= CAST(ds.Ngay AS DATETIME2(0))
           AND hd.ThoiGianLap < CAST(DATEADD(DAY, 1, ds.Ngay) AS DATETIME2(0))
        LEFT JOIN GoiTheoHD g ON hd.MaHD = g.MaHD
        LEFT JOIN SPTheoHD s ON hd.MaHD = s.MaHD
        WHERE hd.TrangThaiHD = N'Đã thanh toán'
    )
    INSERT INTO dbo.TONG_HOP_DOANH_THU (
        MaCN,
        Ngay,
        LoaiDoanhThu,
        SoHoaDon,
        DoanhThu
    )
    SELECT
        MaCN,
        Ngay,
        N'Gói' AS LoaiDoanhThu,
        COUNT(*) AS SoHoaDon,
        SUM(DoanhThuGoi) AS DoanhThu
    FROM HoaDonPhanBo
    WHERE TienGoiGoc > 0
    GROUP BY MaCN, Ngay

    UNION ALL

    SELECT
        MaCN,
        Ngay,
        N'Sản phẩm' AS LoaiDoanhThu,
        COUNT(*) AS SoHoaDon,
        SUM(DoanhThuSP) AS DoanhThu
    FROM HoaDonPhanBo
    WHERE TienSPGoc > 0
    GROUP BY MaCN, Ngay;
END
GO

TRUNCATE TABLE dbo.TONG_HOP_CHECKIN;
GO

;WITH GioTrongNgay AS (
    SELECT v.Gio
    FROM (VALUES
        (0),(1),(2),(3),(4),(5),(6),(7),(8),(9),(10),(11),
        (12),(13),(14),(15),(16),(17),(18),(19),(20),(21),(22),(23)
    ) v(Gio)
),
PhienTap AS (
    SELECT
        nk.MaCN,
        nk.MaHV,
        t1.Ngay,
        t1.GioBD,
        CASE
            WHEN CAST(t1.ThoiGianRaTinh AS DATE) > t1.Ngay THEN 23
            WHEN DATEPART(MINUTE, t1.ThoiGianRaTinh) = 0
             AND DATEPART(SECOND, t1.ThoiGianRaTinh) = 0
             AND t1.ThoiGianRaTinh > nk.ThoiGianVao
                THEN DATEPART(HOUR, t1.ThoiGianRaTinh) - 1
            ELSE DATEPART(HOUR, t1.ThoiGianRaTinh)
        END AS GioKT
    FROM dbo.NHAT_KY_CHECKIN nk
    JOIN dbo.CHI_NHANH cn ON nk.MaCN = cn.MaCN
    CROSS APPLY (
        SELECT
            CAST(nk.ThoiGianVao AS DATE) AS Ngay,
            DATEPART(HOUR, nk.ThoiGianVao) AS GioBD,
            CASE
                WHEN nk.ThoiGianRa IS NOT NULL THEN nk.ThoiGianRa
                WHEN DATEADD(SECOND, DATEDIFF(SECOND, CAST('00:00:00' AS TIME(0)), cn.GioDongCua), CAST(CAST(nk.ThoiGianVao AS DATE) AS DATETIME2(0))) > nk.ThoiGianVao
                    THEN DATEADD(SECOND, DATEDIFF(SECOND, CAST('00:00:00' AS TIME(0)), cn.GioDongCua), CAST(CAST(nk.ThoiGianVao AS DATE) AS DATETIME2(0)))
                ELSE DATEADD(SECOND, 1, nk.ThoiGianVao)
            END AS ThoiGianRaTinh
    ) t1
    WHERE nk.KetQuaXacThuc IN (N'Hợp lệ', N'Thủ công')
)
INSERT INTO dbo.TONG_HOP_CHECKIN (
    MaCN,
    Ngay,
    KhungGio,
    SoLuotCheckin,
    SoLuotDangTapToiDa
)
SELECT
    p.MaCN,
    p.Ngay,
    RIGHT('0' + CAST(g.Gio AS VARCHAR(2)), 2) + ':00-' +
    RIGHT('0' + CAST(g.Gio + 1 AS VARCHAR(2)), 2) + ':00' AS KhungGio,
    SUM(CASE WHEN g.Gio = p.GioBD THEN 1 ELSE 0 END) AS SoLuotCheckin,
    COUNT(DISTINCT p.MaHV) AS SoLuotDangTapToiDa
FROM PhienTap p
JOIN GioTrongNgay g ON g.Gio BETWEEN p.GioBD AND p.GioKT
GROUP BY p.MaCN, p.Ngay, g.Gio;
GO

TRUNCATE TABLE dbo.TONG_HOP_DOANH_THU;
GO

;WITH GoiTheoHD AS (
    SELECT
        dk.MaHD,
        SUM(dk.DonGiaBan - dk.GiamGiaRieng) AS TienGoi
    FROM dbo.DANG_KY_GOI dk
    GROUP BY dk.MaHD
),
SPTheoHD AS (
    SELECT
        ct.MaHD,
        SUM(ct.SoLuong * ct.DonGiaBan) AS TienSP
    FROM dbo.CHI_TIET_BAN_SP ct
    GROUP BY ct.MaHD
),
HoaDonPhanBo AS (
    SELECT
        hd.MaHD,
        hd.MaCNLap AS MaCN,
        CAST(hd.ThoiGianLap AS DATE) AS Ngay,
        ISNULL(g.TienGoi, 0) AS TienGoiGoc,
        ISNULL(s.TienSP, 0) AS TienSPGoc,
        CASE
            WHEN ISNULL(g.TienGoi, 0) > 0 AND ISNULL(s.TienSP, 0) = 0 THEN hd.TongThanhToan
            WHEN ISNULL(g.TienGoi, 0) > 0 AND ISNULL(s.TienSP, 0) > 0
                THEN ISNULL(g.TienGoi, 0) - ROUND(hd.GiamGia * (ISNULL(g.TienGoi, 0) / NULLIF(ISNULL(g.TienGoi, 0) + ISNULL(s.TienSP, 0), 0)), 2)
            ELSE CAST(0 AS DECIMAL(18,2))
        END AS DoanhThuGoi,
        CASE
            WHEN ISNULL(s.TienSP, 0) > 0 AND ISNULL(g.TienGoi, 0) = 0 THEN hd.TongThanhToan
            WHEN ISNULL(g.TienGoi, 0) > 0 AND ISNULL(s.TienSP, 0) > 0
                THEN hd.TongThanhToan - (ISNULL(g.TienGoi, 0) - ROUND(hd.GiamGia * (ISNULL(g.TienGoi, 0) / NULLIF(ISNULL(g.TienGoi, 0) + ISNULL(s.TienSP, 0), 0)), 2))
            ELSE CAST(0 AS DECIMAL(18,2))
        END AS DoanhThuSP
    FROM dbo.HOA_DON hd
    LEFT JOIN GoiTheoHD g ON hd.MaHD = g.MaHD
    LEFT JOIN SPTheoHD s ON hd.MaHD = s.MaHD
    WHERE hd.TrangThaiHD = N'Đã thanh toán'
)
INSERT INTO dbo.TONG_HOP_DOANH_THU (
    MaCN,
    Ngay,
    LoaiDoanhThu,
    SoHoaDon,
    DoanhThu
)
SELECT
    MaCN,
    Ngay,
    N'Gói' AS LoaiDoanhThu,
    COUNT(*) AS SoHoaDon,
    SUM(DoanhThuGoi) AS DoanhThu
FROM HoaDonPhanBo
WHERE TienGoiGoc > 0
GROUP BY MaCN, Ngay

UNION ALL

SELECT
    MaCN,
    Ngay,
    N'Sản phẩm' AS LoaiDoanhThu,
    COUNT(*) AS SoHoaDon,
    SUM(DoanhThuSP) AS DoanhThu
FROM HoaDonPhanBo
WHERE TienSPGoc > 0
GROUP BY MaCN, Ngay;
GO

CREATE OR ALTER TRIGGER dbo.TR_NHAT_KY_CHECKIN_TongHop
ON dbo.NHAT_KY_CHECKIN
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @ds dbo.tt_CNNgay;

    INSERT INTO @ds (MaCN, Ngay)
    SELECT DISTINCT MaCN, CAST(ThoiGianVao AS DATE)
    FROM (
        SELECT MaCN, ThoiGianVao FROM inserted
        UNION ALL
        SELECT MaCN, ThoiGianVao FROM deleted
    ) x;

    EXEC dbo.sp_DongBoTongHopCheckIn @DanhSach = @ds;
END
GO

CREATE OR ALTER TRIGGER dbo.TR_HOA_DON_TongHopDoanhThu
ON dbo.HOA_DON
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @ds dbo.tt_CNNgay;

    INSERT INTO @ds (MaCN, Ngay)
    SELECT DISTINCT MaCNLap, CAST(ThoiGianLap AS DATE)
    FROM (
        SELECT MaCNLap, ThoiGianLap FROM inserted
        UNION ALL
        SELECT MaCNLap, ThoiGianLap FROM deleted
    ) x;

    EXEC dbo.sp_DongBoTongHopDoanhThu @DanhSach = @ds;
END
GO

CREATE OR ALTER TRIGGER dbo.TR_DANG_KY_GOI_TongHopDoanhThu
ON dbo.DANG_KY_GOI
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @ds dbo.tt_CNNgay;

    INSERT INTO @ds (MaCN, Ngay)
    SELECT DISTINCT hd.MaCNLap, CAST(hd.ThoiGianLap AS DATE)
    FROM dbo.HOA_DON hd
    JOIN (
        SELECT MaHD FROM inserted
        UNION
        SELECT MaHD FROM deleted
    ) x ON hd.MaHD = x.MaHD;

    EXEC dbo.sp_DongBoTongHopDoanhThu @DanhSach = @ds;
END
GO

CREATE OR ALTER TRIGGER dbo.TR_CHI_TIET_BAN_SP_TongHopDoanhThu
ON dbo.CHI_TIET_BAN_SP
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @ds dbo.tt_CNNgay;

    INSERT INTO @ds (MaCN, Ngay)
    SELECT DISTINCT hd.MaCNLap, CAST(hd.ThoiGianLap AS DATE)
    FROM dbo.HOA_DON hd
    JOIN (
        SELECT MaHD FROM inserted
        UNION
        SELECT MaHD FROM deleted
    ) x ON hd.MaHD = x.MaHD;

    EXEC dbo.sp_DongBoTongHopDoanhThu @DanhSach = @ds;
END
GO

SELECT
    i.name AS TenIndex,
    i.type_desc AS LoaiIndex,
    ds.type_desc AS KieuLuuTru,
    ds.name AS TenDataSpace,
    i.filter_definition AS DieuKienLoc
FROM sys.indexes i
JOIN sys.data_spaces ds ON i.data_space_id = ds.data_space_id
WHERE i.object_id = OBJECT_ID(N'dbo.NHAT_KY_CHECKIN')
ORDER BY i.index_id;

SELECT
    p.partition_number,
    CAST(prv.value AS DATETIME2(0)) AS MocBatDauThang,
    p.rows AS SoDong
FROM sys.partitions p
JOIN sys.indexes i
    ON p.object_id = i.object_id
   AND p.index_id = i.index_id
JOIN sys.partition_schemes ps
    ON i.data_space_id = ps.data_space_id
JOIN sys.partition_functions pf
    ON ps.function_id = pf.function_id
LEFT JOIN sys.partition_range_values prv
    ON pf.function_id = prv.function_id
   AND prv.boundary_id = p.partition_number - 1
WHERE p.object_id = OBJECT_ID(N'dbo.NHAT_KY_CHECKIN')
  AND i.index_id IN (0, 1)
ORDER BY p.partition_number;

SELECT
    (SELECT COUNT(*) FROM dbo.NHAT_KY_CHECKIN WHERE KetQuaXacThuc IN (N'Hợp lệ', N'Thủ công')) AS CheckIn_BangGoc,
    (SELECT SUM(CAST(SoLuotCheckin AS BIGINT)) FROM dbo.TONG_HOP_CHECKIN) AS CheckIn_BangTongHop,
    (SELECT COUNT(*) FROM dbo.TONG_HOP_CHECKIN WHERE SoLuotCheckin = 0 AND SoLuotDangTapToiDa > 0) AS SoKhungGioChiCoNguoiDangTap;

SELECT
    (SELECT SUM(TongThanhToan) FROM dbo.HOA_DON WHERE TrangThaiHD = N'Đã thanh toán') AS DoanhThu_HoaDonGoc,
    (SELECT SUM(DoanhThu) FROM dbo.TONG_HOP_DOANH_THU) AS DoanhThu_BangTongHop,
    (SELECT SUM(TongThanhToan) FROM dbo.HOA_DON WHERE TrangThaiHD = N'Đã thanh toán')
      - (SELECT SUM(DoanhThu) FROM dbo.TONG_HOP_DOANH_THU) AS ChenhLechDoanhThu;
GO

SET STATISTICS IO, TIME ON;

SELECT
    MaCN,
    DATEPART(HOUR, ThoiGianVao) AS Gio,
    COUNT(*) AS SoLuotCheckIn
FROM dbo.NHAT_KY_CHECKIN
WHERE ThoiGianVao >= '2026-11-01T00:00:00'
  AND ThoiGianVao < '2026-12-01T00:00:00'
  AND KetQuaXacThuc IN (N'Hợp lệ', N'Thủ công')
GROUP BY MaCN, DATEPART(HOUR, ThoiGianVao);

SELECT
    MaCN,
    KhungGio,
    SUM(SoLuotCheckin) AS TongLuotCheckIn,
    MAX(SoLuotDangTapToiDa) AS DinhDangTap
FROM dbo.TONG_HOP_CHECKIN
WHERE Ngay >= '2026-11-01'
  AND Ngay < '2026-12-01'
GROUP BY MaCN, KhungGio;

SELECT
    MaCN,
    LoaiDoanhThu,
    SUM(SoHoaDon) AS TongHoaDon,
    SUM(DoanhThu) AS TongDoanhThu
FROM dbo.TONG_HOP_DOANH_THU
WHERE Ngay >= '2026-11-01'
  AND Ngay < '2026-12-01'
GROUP BY MaCN, LoaiDoanhThu;

SET STATISTICS IO, TIME OFF;
GO