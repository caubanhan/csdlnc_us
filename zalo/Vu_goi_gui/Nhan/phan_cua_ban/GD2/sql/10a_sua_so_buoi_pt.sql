/* 10a_sua_so_buoi_pt.sql - đưa DANG_KY_GOI.SoBuoiPTConLai về đúng với lịch hẹn: còn lại = tổng buổi - số buổi chưa hủy.
   Bản sinh dữ liệu cũ gán số này ngẫu nhiên (chỉ 921/12.285 gói khớp). Bản 02_seed_data_v2.py mới đã tự sửa bước này;
   script này dùng cho CSDL đã nạp bằng bản cũ. Không đụng gói đã hủy. Chạy lặp lại an toàn. */
UPDATE d SET SoBuoiPTConLai = CASE WHEN g.TongBuoiPT - x.dung < 0 THEN 0 ELSE g.TongBuoiPT - x.dung END
FROM dbo.DANG_KY_GOI d
JOIN dbo.GOI_DICH_VU g ON g.MaGoi = d.MaGoi AND g.LoaiDichVu = N'PT 1-1'
CROSS APPLY (SELECT COUNT(*) AS dung FROM dbo.LICH_HEN_PT l WHERE l.MaDK = d.MaDK AND l.TrangThaiLich <> N'Hủy') x
WHERE d.TrangThaiGoi <> N'Hủy'
  AND ISNULL(d.SoBuoiPTConLai, -1) <> CASE WHEN g.TongBuoiPT - x.dung < 0 THEN 0 ELSE g.TongBuoiPT - x.dung END;
SELECT @@ROWCOUNT AS SoGoiDaSua;
