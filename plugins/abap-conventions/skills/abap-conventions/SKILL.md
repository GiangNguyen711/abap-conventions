---
name: abap-conventions
description: Quy chuẩn phát triển ABAP cho S/4HANA on-premise — naming convention (ZPG_, ZIN_, ZTB_, ZST_, ZDE_...), cấu trúc 3 file Main/TOP/F01, FORM/PERFORM với Modern ABAP, header chuẩn, các điều cấm, quy trình FS → code → deploy → TS, bài học kỹ thuật. Dùng mỗi khi viết, sửa, sinh, review code ABAP, đặt tên object SAP (program, include, DDIC, class, FM, BAdI, Smart Form, CDS), hoặc tạo folder/file .abap. Use whenever writing, generating, reviewing or naming any SAP ABAP object.
---

# Quy chuẩn phát triển ABAP

## Tài liệu chi tiết (đọc khi cần)

| File | Khi nào đọc |
|---|---|
| [references/naming.md](references/naming.md) | Đặt tên program, include, DDIC, class, FM, BAdI, form, CDS, biến |
| [references/structure.md](references/structure.md) | Tạo folder/file, cấu trúc 3 file, header, phong cách FORM, selection screen |
| [references/coding-rules.md](references/coding-rules.md) | Viết/review code: Modern ABAP, format, điều cấm |
| [references/workflow.md](references/workflow.md) | Quy trình 9 bước, self-review checklist, FS audit, deploy, TS |
| [references/lessons-learned.md](references/lessons-learned.md) | Bài học kỹ thuật (Open SQL, ALV, XLSX, Smart Form, S/4HANA 2025) — đọc trước khi sửa code liên quan |
| [references/templates.md](references/templates.md) | Khung Main/TOP/F01/UT, ALV event handler, selection screen có nút template |

## 10 điểm bắt buộc

1. Môi trường đích: **S/4HANA on-premise**, Full ABAP 7.50+ strict mode; tool SE38, SE11, ADT.
2. **1 program = 1 folder** mang đúng tên program; file `.abap` đơn giản, tên file = tên object viết HOA. Không dùng abapGit (`.prog.abap`, `.clas.xml`...).
3. Program: `ZPG_` + short code FS bỏ chữ Z đầu (`ZMMR01` → `ZPG_MMR01`); không có FS code → `ZPG_<MOD>_<TÊN>`.
4. Cấu trúc 3 file: **Main** (chỉ REPORT, INCLUDE, event gọi PERFORM) → **TOP** (khai báo + selection screen) → **F01** (FORM); thêm `_UT` nếu có unit test, `_O01`/`_I01` nếu có dynpro.
5. Business logic viết bằng **FORM/PERFORM**, bên trong dùng **Modern ABAP** (inline, `VALUE`, `COND`, `REDUCE`, string template, `TRY/CATCH`). Local class chỉ cho event handler ALV.
6. DDIC: Table `ZTB_<MOD>_<NAME>` **≤ 16 ký tự** (đếm trước khi đề xuất); Structure `ZST_`, Table Type `ZTT_`, Data Element `ZDE_`, Domain `ZDO_`.
7. Cấm: `SELECT *`, `SELECT` trong `LOOP`, `TABLES`, `HEADER LINE`, keyword viết thường, `CATCH cx_root` rồi bỏ qua, sửa object chuẩn SAP, `SELECT SINGLE ... ORDER BY`.
8. Validation selection screen đặt ở `AT SELECTION-SCREEN`; **không tự thêm field ngoài FS**.
9. Mọi chương trình qua **self-review checklist + FS-driven audit** trước khi deploy; activation chỉ là bước xác nhận cuối.
10. Sau deploy: viết TS (.docx) theo template của dự án, nội dung đọc trực tiếp từ source đã active trên hệ thống.

## Tên biến (tóm tắt)

| Phạm vi | Prefix |
|---|---|
| Local | `lv_` value, `ls_` structure, `lt_` table, `lr_` reference, `lo_` object |
| Global / attribute | `gv_`, `gs_`, `gt_`, `go_`; `mo_` member object trong class |
| Tham số | `iv_/is_/it_` importing (FORM: USING), `ev_/es_/et_` exporting, `cv_/cs_/ct_` changing, `rv_/rs_/rt_` returning |
| Constant | `c_` / `co_` |
| Selection screen | `p_`, `s_`, `rb_` radio, `cb_` checkbox |
| Type | `ty_` / `gty_` structure, `tt_` / `gtt_` table |

Tên diễn đạt nghĩa nghiệp vụ; cấm `lv_data`, `lt_temp`, `ls_struct`.

## Cách làm việc

- **Giao tiếp**: tiếng Việt; giữ nguyên thuật ngữ SAP/ABAP tiếng Anh (Internal Table, Field Symbol, BAdI...). Comment trong code bằng tiếng Việt, giải thích **tại sao**.
- **Yêu cầu mới**: trình bày bước 1–3 (phân tích FS, tên artifact, thiết kế + danh sách file kèm đường dẫn) cho người giao việc **trước khi code**. Yêu cầu mơ hồ → hỏi lại, không đoán.
- **Tạo code**: tạo folder → TOP → F01 → Main; header chuẩn ở đầu **mọi** file.
- **Sửa code có sẵn**: object đã có trên hệ thống giữ nguyên tên (không đổi tên để tránh phát sinh transport); thêm dòng vào change log của header.
- **Review**: dùng lệnh `/abap-review` (linter + checklist). Plugin có hook tự chạy linter khi ghi file `.abap`; nếu hook báo lỗi, sửa ngay.
