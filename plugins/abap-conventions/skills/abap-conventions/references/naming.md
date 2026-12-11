# Naming Convention

## 1. Short code chức năng trong FS

FS ghi mã chức năng dạng `Z<MOD><LOẠI><NN>`. Short code là mã nghiệp vụ, **không phải** tên object thật;
tên object được dựng từ short code theo các mục bên dưới.

| Module (MOD) | Ý nghĩa | Loại | Ý nghĩa |
|---|---|---|---|
| PS | Project System | R | Report – Báo cáo |
| IM | Inventory / Materials Management | E | Enhancement / Upload / Conversion |
| PM | Plant Maintenance | F | Form – Biểu mẫu in |
| FI | Financial Accounting | W | Workflow |
| CO | Controlling | SE | Search help Exit |
| FM / PO | Funds Management / Procurement | NN | Số thứ tự 2 chữ số (01, 02 …) |
| MM / SD | Materials Management / Sales & Distribution | | |

Danh sách module cấu hình được (`modules` trong `scripts/abap-lint.config.json`).
Ví dụ: `ZMMR01` = MM – Report – số 01; `ZMMW01` = MM – Workflow – số 01.

## 2. Program & Include

| Object | Quy tắc | Ví dụ |
|---|---|---|
| Program (Executable) | `ZPG_` + short code bỏ chữ Z đầu | `ZMMR01` → `ZPG_MMR01`; `ZPMF02` → `ZPG_PMF02` |
| Program không có FS code | `ZPG_<MOD>_<TÊN>` | `ZPG_MM_APPROVAL_JOB`, `ZPG_UPLOAD_TABLE` |
| TOP Include | `ZIN_<code>_TOP` hoặc `ZIN_PG_<code>_TOP` | `ZIN_MMR01_TOP`, `ZIN_PG_PMF02_TOP` |
| FORM Include | `ZIN_<code>_F01` hoặc `ZIN_PG_<code>_F01` | `ZIN_MMR01_F01`, `ZIN_PG_PMF02_F01` |
| Unit Test Include | `…_UT` | `ZIN_PG_SDR07_UT` |
| Dynpro modules | `…_O01` (PBO), `…_I01` (PAI) | `ZIN_MMF03_O01`, `ZIN_PG_MMF03_I01` |
| Common Include (dùng chung) | `ZIN_<TÊN>` | `ZIN_COMMON_UTILS` |
| Transaction code | Trùng short code trong FS | `ZMMR01`, `ZPME02` |

### Hai dạng tên Include

Cả hai dạng `ZIN_<code>_*` và `ZIN_PG_<code>_*` đều hợp lệ. Quy tắc bất biến: include **mang tên của program**
và **nằm cùng folder** với program đó. Object mới nên thống nhất một dạng do Technical Lead chốt
(cấu hình `includeStyle` của linter). Object đã có trên hệ thống giữ nguyên tên, không đổi tên để tránh phát sinh transport.

## 3. Data Dictionary (DDIC)

| Object | Pattern | Ví dụ | Tối đa |
|---|---|---|---|
| Transparent Table | `ZTB_<MOD>_<NAME>` | `ZTB_MM_REQ_HDR`, `ZTB_SD_DLV_SCHED` | **16** |
| Structure | `ZST_<NAME>` | `ZST_MMR01_OUTPUT` | 30 |
| Table Type | `ZTT_<NAME>` | `ZTT_MMR01_ITEM` | 30 |
| Data Element | `ZDE_<NAME>` | `ZDE_MM_REQ_STATUS` | 30 |
| Domain | `ZDO_<NAME>` | `ZDO_REQ_GROUP` | 30 |
| Lock Object | `EZ<MOD>_<NAME>` | `EZMM_REQ` | 16 |
| Authorization Object | `Z_<MOD>_<NAME>` | `Z_MM_REQ` | **10** |
| Message Class | `Z<MOD>_<NAME>` | `ZMM_MSG` | 20 |
| Number Range Object | `Z<MOD>_<NAME>` | `ZMM_REQNO` | **10** |

**Bắt buộc đếm ký tự trước khi đề xuất tên table** (giới hạn DDIC 16): `ZTB_SD_DELIVERY_SCHEDULE` (24 ký tự)
không tạo được → viết tắt `ZTB_SD_DLV_SCHED`. Khi FS ghi tên bảng dạng `ZMM_…`, `ZFI_…` thì phải xác nhận lại
và đổi sang prefix `ZTB_`. Field CURR/QUAN phải khai reference field.

Không sửa / extend domain, data element chuẩn SAP (Clean Core) → cắt giá trị cho vừa field chuẩn hoặc dùng field khác.

## 4. Object OO, Function, Enhancement, Form

| Object | Pattern | Ví dụ |
|---|---|---|
| Global Class | `ZCL_<MOD>_<NAME>` | `ZCL_MM_STOCK_HELPER` |
| Exception Class | `ZCX_<MOD>_<NAME>` | `ZCX_MM_VALIDATION` |
| Interface | `ZIF_<NAME>` | `ZIF_SALES_TYPES` |
| Function Group | `ZFG_<MOD>_<NAME>` | `ZFG_MM_UTILS` |
| Function Module | `ZFM_<MOD>_<NAME>` (FM cũ: `Z_<…>`) | `ZFM_MM_GET_STOCK` |
| BAdI Implementation | `Z<MOD>_BADI_<NAME>` | `ZMM_BADI_PO_CHECK` |
| Enhancement Implementation | `ZENH_<MOD>_<NAME>` | `ZENH_MM_GR_POST` |
| Search Help Exit | `Z<MOD>_SHLP_EXIT_<NAME>` | `ZMM_SHLP_EXIT_VENDOR` |
| Smart Form | `ZSMF_<code>` | `ZSMF_MMF02` |
| Template XLSX Workbench | `ZEXCEL_<code>` / `ZEX_<code>` | `ZEXCEL_SDR07` |
| Template SMW0 | `ZPG_<code>_<NAME>_TEMPLATE` | `ZPG_PME02_MAT_TEMPLATE` |
| CDS View | `Z_R_` (raw) / `Z_I_` (interface) / `Z_C_` (consumption) | `Z_I_SalesOrder` |

FM mới luôn dùng `ZFM_<MOD>_<NAME>`; dạng `Z_<…>` chỉ còn ở FM cũ.

## 5. Tên biến trong code

| Phạm vi | Prefix | Ví dụ |
|---|---|---|
| Local | `lv_` value, `ls_` structure, `lt_` table, `lr_` reference, `lo_` object | `lv_budget_amt`, `lt_wbs_list` |
| Global / attribute | `gv_`, `gs_`, `gt_`, `go_`; `mo_` (member object trong class) | `gt_output`, `gv_err_msg` |
| Tham số | `iv_/is_/it_` importing, `ev_/es_/et_` exporting, `cv_` changing, `rv_/rs_/rt_` returning | `iv_pspnr`, `rt_items` |
| Constant | `c_` / `co_` | `c_max_rows`, `co_status_open` |
| Selection screen | `p_` parameter, `s_` select-option, `rb_` radio, `cb_` checkbox | `p_bukrs`, `s_pspnr` |
| Type local | `ty_` / `gty_` (structure), `tt_` / `gtt_` (table) | `ty_output`, `tt_output` |

Áp dụng thêm:
- Tham số FORM: `USING` dùng `iv_/is_/it_`, `CHANGING` dùng `cv_/cs_/ct_` (ví dụ `FORM get_balance USING iv_gjahr TYPE gjahr`).
  Ngoại lệ: tham số FORM callback ALV theo quy ước SAP (`r_ucomm`, `rs_selfield`, `rt_extab`).
- Inline declaration vẫn theo prefix: `DATA(lv_count)`, `INTO TABLE @DATA(lt_ekpo)`.
- Field-symbol: không bắt buộc; khuyến nghị `<ls_...>`/`<lv_...>` hoặc tên ngắn có nghĩa.

Tên phải diễn đạt nghĩa nghiệp vụ; **không** dùng tên chung chung như `lv_data`, `lt_temp`, `ls_struct`.

## 6. Tên file / folder

| Loại file | Quy tắc | Ví dụ |
|---|---|---|
| Program, include, class, FM | `<TÊN OBJECT>.abap` viết HOA (A–Z, 0–9, _) | `ZPG_MMR01.abap`, `ZIN_MMR01_TOP.abap` |
| Mô tả DDIC (tạo tay ở SE11) | Tiền tố theo loại: `TABLE_`, `DE_`, `DOMAIN_`, `LOCK_`, `AUTH_`, `NRO_`, `MSGCL_` | `TABLE_ZTB_MM_REQ_HDR.abap`, `LOCK_EZMM_REQ.abap` |
| Enhancement theo FS | Mã điểm mở rộng theo FS | `E1_...`, `E5A_...` |
| CDS | `<tên CDS>.ddls.abap` | `Z_C_SalesOrder.ddls.abap` |
| Folder | Tên program; gói nhiều object dùng folder gói (`ZMMW01/`) với folder con cho từng program; class/interface/CDS độc lập để trong `classes/`, `interfaces/`, `cds/` | `ZPG_MMR01/`, `ZMMW01/ZPG_MM_INBOX/` |
