# Plugin Claude Code: abap-conventions

Đưa quy chuẩn phát triển ABAP (S/4HANA on-premise) vào Claude Code, để mọi developer dùng chung một bộ quy tắc
đặt tên, cấu trúc chương trình, quy trình làm việc và review.

## Plugin gồm gì

| Thành phần | Tác dụng |
|---|---|
| Skill `abap-conventions` | Claude tự nạp khi viết/sửa/review ABAP: naming, cấu trúc repo & 3 file, chuẩn code & điều cấm, quy trình 9 bước, bài học kỹ thuật, template |
| Lệnh `/abap-new <short code>` | Phân tích FS → đặt tên → thiết kế → (sau khi duyệt) tạo folder + TOP → F01 → Main |
| Lệnh `/abap-review [path]` | Linter + self-review checklist + anti-patterns, báo cáo ERROR/WARNING/INFO |
| Lệnh `/abap-fs-audit <program>` | Bảng đối chiếu requirement FS ↔ vị trí code (bước 6) |
| Agent `abap-reviewer` | Review độc lập, chỉ đọc, dùng khi review nhiều chương trình |
| Hook PostToolUse | Mỗi lần Claude ghi/sửa file `.abap`, chạy linter; có lỗi thì Claude thấy ngay và tự sửa. Với Edit chỉ kiểm tra vùng vừa sửa, nên không bị nhiễu bởi code cũ |

```
abap-claude-plugin/
├── .claude-plugin/marketplace.json
└── plugins/abap-conventions/
    ├── .claude-plugin/plugin.json
    ├── skills/abap-conventions/
    │   ├── SKILL.md
    │   └── references/  naming.md  structure.md  coding-rules.md  workflow.md  lessons-learned.md  templates.md
    ├── commands/  abap-new.md  abap-review.md  abap-fs-audit.md
    ├── agents/    abap-reviewer.md
    ├── hooks/     hooks.json
    └── scripts/   abap-lint.ps1  abap-lint.config.json
```

## Cài đặt

Yêu cầu: Windows có Windows PowerShell 5.1 (có sẵn) — hook và linter chạy bằng `powershell`.
Trên Mac/Linux skill và các lệnh vẫn dùng được, riêng hook không chạy.

- **Claude desktop app**: trang Plugins → Add → tải file zip của folder `plugins/abap-conventions`,
  hoặc thêm marketplace trỏ tới folder `abap-claude-plugin`.
- **Claude Code CLI**:
  ```
  /plugin marketplace add <đường dẫn folder abap-claude-plugin hoặc URL repo git>
  /plugin install abap-conventions@abap-dev
  ```

Mở phiên mới sau khi cài; gõ `/abap-` để thấy các lệnh.

Chia sẻ cho cả đội: đưa folder `abap-claude-plugin` lên Git repo nội bộ hoặc folder dùng chung. Có thể thêm vào
`.claude/settings.json` của repo code để Claude Code tự gợi ý cài:

```json
{
  "extraKnownMarketplaces": {
    "abap-dev": { "source": { "source": "git", "url": "<URL repo git>" } }
  },
  "enabledPlugins": { "abap-conventions@abap-dev": true }
}
```

Cập nhật plugin: tăng `version` trong `plugin.json`, mọi người cập nhật marketplace (`/plugin marketplace update abap-dev`).

## Chạy linter thủ công

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File ".\plugins\abap-conventions\scripts\abap-lint.ps1" -Path "D:\Code Abap\ZPG_MMR01"
```

Tham số: `-Path` (nhiều file/folder), `-MinSeverity WARNING|ERROR`, `-Json`. Exit code 1 nếu còn ERROR.

Linter kiểm tra: tên program/include/class/FM/DDIC, vị trí folder, header chuẩn (và tên trong header khớp tên file),
prefix biến/tham số/constant/type/selection screen, tên chung chung (`lv_data`, `lt_temp`), `SELECT *`, SELECT trong LOOP,
FAE thiếu guard, `SELECT SINGLE … ORDER BY`, INTO không ở cuối, `TABLES`, `HEADER LINE`, keyword viết thường,
cú pháp cổ điển (`MOVE-CORRESPONDING`, `CONCATENATE`, `ADD`, `CREATE OBJECT`…), REGEX POSIX, `CATCH cx_root` rỗng,
cấu trúc Main/TOP/F01, local class không phải event handler, FORM dùng `TABLES` / `TYPE c LENGTH n`, hardcode `sy-uname`,
`BREAK-POINT`. Danh sách mã quy tắc: `skills/abap-conventions/references/coding-rules.md`.

Những gì linter **không** kiểm được (Claude/agent review thủ công): đúng FS, authorization đúng object, độ dài field,
lock end-to-end, comment tiếng Việt, các bẫy trong bài học kỹ thuật.

## Tuỳ chỉnh

- Sửa quy tắc cho cả đội: `scripts/abap-lint.config.json` (module, pattern tên, độ dài, mức cảnh báo của hook, tắt rule).
- Ghi đè riêng cho một repo: tạo `.abap-lint.json` ở gốc repo code, chỉ cần các khoá muốn đổi, ví dụ:
  ```json
  { "includeStyle": "ZIN_PG_", "disabledRules": ["MOD-03"], "severityOverrides": { "NAM-08": "INFO" } }
  ```
- `includeStyle`: `any` (mặc định, chấp nhận cả `ZIN_` và `ZIN_PG_`), `ZIN_PG_`, `ZIN_`, hoặc `by-module`
  (theo `includeStyleByModule`, module không có trong danh sách dùng `includeStyleDefault`).
- `hookMinSeverity`: `WARNING` (mặc định) hoặc `ERROR` nếu muốn hook chỉ chặn lỗi nặng.
