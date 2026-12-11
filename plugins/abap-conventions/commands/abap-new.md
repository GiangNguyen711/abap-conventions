---
description: Tạo chương trình ABAP mới theo quy chuẩn của đội (phân tích FS → đặt tên → thiết kế → tạo folder + TOP/F01/Main)
argument-hint: "<short code FS, vd ZMMR05> [mô tả hoặc đường dẫn file FS]"
---

Tạo chương trình ABAP mới theo skill **abap-conventions** cho: `$ARGUMENTS`

Làm đúng quy trình 9 bước (`references/workflow.md`). Trong lệnh này thực hiện bước 1–4:

## Bước 1 — Phân tích FS
- Nếu có file FS (trong `FS/` hoặc đường dẫn được đưa): đọc và cross-check từng dòng.
- Xác định input (selection screen), output (ALV / Excel / Smart Form), bảng/CDS liên quan, auth object.
- Liệt kê mâu thuẫn / điểm mơ hồ (độ dài field, tên bảng sai prefix, auth object sai...). **Không đoán** — đặt câu hỏi.

## Bước 2 — Xác định artifact & tên (theo `references/naming.md`)
- Mặc định: Classical Report 3 file. Chỉ dùng Global Class / CDS khi người dùng yêu cầu rõ.
- Program: `ZPG_` + short code bỏ chữ Z đầu (vd `ZMMR05` → `ZPG_MMR05`).
- Include: `ZIN_PG_<code>_TOP/F01` hoặc `ZIN_<code>_TOP/F01` theo dạng đội đã chốt (cấu hình `includeStyle` của linter); chưa chốt thì hỏi người dùng.
- DDIC (nếu có): `ZTB_` (đếm ký tự, ≤ 16), `ZST_`, `ZTT_`, `ZDE_`, `ZDO_`, lock `EZ<MOD>_`, auth `Z_<MOD>_` (≤ 10).
- T-code = short code.

## Bước 3 — Thiết kế kỹ thuật
- Luồng dữ liệu DB → xử lý → output; danh sách FORM chính.
- Danh sách file `.abap` kèm **đường dẫn folder đầy đủ** (folder = tên program).
- Nếu có lựa chọn kỹ thuật: 2–3 phương án + trade-off + khuyến nghị.

**Dừng lại sau bước 3**, trình bày bước 1–3 và chờ người dùng duyệt (và trả lời câu hỏi) trước khi code.

## Bước 4 — Coding (sau khi được duyệt)
- Tạo folder `<ZPG_xxx>/` trước, rồi tạo file theo thứ tự **TOP → F01 → (UT) → Main** theo `references/templates.md`.
- Header chuẩn ở mọi file; dòng đầu header ghi đúng tên object của file. Không biết tên developer → để `<Author>`.
- Business logic trong FORM (USING `iv_/it_`, CHANGING `cv_/ct_`), bên trong dùng Modern ABAP; comment tiếng Việt giải thích "tại sao".
- Không thêm field selection screen ngoài FS.
- Sau khi tạo xong: chạy linter (như lệnh `/abap-review` bước 1) trên folder mới và sửa hết ERROR.
- Kết thúc: nhắc các bước tiếp theo — self-review checklist, `/abap-fs-audit`, thứ tự deploy (DDIC → TOP → F01 → Main, activate text elements riêng).
