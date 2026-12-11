---
description: Review code ABAP theo quy chuẩn của đội (linter + self-review checklist + anti-patterns)
argument-hint: "[đường dẫn file/folder .abap — mặc định: file đang thay đổi hoặc folder hiện tại]"
---

Review code ABAP theo skill **abap-conventions** (quy chuẩn phát triển ABAP).

Phạm vi: `$ARGUMENTS` (nếu trống: các file `.abap` vừa tạo/sửa trong phiên này; nếu không có thì hỏi người dùng folder program cần review).

## Bước 1 — Chạy linter

Tìm script linter của plugin: `${CLAUDE_PLUGIN_ROOT}/scripts/abap-lint.ps1`. Nếu biến này không được thay thế,
tìm file `abap-lint.ps1` trong thư mục plugin `abap-conventions` dưới `~/.claude/plugins/`.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "<đường dẫn abap-lint.ps1>" -Path "<file hoặc folder>"
```
Thêm `-MinSeverity WARNING` để bỏ INFO, `-Json` để lấy kết quả dạng JSON.

## Bước 2 — Review thủ công (những gì linter không bắt được)

Đọc toàn bộ code trong phạm vi và đối chiếu:
1. `references/coding-rules.md` — đặc biệt: hardcode giá trị nghiệp vụ, error handling sau `PERFORM` (`gv_err_msg`), comment tiếng Việt giải thích "tại sao".
2. `references/structure.md` — Main chỉ có event + PERFORM; validation ở `AT SELECTION-SCREEN`; field selection screen có đúng như FS không; OBLIGATORY chặn nút template.
3. Self-review checklist trong `references/workflow.md` (Self-review checklist): authorization đúng object/field, độ dài field (TDLINE 132, MATNR 40…), lock end-to-end khi ghi dữ liệu.
4. `references/lessons-learned.md` — kiểm tra các bẫy đã gặp nếu code đụng tới: FAE + SUM, `INTO TABLE` map theo vị trí cột, ALPHA/MATN1, COSP/COSS WKG, editable ALV, `lvc_t_styl`, đọc XLSX, Smart Form interface, bảng đã đổi trên S/4HANA 2025.

## Bước 3 — Báo cáo (tiếng Việt, giữ thuật ngữ SAP tiếng Anh)

1. Tóm tắt: số ERROR / WARNING / INFO, kết luận **đạt / chưa đạt** để deploy (chưa đạt nếu còn ERROR).
2. Bảng phát hiện, ERROR trước:

| # | Mức | Mã | File:dòng | Vấn đề | Cách sửa |
|---|---|---|---|---|---|

3. Các mục checklist chưa kiểm chứng được (ví dụ cần FS, cần dữ liệu trên hệ thống).

Không tự sửa code trong lệnh này. Cuối báo cáo hỏi người dùng có muốn sửa các lỗi ERROR/WARNING không.
Object đã có trên hệ thống: không đề xuất đổi tên object (tránh phát sinh transport), chỉ ghi nhận.
