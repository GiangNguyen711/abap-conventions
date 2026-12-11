# Cấu trúc repository & chương trình

## 1. Môi trường đích & công cụ

| Hạng mục | Quy định |
|---|---|
| Hệ thống | SAP S/4HANA on-premise — hệ thống DEV của dự án |
| Cú pháp | Full ABAP, ưu tiên 7.50+ / strict mode (SELECT list phân cách dấu phẩy, host variable `@`) |
| Công cụ | SE38 (program/include), SE11 (DDIC), SE24 (class), SE37 (FM), SE41/SE51 (GUI status/screen), SMARTFORMS, SMW0, ADT |
| Lưu trữ code | Repository code của đội — mỗi object 1 folder; FS gốc ở folder `FS/` |
| Định dạng file | Chỉ `.abap`; tên file = tên object viết HOA |
| Triển khai | Copy/paste file `.abap` vào SE38/ADT, hoặc SAP GUI Scripting (VBS) qua SE38 — **không dùng SE80 để sửa include** |
| Transport | CTS — gán TR khi save; activate chỉ object của mình |

Bản S/4HANA mới có simplification nhiều bảng (xem `lessons-learned.md`). Tài liệu cộng đồng cho bản cũ hơn
cần kiểm tra lại trên SAP Help Portal đúng bản của hệ thống trước khi áp dụng.

Mặc định viết theo on-premise. Chỉ khi được yêu cầu rõ Global Class / CDS / "Cloud-ready" mới chuyển sang cấu trúc OO
(không INCLUDE/REPORT/FORM, logic trong Global Class + Method, file trong `classes/`, `cds/`).

## 2. Cấu trúc folder

```
<repository code>/
├── CLAUDE.md                         ← quy tắc riêng của repository (nếu có)
├── FS/                               ← FS + template Excel do tư vấn chức năng gửi
├── ZPG_MMR01/                        ← 1 program = 1 folder, tên folder = tên program
│   ├── ZPG_MMR01.abap                ← Main program
│   ├── ZIN_MMR01_TOP.abap            ← TOP include
│   └── ZIN_MMR01_F01.abap            ← FORM include
├── ZPG_SDR07/
│   ├── ZPG_SDR07.abap
│   ├── ZIN_PG_SDR07_TOP.abap
│   ├── ZIN_PG_SDR07_F01.abap
│   └── ZIN_PG_SDR07_UT.abap          ← Unit test include
├── ZPG_MMR03/                        ← chương trình kèm DDIC riêng
│   ├── TABLE_ZTB_MM_REQ_HDR.abap     ← mô tả DDIC để tạo tay ở SE11
│   ├── DOMAIN_ZDO_REQ_GROUP.abap, DATA_ELEMENTS.abap
│   └── LOCK_EZMM_REQ.abap, AUTH_Z_MM_REQ.abap
├── ZMMW01/                           ← gói workflow nhiều object
│   ├── classes/  ddic/  enhancements/  function_modules/
│   └── ZPG_MM_INBOX/  ZPG_MM_APPROVAL_JOB/  ...
└── ZFG_MM_UTILS/                     ← Function Group dùng chung
```

Quy tắc:
- Tạo folder mới mang tên program **trước** khi tạo file; không đặt include ở gốc hoặc lẫn sang folder khác; không gộp nhiều program vào một folder.
- Gói chức năng nhiều object (workflow, enhancement) gom trong folder gói, mỗi program vẫn có folder con riêng.
- File mô tả DDIC đặt tiền tố theo loại: `TABLE_`, `DE_`, `DOMAIN_`, `LOCK_`, `AUTH_`, `NRO_`, `MSGCL_`; file enhancement đặt mã điểm mở rộng theo FS (`E1_`, `E5A_`, `E6_`…).
- Global Class / Interface / CDS không thuộc program cụ thể đặt trong `classes/`, `interfaces/`, `cds/`.
- Folder cũ đặt theo short code (vd `ZMMR02/` thay vì `ZPG_MMR02/`) là tồn đọng lịch sử; không tạo thêm folder kiểu này.

## 3. Cấu trúc một chương trình (quy tắc 3 file)

| File | Nội dung được phép |
|---|---|
| Main `ZPG_<code>` | Chỉ `REPORT`, các `INCLUDE` và các event (`INITIALIZATION`, `AT SELECTION-SCREEN`, `START-OF-SELECTION`, `END-OF-SELECTION`) gọi `PERFORM`. Không chứa logic nghiệp vụ. |
| TOP | `TYPES`, `DATA` global, `CONSTANTS`, Selection Screen, class definition (nếu có event handler ALV). |
| F01 | Toàn bộ `FORM` và implementation logic. |
| UT | Class test cục bộ `FOR TESTING` (ABAP Unit). |
| O01 / I01 | Module PBO / PAI khi chương trình có dynpro (screen 0100). |

Thứ tự tạo file theo dependency: **TOP → F01 → Main**.

## 4. Phong cách FORM/PERFORM

- Logic nghiệp vụ viết trong `FORM` để thống nhất giữa các báo cáo; **không** tạo local class `LCL_*` / `LCX_*` cho business logic.
- Local class chỉ dùng khi bắt buộc về kỹ thuật, ví dụ event handler của ALV (`CL_SALV_TABLE`, `CL_GUI_ALV_GRID`).
- `FORM` dùng `USING` cho input, `CHANGING` cho output; **không dùng `TABLES`**. Tham số FORM khai `TYPE string` / `TYPE c`, **không** khai `TYPE c LENGTH n`.
- Bên trong FORM vẫn dùng đầy đủ Modern ABAP: `DATA( )` inline, `VALUE #( )`, `FOR … IN`, `COND #( )`, `REDUCE`, string template, `TRY…CATCH`.
- Lỗi ghi vào biến global `gv_err_msg` hoặc `MESSAGE`; caller kiểm tra sau `PERFORM`.

## 5. Header chuẩn của mỗi file

```abap
*&---------------------------------------------------------------------*
*& Report / Include / Class : ZPG_XXX
*& Description              : <Mô tả ngắn bằng tiếng Việt>
*& Author                   : <Tên developer>
*& Created on               : YYYY-MM-DD
*& Object type              : Executable Program / Include / Class Pool
*&---------------------------------------------------------------------*
*& Change log:
*&   YYYY-MM-DD  <Author>  Initial version
*&---------------------------------------------------------------------*
```

- Dòng đầu ghi **đúng tên object của chính file đó** (lỗi hay gặp khi copy file từ chương trình khác: header vẫn ghi tên chương trình cũ).
- Dòng đầu dùng nhãn phù hợp: `Report`, `Include` hoặc `Class` (ví dụ `*& Include                  : ZIN_MMR01_TOP`).
- Không biết tên developer → để placeholder `<Author>` và nhắc người dùng điền.
- Mỗi lần sửa thêm một dòng change log: ngày, người sửa, nội dung.

## 6. Quy tắc Selection Screen

- Validation (tồn tại dữ liệu, phân quyền, khoảng giá trị) đặt ở `AT SELECTION-SCREEN` để lỗi hiện ở status bar và giữ màn hình; **không** đặt ở `START-OF-SELECTION`.
- `SELECT-OPTIONS … FOR` tham chiếu field của work area global (`gs_xxx-field`), không dùng `TABLES`.
- **Không tự thêm field ngoài FS**; input phụ trợ (đường dẫn file…) lấy bằng dialog runtime hoặc constant.
- Field `OBLIGATORY` chặn cả pushbutton (vd nút tải template) → bỏ `OBLIGATORY`, kiểm tra bắt buộc thủ công khi `sy-ucomm = 'ONLI'`.
- Nút tải template đặt trên toolbar (`SELECTION-SCREEN FUNCTION KEY 1`; cần `TABLES sscrfields` — ngoại lệ duy nhất của lệnh cấm `TABLES`).
