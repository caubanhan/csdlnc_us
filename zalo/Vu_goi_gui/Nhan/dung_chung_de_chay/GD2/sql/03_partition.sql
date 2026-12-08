/* ============================================================================
   03_partition.sql - phân vùng NHAT_KY_CHECKIN theo tháng (ThoiGianVao)        [VĐ3, KB07]
   Chạy SAU khi đã nạp dữ liệu và đo "trước", TRƯỚC 04_indexes (index mới sẽ tự "aligned" theo phân vùng).

   Cách làm: giữ nguyên khóa chính (ThoiGianVao, MaCheckIn) - cột phân vùng nằm sẵn trong khóa - và chuyển index
   clustered của khóa chính sang partition scheme bằng DROP_EXISTING (không phải xóa/tạo lại ràng buộc, không đụng FK).
   Ranh giới RANGE RIGHT: mỗi tháng một phân vùng, từ 2025-01 đến 2027-12; phân vùng đầu/cuối hứng phần ngoài khoảng.
   Giới hạn trung thực: cả bảng cùng nằm trên filegroup PRIMARY của máy phát triển, nên phân vùng ở đây cho
   (1) loại bỏ phân vùng khi lọc theo ThoiGianVao, (2) bảo trì/lưu trữ theo tháng (SWITCH, xóa log cũ nhanh),
   (3) thống kê/rebuild theo từng phân vùng. Nó KHÔNG làm nhanh hơn truy vấn không lọc theo thời gian, và vì khóa
   clustered đã bắt đầu bằng ThoiGianVao nên lọc một tháng đã là range seek ngay cả trước khi phân vùng.
   ============================================================================ */
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;
GO

IF EXISTS (SELECT 1 FROM sys.partition_functions WHERE name = N'PF_NhatKyCheckin_Thang')
BEGIN
    PRINT N'Đã có PF_NhatKyCheckin_Thang - bỏ qua bước tạo (chạy lại an toàn).';
END
ELSE
BEGIN
    DECLARE @ds NVARCHAR(MAX) = N'', @d DATE = '2025-01-01';
    WHILE @d <= '2027-12-01'
    BEGIN
        SET @ds += CASE WHEN @ds = N'' THEN N'' ELSE N', ' END + N'''' + CONVERT(NVARCHAR(10), @d, 23) + N'''';
        SET @d = DATEADD(MONTH, 1, @d);
    END;
    EXEC (N'CREATE PARTITION FUNCTION PF_NhatKyCheckin_Thang (DATETIME2(0)) AS RANGE RIGHT FOR VALUES (' + @ds + N')');
    CREATE PARTITION SCHEME PS_NhatKyCheckin_Thang AS PARTITION PF_NhatKyCheckin_Thang ALL TO ([PRIMARY]);
END;
GO

-- Chuyển bảng (index clustered của khóa chính) sang partition scheme
IF NOT EXISTS (SELECT 1 FROM sys.indexes i JOIN sys.data_spaces ds ON ds.data_space_id = i.data_space_id
               WHERE i.object_id = OBJECT_ID(N'dbo.NHAT_KY_CHECKIN') AND i.index_id = 1 AND ds.type = 'PS')
BEGIN
    CREATE UNIQUE CLUSTERED INDEX PK_NHAT_KY_CHECKIN
        ON dbo.NHAT_KY_CHECKIN (ThoiGianVao, MaCheckIn)
        WITH (DROP_EXISTING = ON)
        ON PS_NhatKyCheckin_Thang (ThoiGianVao);
END;
GO

/* Bảo trì hằng tháng: thêm phân vùng cho tháng kế tiếp trước khi dữ liệu của tháng đó xuất hiện */
CREATE OR ALTER PROCEDURE dbo.sp_ThemPhanVungThang
    @Thang DATE                 -- ngày đầu tháng cần thêm ranh giới
AS
BEGIN
    SET NOCOUNT ON;
    IF DAY(@Thang) <> 1 THROW 50010, N'@Thang phải là ngày đầu tháng', 1;
    IF NOT EXISTS (SELECT 1 FROM sys.partition_range_values v JOIN sys.partition_functions f ON f.function_id = v.function_id
                   WHERE f.name = N'PF_NhatKyCheckin_Thang' AND CAST(v.value AS DATE) = @Thang)
    BEGIN
        ALTER PARTITION SCHEME PS_NhatKyCheckin_Thang NEXT USED [PRIMARY];
        ALTER PARTITION FUNCTION PF_NhatKyCheckin_Thang() SPLIT RANGE (@Thang);
    END;
END;
GO

/* Kiểm tra: số dòng theo phân vùng */
SELECT p.partition_number AS PhanVung,
       CAST(prv.value AS DATE) AS TuNgay,
       p.rows AS SoDong
FROM sys.partitions p
LEFT JOIN sys.partition_range_values prv
       ON prv.function_id = (SELECT function_id FROM sys.partition_functions WHERE name = N'PF_NhatKyCheckin_Thang')
      AND prv.boundary_id = p.partition_number - 1
WHERE p.object_id = OBJECT_ID(N'dbo.NHAT_KY_CHECKIN') AND p.index_id = 1 AND p.rows > 0
ORDER BY p.partition_number;
GO
