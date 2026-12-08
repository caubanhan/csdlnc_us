SET NOCOUNT ON;
PRINT '== A. Index va noi luu tru sau 03_partition';
SELECT i.name, i.type_desc, ds.type_desc KieuLuuTru, ds.name DataSpace, i.filter_definition
FROM sys.indexes i JOIN sys.data_spaces ds ON ds.data_space_id = i.data_space_id
WHERE i.object_id = OBJECT_ID('dbo.NHAT_KY_CHECKIN') ORDER BY i.index_id;
SELECT COUNT(*) SoPhanVung, MIN(CAST(v.value AS DATE)) MocDau, MAX(CAST(v.value AS DATE)) MocCuoi
FROM sys.partition_functions f JOIN sys.partition_range_values v ON v.function_id = f.function_id
WHERE f.name = 'pf_CheckIn_TheoThang';

PRINT '== B. KB07: tinh doc lap cung dinh nghia (giao khung gio) roi so voi TONG_HOP_CHECKIN';
IF OBJECT_ID('tempdb..#DocLap') IS NOT NULL DROP TABLE #DocLap;
WITH Phien AS (
  SELECT n.MaCN, n.MaHV, n.ThoiGianVao Vao, CAST(n.ThoiGianVao AS DATE) Ngay,
         COALESCE(n.ThoiGianRa,
                  CASE WHEN DATEADD(SECOND, DATEDIFF(SECOND, 0, CAST(c.GioDongCua AS DATETIME)), CAST(CAST(n.ThoiGianVao AS DATE) AS DATETIME2(0))) > n.ThoiGianVao
                       THEN DATEADD(SECOND, DATEDIFF(SECOND, 0, CAST(c.GioDongCua AS DATETIME)), CAST(CAST(n.ThoiGianVao AS DATE) AS DATETIME2(0)))
                       ELSE DATEADD(SECOND, 1, n.ThoiGianVao) END) Ra
  FROM NHAT_KY_CHECKIN n JOIN CHI_NHANH c ON c.MaCN = n.MaCN
  WHERE n.KetQuaXacThuc IN (N'Hợp lệ', N'Thủ công')),
Gio AS (SELECT TOP 24 ROW_NUMBER() OVER (ORDER BY (SELECT 1)) - 1 h FROM sys.all_objects)
SELECT p.MaCN, p.Ngay, g.h,
       SUM(CASE WHEN DATEPART(HOUR, p.Vao) = g.h THEN 1 ELSE 0 END) SoLuotCheckin,
       COUNT(DISTINCT p.MaHV) SoNguoi
INTO #DocLap
FROM Phien p JOIN Gio g
  ON p.Vao < DATEADD(HOUR, g.h + 1, CAST(p.Ngay AS DATETIME2(0)))
 AND p.Ra  > DATEADD(HOUR, g.h,     CAST(p.Ngay AS DATETIME2(0)))
GROUP BY p.MaCN, p.Ngay, g.h;

SELECT (SELECT COUNT(*) FROM #DocLap) SoKhungDocLap,
       (SELECT COUNT(*) FROM TONG_HOP_CHECKIN) SoKhungNgoc,
       (SELECT COUNT(*) FROM #DocLap d FULL JOIN TONG_HOP_CHECKIN t
          ON t.MaCN = d.MaCN AND t.Ngay = d.Ngay AND t.KhungGio = RIGHT('0'+CAST(d.h AS VARCHAR),2)+':00-'+RIGHT('0'+CAST(d.h+1 AS VARCHAR),2)+':00'
        WHERE d.MaCN IS NULL OR t.MaCN IS NULL OR d.SoLuotCheckin <> t.SoLuotCheckin OR d.SoNguoi <> t.SoLuotDangTapToiDa) SoKhungLech,
       (SELECT COUNT(*) FROM #DocLap WHERE SoLuotCheckin = 0) KhungChiCoNguoiDangTap;

PRINT '== C. "Toi da" thuc su (dinh dong thoi trong gio) so voi so cua Ngoc (dem moi nguoi co mat trong gio)';
IF OBJECT_ID('tempdb..#SuKien') IS NOT NULL DROP TABLE #SuKien;
WITH Phien AS (
  SELECT n.MaCN, n.ThoiGianVao Vao,
         COALESCE(n.ThoiGianRa,
                  CASE WHEN DATEADD(SECOND, DATEDIFF(SECOND, 0, CAST(c.GioDongCua AS DATETIME)), CAST(CAST(n.ThoiGianVao AS DATE) AS DATETIME2(0))) > n.ThoiGianVao
                       THEN DATEADD(SECOND, DATEDIFF(SECOND, 0, CAST(c.GioDongCua AS DATETIME)), CAST(CAST(n.ThoiGianVao AS DATE) AS DATETIME2(0)))
                       ELSE DATEADD(SECOND, 1, n.ThoiGianVao) END) Ra
  FROM NHAT_KY_CHECKIN n JOIN CHI_NHANH c ON c.MaCN = n.MaCN
  WHERE n.KetQuaXacThuc IN (N'Hợp lệ', N'Thủ công'))
SELECT MaCN, T, D INTO #SuKien FROM (
  SELECT MaCN, Vao T, 1 D FROM Phien UNION ALL SELECT MaCN, Ra, -1 FROM Phien) x;
WITH ChayDon AS (
  SELECT MaCN, T, SUM(D) OVER (PARTITION BY MaCN ORDER BY T, D ROWS UNBOUNDED PRECEDING) DangCo FROM #SuKien),
Dinh AS (
  SELECT MaCN, CAST(T AS DATE) Ngay, DATEPART(HOUR, T) h, MAX(DangCo) DinhThat FROM ChayDon GROUP BY MaCN, CAST(T AS DATE), DATEPART(HOUR, T))
SELECT COUNT(*) SoKhungSoSanh,
       SUM(CASE WHEN d.SoNguoi > ISNULL(x.DinhThat,0) THEN 1 ELSE 0 END) SoKhungNgocCaoHon,
       CAST(AVG(1.0*d.SoNguoi) AS DECIMAL(8,2)) TB_Ngoc,
       CAST(AVG(1.0*ISNULL(x.DinhThat,0)) AS DECIMAL(8,2)) TB_DinhThat,
       MAX(d.SoNguoi) Max_Ngoc, MAX(x.DinhThat) Max_DinhThat
FROM #DocLap d LEFT JOIN Dinh x ON x.MaCN = d.MaCN AND x.Ngay = d.Ngay AND x.h = d.h
WHERE d.h BETWEEN 17 AND 19;

PRINT '== D. KB08: tong bang tong hop so voi hoa don goc';
SELECT (SELECT SUM(TongThanhToan) FROM HOA_DON WHERE TrangThaiHD = N'Đã thanh toán') HoaDonGoc,
       (SELECT SUM(DoanhThu) FROM TONG_HOP_DOANH_THU) BangTongHop,
       (SELECT COUNT(*) FROM (SELECT MaCN, Ngay FROM TONG_HOP_DOANH_THU GROUP BY MaCN, Ngay) a
         FULL JOIN (SELECT MaCNLap MaCN, CAST(ThoiGianLap AS DATE) Ngay, SUM(TongThanhToan) S FROM HOA_DON WHERE TrangThaiHD = N'Đã thanh toán' GROUP BY MaCNLap, CAST(ThoiGianLap AS DATE)) b
           ON a.MaCN = b.MaCN AND a.Ngay = b.Ngay
         WHERE a.MaCN IS NULL OR b.MaCN IS NULL
            OR b.S <> (SELECT SUM(DoanhThu) FROM TONG_HOP_DOANH_THU t WHERE t.MaCN = b.MaCN AND t.Ngay = b.Ngay)) SoNgayCNLech,
       (SELECT COUNT(*) FROM TONG_HOP_DOANH_THU WHERE DoanhThu < 0) SoDongAm;
