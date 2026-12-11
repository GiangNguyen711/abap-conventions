#requires -Version 5.1
<#
.SYNOPSIS
  Linter quy chuẩn phát triển ABAP (plugin abap-conventions).

.DESCRIPTION
  Chế độ CLI : abap-lint.ps1 -Path <file|folder> [-Path ...] [-Json] [-MinSeverity WARNING]
  Chế độ hook: không truyền -Path; đọc JSON PostToolUse của Claude Code từ stdin.
               Với Edit/MultiEdit chỉ báo lỗi trong vùng code vừa sửa.
  Cấu hình   : abap-lint.config.json cạnh script; ghi đè bằng <project>/.abap-lint.json.
  Exit code  : CLI 1 nếu có ERROR; hook 2 nếu có lỗi >= hookMinSeverity (Claude sẽ đọc stderr).

.EXAMPLE
  powershell -NoProfile -ExecutionPolicy Bypass -File abap-lint.ps1 -Path "D:\Code Abap\ZPG_MMR01"
#>
[CmdletBinding()]
param(
  [string[]]$Path,
  [switch]$Json,
  [string]$ConfigPath,
  [ValidateSet('INFO', 'WARNING', 'ERROR')][string]$MinSeverity = 'INFO'
)

$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false) } catch { }

$script:SevRank = @{ 'INFO' = 1; 'WARNING' = 2; 'ERROR' = 3 }
$script:CollapseRules = @('FMT-01', 'FMT-04', 'STR-01', 'STR-02', 'MOD-03', 'MOD-09')

$script:KeywordSet = New-Object 'System.Collections.Generic.HashSet[string]'
foreach ($kw in @(
    'DATA', 'TYPES', 'CONSTANTS', 'STATICS', 'CLASS-DATA', 'FIELD-SYMBOLS', 'PARAMETERS', 'SELECT-OPTIONS',
    'SELECTION-SCREEN', 'TABLES', 'IF', 'ELSE', 'ELSEIF', 'ENDIF', 'CASE', 'WHEN', 'ENDCASE', 'LOOP', 'ENDLOOP',
    'DO', 'ENDDO', 'WHILE', 'ENDWHILE', 'SELECT', 'ENDSELECT', 'INSERT', 'UPDATE', 'MODIFY', 'DELETE',
    'APPEND', 'COLLECT', 'READ', 'SORT', 'CLEAR', 'FREE', 'REFRESH', 'MOVE', 'MOVE-CORRESPONDING', 'CONCATENATE',
    'SPLIT', 'CONDENSE', 'TRANSLATE', 'REPLACE', 'FIND', 'SHIFT', 'WRITE', 'FORMAT', 'ULINE', 'SKIP', 'NEW-LINE',
    'FORM', 'ENDFORM', 'PERFORM', 'METHOD', 'ENDMETHOD', 'METHODS', 'CLASS-METHODS', 'CLASS', 'ENDCLASS',
    'INTERFACE', 'ENDINTERFACE', 'INTERFACES', 'PUBLIC', 'PROTECTED', 'PRIVATE', 'EVENTS', 'ALIASES',
    'FUNCTION', 'ENDFUNCTION', 'CALL', 'SUBMIT', 'LEAVE', 'SET', 'GET', 'MESSAGE', 'RAISE', 'TRY', 'CATCH',
    'CLEANUP', 'ENDTRY', 'RETURN', 'EXIT', 'CHECK', 'CONTINUE', 'ASSIGN', 'UNASSIGN', 'CREATE', 'AUTHORITY-CHECK',
    'COMMIT', 'ROLLBACK', 'REPORT', 'PROGRAM', 'INCLUDE', 'INITIALIZATION', 'START-OF-SELECTION',
    'END-OF-SELECTION', 'TOP-OF-PAGE', 'AT', 'ENDAT', 'MODULE', 'ENDMODULE', 'OPEN', 'CLOSE', 'TRANSFER',
    'EXPORT', 'IMPORT', 'WAIT', 'ASSERT', 'FETCH', 'ENHANCEMENT', 'ENDENHANCEMENT', 'TYPE-POOLS', 'DEFINE',
    'END-OF-DEFINITION', 'ADD', 'SUBTRACT', 'MULTIPLY', 'DIVIDE', 'COMPUTE', 'DESCRIBE', 'GENERATE',
    'ENDPROVIDE', 'PROVIDE', 'EXEC', 'ENDEXEC', 'FUNCTION-POOL', 'CONTROLS', 'RANGES', 'LOAD-OF-PROGRAM'
  )) { [void]$script:KeywordSet.Add($kw) }

# ---------------------------------------------------------------- config

function Get-Prop($Obj, [string]$Name) {
  if ($null -eq $Obj) { return $null }
  $p = $Obj.PSObject.Properties[$Name]
  if ($p) { return $p.Value }
  return $null
}

function Read-LintConfig([string]$Explicit) {
  $base = Join-Path $PSScriptRoot 'abap-lint.config.json'
  $cfg = [IO.File]::ReadAllText($base, [Text.Encoding]::UTF8) | ConvertFrom-Json
  $cands = @()
  if ($Explicit) { $cands += $Explicit }
  $proj = $env:CLAUDE_PROJECT_DIR
  if (-not $proj) { $proj = (Get-Location).Path }
  $cands += (Join-Path $proj '.abap-lint.json')
  foreach ($c in $cands) {
    if ($c -and (Test-Path -LiteralPath $c)) {
      $over = [IO.File]::ReadAllText($c, [Text.Encoding]::UTF8) | ConvertFrom-Json
      foreach ($p in $over.PSObject.Properties) {
        if ($cfg.PSObject.Properties[$p.Name]) { $cfg.($p.Name) = $p.Value }
        else { $cfg | Add-Member -NotePropertyName $p.Name -NotePropertyValue $p.Value }
      }
      break
    }
  }
  return $cfg
}

function Get-Pattern([string]$Key) {
  $p = Get-Prop $script:Cfg.objectPatterns $Key
  if (-not $p) { return $null }
  return $p.Replace('{MOD}', '(' + (@($script:Cfg.modules) -join '|') + ')')
}

# ---------------------------------------------------------------- findings

function Add-Finding([string]$Rule, [string]$Severity, [int]$Line, [int]$EndLine, [string]$Message) {
  if (@($script:Cfg.disabledRules) -contains $Rule) { return }
  $ov = Get-Prop $script:Cfg.severityOverrides $Rule
  if ($ov) { $Severity = $ov }
  if ($EndLine -lt $Line) { $EndLine = $Line }
  $script:Findings.Add([pscustomobject]@{
      File = $script:CurrentFile; Line = $Line; EndLine = $EndLine
      Severity = $Severity; Rule = $Rule; Message = $Message
    })
}

function Test-LenLimit([string]$Name, [string]$Key, [int]$Line, [string]$Label) {
  $max = Get-Prop $script:Cfg.maxNameLength $Key
  if ($max -and $Name.Length -gt [int]$max) {
    Add-Finding 'NAM-07' 'ERROR' $Line $Line ("{0} '{1}' dài {2} ký tự, vượt giới hạn {3}." -f $Label, $Name, $Name.Length, $max)
  }
}

# ---------------------------------------------------------------- tokenizer

# Trả về @(code giữ literal, code đã che literal) — cùng độ dài; comment bị bỏ.
function Split-AbapLine([string]$Line) {
  if ($Line.Length -gt 0 -and $Line[0] -eq '*') { return , @('', '') }
  if ($Line.IndexOfAny([char[]]@([char]39, [char]34, [char]96, [char]124)) -lt 0) { return , @($Line, $Line) }
  $raw = New-Object System.Text.StringBuilder
  $mask = New-Object System.Text.StringBuilder
  $q = [char]0
  $n = $Line.Length
  for ($i = 0; $i -lt $n; $i++) {
    $ch = $Line[$i]
    if ($q -ne [char]0) {
      if ($q -eq [char]124 -and $ch -eq [char]92 -and ($i + 1) -lt $n) {
        [void]$raw.Append($ch).Append($Line[$i + 1]); [void]$mask.Append('SS'); $i++; continue
      }
      if ($ch -eq $q) {
        if ($q -ne [char]124 -and ($i + 1) -lt $n -and $Line[$i + 1] -eq $q) {
          [void]$raw.Append($ch).Append($ch); [void]$mask.Append('SS'); $i++; continue
        }
        [void]$raw.Append($ch); [void]$mask.Append($ch); $q = [char]0; continue
      }
      [void]$raw.Append($ch); [void]$mask.Append('S'); continue
    }
    if ($ch -eq [char]34) { break }
    if ($ch -eq [char]39 -or $ch -eq [char]96 -or $ch -eq [char]124) { $q = $ch }
    [void]$raw.Append($ch); [void]$mask.Append($ch)
  }
  return , @($raw.ToString(), $mask.ToString())
}

function Get-Statements {
  $list = New-Object System.Collections.Generic.List[object]
  $bufRaw = New-Object System.Text.StringBuilder
  $bufMask = New-Object System.Text.StringBuilder
  $start = 0
  $count = $script:Lines.Count
  $script:MaskLines = New-Object string[] $count
  $emit = {
    param($endLine)
    $m = ($bufMask.ToString() -replace '\s+', ' ').Trim()
    if ($m) {
      $r = ($bufRaw.ToString() -replace '\s+', ' ').Trim()
      $up = $m.ToUpperInvariant()
      $list.Add([pscustomobject]@{ Start = $start; End = $endLine; Mask = $m; Raw = $r; Up = $up })
    }
  }
  for ($ln = 0; $ln -lt $count; $ln++) {
    $parts = Split-AbapLine $script:Lines[$ln]
    $raw = $parts[0]; $mask = $parts[1]
    $script:MaskLines[$ln] = $mask
    $pos = 0
    for ($i = 0; $i -lt $mask.Length; $i++) {
      if ($mask[$i] -eq [char]46 -and (($i + 1) -ge $mask.Length -or [char]::IsWhiteSpace($mask[$i + 1]))) {
        $segM = $mask.Substring($pos, $i - $pos)
        if ($segM.Trim() -and $start -eq 0) { $start = $ln + 1 }
        [void]$bufMask.Append(' ').Append($segM)
        [void]$bufRaw.Append(' ').Append($raw.Substring($pos, $i - $pos))
        if ($start -eq 0) { $start = $ln + 1 }
        & $emit ($ln + 1)
        [void]$bufMask.Clear(); [void]$bufRaw.Clear(); $start = 0
        $pos = $i + 1
      }
    }
    if ($pos -lt $mask.Length) {
      $segM = $mask.Substring($pos)
      if ($segM.Trim() -and $start -eq 0) { $start = $ln + 1 }
      [void]$bufMask.Append(' ').Append($segM)
      [void]$bufRaw.Append(' ').Append($raw.Substring($pos))
    }
  }
  if ($start -gt 0) { & $emit $count }
  return , $list
}

function Split-TopLevel([string]$Text) {
  $parts = New-Object System.Collections.Generic.List[string]
  $depth = 0
  $sb = New-Object System.Text.StringBuilder
  foreach ($ch in $Text.ToCharArray()) {
    if ($ch -eq [char]40) { $depth++ }
    elseif ($ch -eq [char]41 -and $depth -gt 0) { $depth-- }
    if ($ch -eq [char]44 -and $depth -eq 0) { $parts.Add($sb.ToString().Trim()); [void]$sb.Clear(); continue }
    [void]$sb.Append($ch)
  }
  if ($sb.Length -gt 0) { $parts.Add($sb.ToString().Trim()) }
  return , $parts.ToArray()
}

function Find-NameLine([string]$Name, [int]$Start, [int]$End) {
  if (-not $Name) { return $Start }
  $rx = New-Object regex ('(?<![\w<])' + [regex]::Escape($Name) + '(?![\w])'), 'IgnoreCase'
  for ($i = $Start; $i -le $End -and $i -le $script:MaskLines.Count; $i++) {
    if ($i -ge 1 -and $rx.IsMatch([string]$script:MaskLines[$i - 1])) { return $i }
  }
  return $Start
}

# ---------------------------------------------------------------- naming helpers

function Get-TypeKind([string]$Rest) {
  $r = ' ' + $Rest.ToUpperInvariant() + ' '
  if ($r -match '\bRANGE\s+OF\b') { return 'range' }
  if ($r -match '\bREF\s+TO\s+DATA\b') { return 'dref' }
  if ($r -match '\bREF\s+TO\b') { return 'ref' }
  if ($r -match '\bTABLE\s+OF\b' -or $r -match '\b(STANDARD|SORTED|HASHED|INDEX|ANY)\s+TABLE\b' -or $r -match '^\s*(TYPE|LIKE)\s+TABLE\b') { return 't' }
  if ($r -match '^\s*TYPE\s+(G?TT_|ZTT_)') { return 't' }
  if ($r -match '^\s*TYPE\s+G?TY_') { return 'vs' }
  if ($r -match '^\s*TYPE\s+ZST_') { return 's' }
  if ($r -match '^\s*TYPE\s+(ABAP_BOOL|STRING|XSTRING|I|INT8|P|C|N|D|T|F|X|DECFLOAT16|DECFLOAT34|UTCLONG|DATS|TIMS|CHAR\d+|NUMC\d+|SY-\w+|SYST-\w+|ZDE_\w+)\b') { return 'v' }
  return ''
}

function Test-TypeLetter([string]$Letter, [string]$Kind) {
  switch ($Kind) {
    'range' { return @('t', 'r') -contains $Letter }
    'dref' { return $Letter -eq 'r' }
    'ref' { return @('o', 'r') -contains $Letter }
    't' { return @('t', 'r') -contains $Letter }
    'vs' { return @('v', 's') -contains $Letter }
    's' { return $Letter -eq 's' }
    'v' { return $Letter -eq 'v' }
  }
  return $true
}

function Get-KindHint([string]$Kind) {
  switch ($Kind) {
    'range' { return 't hoặc r (range)' }
    'dref' { return 'r (reference)' }
    'ref' { return 'o (object) hoặc r (reference)' }
    't' { return 't (table)' }
    'vs' { return 'v hoặc s' }
    's' { return 's (structure)' }
    'v' { return 'v (value)' }
  }
  return ''
}

function Test-GenericName([string]$Suffix, [string]$Name, [int]$Line) {
  if (@($script:Cfg.genericNames) -contains $Suffix.ToLowerInvariant()) {
    Add-Finding 'NAM-08' 'WARNING' $Line $Line ("Tên '{0}' chung chung; đặt tên theo nghĩa nghiệp vụ (vd lt_wbs_list, lv_budget_amt)." -f $Name)
  }
}

function Test-VarName([string]$Name, [string[]]$Scopes, [string]$Kind, [int]$Line, [string]$What) {
  $m = [regex]::Match($Name, '^(?<sc>[lgm])(?<tl>[vstro])_(?<rest>\w+)$', 'IgnoreCase')
  $hint = (@($Scopes | ForEach-Object { "$($_)v_/$($_)s_/$($_)t_/$($_)r_/$($_)o_" }) -join ' hoặc ')
  if (-not $m.Success) {
    Add-Finding 'NAM-02' 'ERROR' $Line $Line ("{0} '{1}' thiếu prefix chuẩn ({2})." -f $What, $Name, $hint)
    return
  }
  $sc = $m.Groups['sc'].Value.ToLowerInvariant()
  $tl = $m.Groups['tl'].Value.ToLowerInvariant()
  if ($Scopes -notcontains $sc) {
    Add-Finding 'NAM-02' 'WARNING' $Line $Line ("{0} '{1}' sai phạm vi: ở đây dùng {2}." -f $What, $Name, $hint)
  }
  if ($Kind -and $Kind -ne '?' -and -not (Test-TypeLetter $tl $Kind)) {
    Add-Finding 'NAM-02' 'WARNING' $Line $Line ("{0} '{1}' sai ký tự loại: kiểu dữ liệu cần {2}." -f $What, $Name, (Get-KindHint $Kind))
  }
  Test-GenericName $m.Groups['rest'].Value $Name $Line
}

function Test-ParamName([string]$Name, [string]$Section, [string]$Kind, [int]$Line, [string]$What) {
  if (@($script:Cfg.allowedParamNames) -contains $Name.ToLowerInvariant()) { return }
  $m =[regex]::Match($Name, '^(?<sc>[iecr])(?<tl>[vstro])_(?<rest>\w+)$', 'IgnoreCase')
  $hint = "$($Section)v_/$($Section)s_/$($Section)t_/$($Section)r_/$($Section)o_"
  if (-not $m.Success -or $m.Groups['sc'].Value.ToLowerInvariant() -ne $Section) {
    Add-Finding 'NAM-05' 'WARNING' $Line $Line ("Tham số {0} '{1}' nên đặt {2}." -f $What, $Name, $hint)
    return
  }
  $tl = $m.Groups['tl'].Value.ToLowerInvariant()
  if ($Kind -and -not (Test-TypeLetter $tl $Kind)) {
    Add-Finding 'NAM-05' 'WARNING' $Line $Line ("Tham số '{0}' sai ký tự loại: kiểu dữ liệu cần {1}." -f $Name, (Get-KindHint $Kind))
  }
  Test-GenericName $m.Groups['rest'].Value $Name $Line
}

# Duyệt chữ ký METHODS / FORM: trả về danh sách @{Name; Section; Rest}
function Get-SignatureParams([string]$Text, [hashtable]$SectionMap, [string[]]$StopWords) {
  $t = [regex]::Replace($Text, '\b(VALUE|REFERENCE)\(\s*([\w/]+)\s*\)', '$2', 'IgnoreCase')
  $tokens = @($t -split '\s+' | Where-Object { $_ -ne '' })
  $params = New-Object System.Collections.Generic.List[object]
  $section = $null
  for ($k = 0; $k -lt $tokens.Count; $k++) {
    $tk = $tokens[$k].ToUpperInvariant()
    if ($SectionMap.ContainsKey($tk)) { $section = $SectionMap[$tk]; continue }
    if ($StopWords -contains $tk) { $section = $null; continue }
    if ($section -and ($k + 1) -lt $tokens.Count -and $tokens[$k + 1] -match '^(?i)(TYPE|LIKE)$') {
      $params.Add([pscustomobject]@{ Index = $k; Name = $tokens[$k]; Section = $section; Rest = '' })
    }
  }
  for ($p = 0; $p -lt $params.Count; $p++) {
    $from = $params[$p].Index + 1
    $to = $tokens.Count - 1
    if ($p + 1 -lt $params.Count) { $to = $params[$p + 1].Index - 1 }
    for ($j = $from; $j -le $to; $j++) {
      if ($SectionMap.ContainsKey($tokens[$j].ToUpperInvariant()) -or $StopWords -contains $tokens[$j].ToUpperInvariant()) { $to = $j - 1; break }
    }
    if ($to -ge $from) { $params[$p].Rest = ($tokens[$from..$to] -join ' ') }
  }
  return , $params.ToArray()
}

function Test-MethodSignature([string]$Part, $St) {
  $u = ' ' + $Part.ToUpperInvariant() + ' '
  if ($u -match '\sFOR\s' -or $u -match '\sREDEFINITION\s') { return }
  $map = @{ 'IMPORTING' = 'i'; 'EXPORTING' = 'e'; 'CHANGING' = 'c'; 'RETURNING' = 'r' }
  foreach ($prm in (Get-SignatureParams $Part $map @('RAISING', 'EXCEPTIONS'))) {
    $line = Find-NameLine $prm.Name $St.Start $St.End
    Test-ParamName $prm.Name $prm.Section (Get-TypeKind $prm.Rest) $line 'method'
  }
}

function Test-FormSignature($St) {
  $u = $St.Up
  if ($u -match '\bTABLES\b') {
    Add-Finding 'STR-06' 'ERROR' $St.Start $St.End 'FORM không dùng TABLES; dùng USING (input) / CHANGING (output) với table type.'
  }
  if ($u -match '\bTYPE\s+C\s+LENGTH\b') {
    Add-Finding 'STR-06' 'ERROR' $St.Start $St.End 'Tham số FORM khai TYPE string / TYPE c, không khai TYPE c LENGTH n.'
  }
  $map = @{ 'USING' = 'i'; 'CHANGING' = 'c' }
  foreach ($prm in (Get-SignatureParams $St.Mask $map @('RAISING', 'TABLES'))) {
    $line = Find-NameLine $prm.Name $St.Start $St.End
    Test-ParamName $prm.Name $prm.Section (Get-TypeKind $prm.Rest) $line 'FORM'
  }
}

function Test-Declaration($St, [string]$Scope, [ref]$HasEvent) {
  $m = [regex]::Match($St.Mask, '^(?<kw>CLASS-DATA|DATA|STATICS|CONSTANTS|TYPES|PARAMETERS|PARAMETER|SELECT-OPTIONS|CLASS-METHODS|METHODS)(?:\s*:\s*|\s+)(?<body>.*)$', 'IgnoreCase')
  if (-not $m.Success) { return }
  $kw = $m.Groups['kw'].Value.ToUpperInvariant()
  $depth = 0
  foreach ($part in (Split-TopLevel $m.Groups['body'].Value)) {
    if (-not $part) { continue }
    if ($kw -eq 'METHODS' -or $kw -eq 'CLASS-METHODS') {
      if ($part -match '(?i)\bFOR\s+EVENT\b') { $HasEvent.Value = $true }
      Test-MethodSignature $part $St
      continue
    }
    $bm = [regex]::Match($part, '^BEGIN\s+OF\s+(?:ENUM\s+|MESH\s+|COMMON\s+PART\s*)?(?<n>[\w/]*)', 'IgnoreCase')
    $isBegin = $bm.Success
    if ($isBegin) {
      $depth++
      if ($depth -gt 1 -or -not $bm.Groups['n'].Value) { continue }
      $name = $bm.Groups['n'].Value; $rest = 'BEGIN OF'
    }
    elseif ($part -match '^(?i)END\s+OF\b') { if ($depth -gt 0) { $depth-- }; continue }
    elseif ($depth -gt 0) { continue }
    else {
      $nm = [regex]::Match($part, '^(?<n>[\w/]+)(?:\(\d+\))?\s*(?<rest>.*)$')
      if (-not $nm.Success) { continue }
      $name = $nm.Groups['n'].Value; $rest = $nm.Groups['rest'].Value
      if ($name -match '^(?i)INCLUDE$') { continue }
    }
    $line = Find-NameLine $name $St.Start $St.End
    if ($kw -eq 'DATA' -or $kw -eq 'CLASS-DATA' -or $kw -eq 'STATICS') {
      if ($kw -eq 'CLASS-DATA') { $scopes = @('g', 'm') }
      elseif ($kw -eq 'STATICS') { $scopes = @('l') }
      elseif ($Scope -eq 'local') { $scopes = @('l') }
      elseif ($Scope -eq 'classdef' -or $Scope -eq 'intfdef') { $scopes = @('g', 'm') }
      elseif ($script:IsSnippet) { $scopes = @('l', 'g') }
      else { $scopes = @('g') }
      $kind = if ($isBegin) { 's' } else { Get-TypeKind $rest }
      Test-VarName $name $scopes $kind $line 'Biến'
    }
    elseif ($kw -eq 'CONSTANTS') {
      if ($name -notmatch '^(?i)(c|co)_\w+$') {
        if ($name -match '^(?i)(lc|gc|mc)_') {
          Add-Finding 'NAM-03' 'WARNING' $line $line ("Constant '{0}': quy chuẩn dùng c_ hoặc co_ (không dùng lc_/gc_)." -f $name)
        }
        else {
          Add-Finding 'NAM-03' 'ERROR' $line $line ("Constant '{0}' phải có prefix c_ hoặc co_." -f $name)
        }
      }
    }
    elseif ($kw -eq 'TYPES') {
      if ($name -notmatch '^(?i)(ty|gty|tt|gtt)_\w+$') {
        Add-Finding 'NAM-04' 'WARNING' $line $line ("Type '{0}' phải đặt ty_/gty_ (structure) hoặc tt_/gtt_ (table)." -f $name)
      }
      elseif (-not $isBegin) {
        $kind = Get-TypeKind $rest
        if ($name -match '^(?i)g?ty_' -and ($kind -eq 't' -or $kind -eq 'range')) {
          Add-Finding 'NAM-04' 'WARNING' $line $line ("Type '{0}' là table type, nên đặt tt_/gtt_." -f $name)
        }
        elseif ($name -match '^(?i)g?tt_' -and ($kind -eq 'v' -or $kind -eq 'vs' -or $kind -eq 's')) {
          Add-Finding 'NAM-04' 'WARNING' $line $line ("Type '{0}' không phải table type, nên đặt ty_/gty_." -f $name)
        }
      }
    }
    elseif ($kw -eq 'PARAMETERS' -or $kw -eq 'PARAMETER') {
      $pu = $part.ToUpperInvariant()
      if ($name.Length -gt 8) { Add-Finding 'NAM-06' 'ERROR' $line $line ("Parameter '{0}' dài hơn 8 ký tự." -f $name) }
      if ($pu -match '\bRADIOBUTTON\b' -and $name -notmatch '^(?i)rb_') {
        Add-Finding 'NAM-06' 'WARNING' $line $line ("Radio button '{0}' phải đặt rb_." -f $name)
      }
      elseif ($pu -match '\bAS\s+CHECKBOX\b' -and $name -notmatch '^(?i)cb_') {
        Add-Finding 'NAM-06' 'WARNING' $line $line ("Checkbox '{0}' phải đặt cb_." -f $name)
      }
      elseif ($name -notmatch '^(?i)(p|rb|cb)_') {
        Add-Finding 'NAM-06' 'WARNING' $line $line ("Parameter '{0}' phải đặt p_." -f $name)
      }
    }
    elseif ($kw -eq 'SELECT-OPTIONS') {
      if ($name.Length -gt 8) { Add-Finding 'NAM-06' 'ERROR' $line $line ("Select-option '{0}' dài hơn 8 ký tự." -f $name) }
      if ($name -notmatch '^(?i)s_') { Add-Finding 'NAM-06' 'WARNING' $line $line ("Select-option '{0}' phải đặt s_." -f $name) }
    }
  }
}

function Test-ObjectName([string]$Name, [string]$StrictKey, [string]$LooseKey, [string]$LegacyKey, [string]$LenKey, [int]$Line, [string]$Label) {
  $strict = Get-Pattern $StrictKey
  if ($strict -and $Name -match $strict) { Test-LenLimit $Name $LenKey $Line $Label; return }
  $loose = if ($LooseKey) { Get-Pattern $LooseKey } else { $null }
  $legacy = if ($LegacyKey) { Get-Pattern $LegacyKey } else { $null }
  if ($loose -and $Name -match $loose) {
    Add-Finding 'NAM-09' 'INFO' $Line $Line ("{0} '{1}': phần module không thuộc danh sách ({2})." -f $Label, $Name, (@($script:Cfg.modules) -join ', '))
  }
  elseif ($legacy -and $Name -match $legacy) {
    Add-Finding 'NAM-01' 'INFO' $Line $Line ("{0} '{1}' theo dạng cũ; object mới dùng pattern {2}." -f $Label, $Name, (Get-Prop $script:Cfg.objectPatterns $StrictKey))
  }
  else {
    Add-Finding 'NAM-01' 'ERROR' $Line $Line ("{0} '{1}' sai naming convention (pattern {2})." -f $Label, $Name, (Get-Prop $script:Cfg.objectPatterns $StrictKey))
  }
  Test-LenLimit $Name $LenKey $Line $Label
}

# ---------------------------------------------------------------- file-level checks

function Test-FileLevel([string]$File, [string]$Base, [bool]$IsCds) {
  $parent = Split-Path -Leaf (Split-Path -Parent $File)

  if (-not $IsCds -and $Base -cnotmatch '^[A-Z0-9_]+$') {
    Add-Finding 'FILE-02' 'WARNING' 1 1 ("Tên file '{0}.abap' phải là tên object viết HOA (A-Z, 0-9, _)." -f $Base)
  }

  # Vị trí folder
  if ($Base -match '^(?i)ZPG_(?<code>\w+)$') {
    $code = $Matches['code']
    if ($parent -ine $Base) {
      if ($parent -ieq ('Z' + $code)) {
        Add-Finding 'STR-05' 'INFO' 1 1 ("Program nằm trong folder cũ '{0}' (đặt theo short code); chuẩn mới là folder '{1}'." -f $parent, $Base.ToUpperInvariant())
      }
      else {
        Add-Finding 'STR-05' 'ERROR' 1 1 ("Main program phải nằm trong folder trùng tên '{0}/' (đang ở '{1}/')." -f $Base.ToUpperInvariant(), $parent)
      }
    }
  }
  elseif ($Base -match '^(?i)ZIN_(?<pg>PG_)?(?<code>\w+?)_(?<suf>TOP|F\d\d|UT|O\d\d|I\d\d)$') {
    $code = $Matches['code']; $isPg = [bool]$Matches['pg']
    $expected = 'ZPG_' + $code
    if ($parent -ine $expected) {
      if ($parent -ieq ('Z' + $code)) {
        Add-Finding 'STR-05' 'INFO' 1 1 ("Include nằm trong folder cũ '{0}'; chuẩn mới là folder '{1}'." -f $parent, $expected.ToUpperInvariant())
      }
      else {
        Add-Finding 'STR-05' 'ERROR' 1 1 ("Include phải nằm cùng folder với program '{0}/' (đang ở '{1}/')." -f $expected.ToUpperInvariant(), $parent)
      }
    }
    $style = [string]$script:Cfg.includeStyle
    if ($style -and $style -ne 'any') {
      $want = $style
      if ($style -eq 'by-module') {
        $want = [string]$script:Cfg.includeStyleDefault
        $mm = [regex]::Match($code, '^(' + (@($script:Cfg.modules) -join '|') + ')', 'IgnoreCase')
        if ($mm.Success) {
          $byMod = Get-Prop $script:Cfg.includeStyleByModule $mm.Value.ToUpperInvariant()
          if ($byMod) { $want = [string]$byMod }
        }
      }
      $have = if ($isPg) { 'ZIN_PG_' } else { 'ZIN_' }
      if ($have -ne $want) {
        Add-Finding 'NAM-01' 'WARNING' 1 1 ("Include của '{0}' nên dùng dạng {1}<code>_* (cấu hình includeStyle = {2})." -f $code, $want, $style)
      }
    }
  }

  if ($IsCds) { return }

  # Header chuẩn
  $headLines = @($script:Lines | Select-Object -First 20)
  $head = $headLines -join "`n"
  $labels = @('Description', 'Author', 'Created on', 'Object type', 'Change log')
  $missing = @($labels | Where-Object { $head -notmatch ('(?im)^\*.*\b' + [regex]::Escape($_)) })
  if ($missing.Count -eq $labels.Count) {
    Add-Finding 'FMT-02' 'WARNING' 1 1 'Thiếu header chuẩn (Report/Include/Class, Description, Author, Created on, Object type, Change log).'
  }
  elseif ($missing.Count -gt 0) {
    Add-Finding 'FMT-02' 'WARNING' 1 1 ("Header thiếu: {0}." -f ($missing -join ', '))
  }
  for ($i = 0; $i -lt $headLines.Count; $i++) {
    $hm = [regex]::Match([string]$headLines[$i], '^\*&?\s*(?:Report|Include|Class|Program|Function(?:\s+Module)?|Interface)\b[^:\r\n]*?(?::\s*|\s+)(?<n>[Zz][A-Za-z0-9_/]*_[A-Za-z0-9_/]*)', 'IgnoreCase')
    if ($hm.Success) {
      if ($hm.Groups['n'].Value -ine $Base) {
        Add-Finding 'FMT-03' 'ERROR' ($i + 1) ($i + 1) ("Header ghi tên '{0}' nhưng file là '{1}'." -f $hm.Groups['n'].Value, $Base)
      }
      break
    }
  }
}

function Test-DescriptorFile([string]$Base) {
  $dm = [regex]::Match($Base, '^(?<t>TABLE|DE|DOMAIN|LOCK|AUTH|NRO|MSGCL)_(?<n>\w+)$', 'IgnoreCase')
  if (-not $dm.Success) { return $false }
  $n = $dm.Groups['n'].Value
  switch ($dm.Groups['t'].Value.ToUpperInvariant()) {
    'TABLE' { $key = 'table'; $label = 'Table' }
    'DE' { $key = 'dataElement'; $label = 'Data Element' }
    'DOMAIN' { $key = 'domain'; $label = 'Domain' }
    'LOCK' { $key = 'lockObject'; $label = 'Lock Object' }
    'AUTH' { $key = 'authObject'; $label = 'Authorization Object' }
    'NRO' { $key = 'numberRange'; $label = 'Number Range Object' }
    'MSGCL' { $key = 'messageClass'; $label = 'Message Class' }
  }
  $pat = Get-Pattern $key
  if ($pat -and $n -notmatch $pat) {
    Add-Finding 'NAM-01' 'ERROR' 1 1 ("{0} '{1}' sai naming convention (pattern {2})." -f $label, $n, (Get-Prop $script:Cfg.objectPatterns $key))
  }
  Test-LenLimit $n $key 1 $label
  return $true
}

# ---------------------------------------------------------------- main lint

function Invoke-AbapLint([string]$File, [string]$Content, [bool]$FullMode) {
  $script:Findings = New-Object System.Collections.Generic.List[object]
  $script:CurrentFile = $File
  $fileName = [IO.Path]::GetFileName($File)
  $script:Lines = [string[]]($Content -split "`r?`n")

  $isCds = $fileName -match '(?i)\.ddls\.abap$'
  if (-not $isCds -and $fileName -match '(?i)\.(prog|clas|intf|fugr|tabl|dtel|doma|ttyp|msag|enho|enhs|ddls|dcls|bdef|srvd|srvb)\.[a-z]+$') {
    Add-Finding 'FILE-01' 'ERROR' 1 1 ("File '{0}' theo định dạng abapGit; repository chỉ dùng <TÊN OBJECT>.abap." -f $fileName)
    return $script:Findings.ToArray()
  }
  if ($fileName -notmatch '(?i)\.abap$') { return $script:Findings.ToArray() }
  $base = [regex]::Replace($fileName, '(?i)(\.ddls)?\.abap$', '')

  if ($base -match '^(?i)DATA_ELEMENTS') { return $script:Findings.ToArray() }
  if (Test-DescriptorFile $base) { return $script:Findings.ToArray() }

  if ($FullMode) { Test-FileLevel $File $base $isCds }

  if ($isCds) {
    $cm = [regex]::Match($Content, '(?is)define\s+(?:root\s+)?(?:view\s+entity|view|abstract\s+entity|custom\s+entity|table\s+function)\s+(?<n>[\w/]+)')
    if ($cm.Success) {
      $n = $cm.Groups['n'].Value
      $line = ([regex]::Matches($Content.Substring(0, $cm.Index), "`n")).Count + 1
      Test-ObjectName $n 'cds' $null $null 'cds' $line 'CDS View'
      if ($FullMode -and $n -ine $base) {
        Add-Finding 'FILE-02' 'WARNING' $line $line ("Tên file '{0}' khác tên CDS '{1}'." -f $base, $n)
      }
    }
    return $script:Findings.ToArray()
  }

  # File enhancement theo FS (E1_, E5A_...) hoặc có ENHANCEMENT: đoạn code chèn vào code chuẩn, không xác định được phạm vi
  $script:IsSnippet = ($base -match '^(?i)E\d+[A-Z]?_') -or ($Content -match '(?im)^\s*ENHANCEMENT\s')
  $fileKind = 'other'
  if ($base -match '^(?i)ZPG_') { $fileKind = 'main' }
  elseif ($base -match '(?i)_TOP$') { $fileKind = 'top' }
  elseif ($base -match '(?i)_F\d\d$') { $fileKind = 'f01' }

  # Độ dài dòng
  for ($i = 0; $i -lt $script:Lines.Count; $i++) {
    $len = $script:Lines[$i].Length
    if ($len -gt 255) { Add-Finding 'FMT-04' 'ERROR' ($i + 1) ($i + 1) 'Dòng dài hơn 255 ký tự (giới hạn của ABAP editor).' }
    elseif ($len -gt [int]$script:Cfg.maxLineLength) {
      Add-Finding 'FMT-04' 'INFO' ($i + 1) ($i + 1) ("Dòng dài hơn {0} ký tự." -f $script:Cfg.maxLineLength)
    }
  }

  $stmts = Get-Statements
  $scope = 'global'; $inMethod = $false; $loopDepth = 0
  $classIsLocal = $false; $classIsTest = $false; $classLine = 0; $className = ''
  $hasEvent = $false
  $seenTables = New-Object 'System.Collections.Generic.HashSet[string]'
  $dbWrite = '^(UPDATE\s+(?<t>\S+)\s+SET\b|DELETE\s+FROM\s+(?<t>\S+)|(INSERT|MODIFY|UPDATE)\s+(?<t>\S+)\s+FROM\s+(TABLE\b|@)|INSERT\s+INTO\s+(?<t>\S+)\s+VALUES\b)'
  $mainAllowed = '^(REPORT|PROGRAM|INCLUDE|INITIALIZATION|AT|START-OF-SELECTION|END-OF-SELECTION|TOP-OF-PAGE|END-OF-PAGE|LOAD-OF-PROGRAM|PERFORM)\b'

  for ($k = 0; $k -lt $stmts.Count; $k++) {
    $st = $stmts[$k]; $u = $st.Up; $mk = $st.Mask
    $s = $st.Start; $e = $st.End

    # FMT-01: keyword viết thường
    $tok = [regex]::Match($mk, '^[A-Za-z][A-Za-z0-9_\-]*').Value
    if ($tok -and $script:KeywordSet.Contains($tok.ToUpperInvariant()) -and $tok -cne $tok.ToUpperInvariant()) {
      Add-Finding 'FMT-01' 'ERROR' $s $s ("Keyword '{0}' phải VIẾT HOA (Pretty Print: keyword uppercase)." -f $tok)
    }

    # ---------- scope tracking & object names
    if ($u -match '^CLASS\s+(?<n>\S+)\s+DEFINITION\b') {
      $cn = $Matches['n']
      if ($u -notmatch '\b(DEFERRED|LOAD)\b' -and $u -notmatch '\bLOCAL\s+FRIENDS\b') {
        $isGlobal = $u -match '\bDEFINITION\b.*(?<!CREATE )\bPUBLIC\b'
        $scope = 'classdef'; $className = $cn; $classLine = $s; $hasEvent = $false
        $classIsLocal = -not $isGlobal
        $classIsTest = $u -match '\bFOR\s+TESTING\b'
        if ($isGlobal) {
          Test-ObjectName $cn 'classWithModule' 'class' $null 'class' $s 'Global class'
          if ($FullMode -and $base -match '^(?i)ZC[LX]_' -and $cn -ine $base) {
            Add-Finding 'FILE-02' 'WARNING' $s $s ("Tên file '{0}' khác tên class '{1}'." -f $base, $cn)
          }
        }
        elseif ($classIsTest) {
          if ($cn -notmatch (Get-Pattern 'testClass')) { Add-Finding 'NAM-01' 'WARNING' $s $s ("Test class '{0}' nên đặt LTC_<tên>." -f $cn) }
        }
        elseif ($cn -notmatch (Get-Pattern 'localClass')) {
          Add-Finding 'NAM-01' 'WARNING' $s $s ("Local class '{0}' nên đặt LCL_<tên>." -f $cn)
        }
      }
    }
    elseif ($u -match '^CLASS\s+(?<n>\S+)\s+IMPLEMENTATION\b') { $scope = 'classimpl'; $className = $Matches['n'] }
    elseif ($u -match '^ENDCLASS\b') {
      if ($scope -eq 'classdef' -and $classIsLocal -and -not $classIsTest -and -not $hasEvent) {
        Add-Finding 'STR-04' 'WARNING' $classLine $classLine ("Local class '{0}' không phải event handler ALV: business logic viết bằng FORM/PERFORM." -f $className)
      }
      $scope = 'global'
    }
    elseif ($u -match '^INTERFACE\s+(?<n>\S+)' -and $u -notmatch '\b(DEFERRED|LOAD)\b') {
      $ifName = [regex]::Match($u, '^INTERFACE\s+(?<n>\S+)').Groups['n'].Value
      $scope = 'intfdef'
      if ($u -match '\bPUBLIC\b') { Test-ObjectName $ifName 'interface' $null $null 'interface' $s 'Interface' }
    }
    elseif ($u -match '^ENDINTERFACE\b') { $scope = 'global' }
    elseif ($u -match '^METHOD\s+\S+') { $scope = 'local'; $inMethod = $true; $loopDepth = 0 }
    elseif ($u -match '^ENDMETHOD\b') { $scope = 'classimpl'; $inMethod = $false }
    elseif ($u -match '^FORM\s+\S+') {
      if ($fileKind -eq 'top' -or $fileKind -eq 'main') {
        Add-Finding 'STR-03' 'WARNING' $s $s 'FORM phải nằm trong include F01, không nằm trong TOP/Main.'
      }
      Test-FormSignature $st
      $scope = 'local'; $loopDepth = 0
    }
    elseif ($u -match '^ENDFORM\b') { $scope = 'global' }
    elseif ($u -match '^FUNCTION\s+(?<n>[\w/]+)') {
      Test-ObjectName $Matches['n'] 'function' 'functionLoose' 'functionLegacy' 'function' $s 'Function Module'
      $scope = 'local'; $loopDepth = 0
    }
    elseif ($u -match '^ENDFUNCTION\b') { $scope = 'global' }
    elseif ($u -match '^FUNCTION-POOL\s+(?<n>[\w/]+)') {
      Test-ObjectName $Matches['n'] 'functionPool' 'functionPoolLoose' $null 'functionPool' $s 'Function Group'
    }
    elseif ($u -match '^(REPORT|PROGRAM)\s+(?<n>[\w/]+)') {
      $rn = $Matches['n']
      if ($rn -notmatch (Get-Pattern 'program')) {
        Add-Finding 'NAM-01' 'ERROR' $s $s ("Program '{0}' thiếu prefix ZPG_ (ZPG_ + short code bỏ chữ Z đầu, vd ZMMR01 -> ZPG_MMR01)." -f $rn)
      }
      elseif ($fileKind -eq 'main' -and $rn -ine $base) {
        Add-Finding 'NAM-01' 'WARNING' $s $s ("REPORT '{0}' khác tên file '{1}'." -f $rn, $base)
      }
      Test-LenLimit $rn 'program' $s 'Program'
    }

    # ---------- loop depth
    if ($u -match '^(LOOP|DO|WHILE)(\s|$)') { $loopDepth++ }
    elseif ($u -match '^(ENDLOOP|ENDDO|ENDWHILE)\b') { if ($loopDepth -gt 0) { $loopDepth-- } }

    # ---------- cấu trúc file
    if ($fileKind -eq 'main' -and $scope -eq 'global' -and $u -notmatch $mainAllowed -and $u -notmatch '^(FORM|ENDFORM|CLASS|ENDCLASS)\b') {
      Add-Finding 'STR-01' 'WARNING' $s $e 'Main program chỉ chứa REPORT, INCLUDE, event và PERFORM; chuyển logic/khai báo sang TOP/F01.'
    }
    if ($fileKind -eq 'f01' -and $scope -eq 'global' -and $u -match '^(DATA|TYPES|CONSTANTS|CLASS-DATA|PARAMETERS|SELECT-OPTIONS|SELECTION-SCREEN|TABLES)\b') {
      Add-Finding 'STR-02' 'WARNING' $s $e 'Khai báo global / selection screen phải đặt trong include TOP, không đặt trong F01.'
    }

    # ---------- khai báo & tên biến
    $he = $hasEvent
    Test-Declaration $st $scope ([ref]$he)
    $hasEvent = $he
    foreach ($im in [regex]::Matches($mk, '\b(DATA|FINAL)\(\s*(?<n>[\w/]+)\s*\)', 'IgnoreCase')) {
      $nm = $im.Groups['n'].Value
      $scopes = if ($scope -eq 'local') { @('l') } else { @('l', 'g') }
      $after = $mk.Substring($im.Index + $im.Length)
      $before = $mk.Substring(0, $im.Index)
      $kind = '?'
      if ($after -match '^(?i)\s*=\s*NEW\s+(Z?CL_|LCL_|Z?CX_)') { $kind = 'ref' }
      elseif ($before -match '(?i)\b(INTO|APPENDING)\s+(CORRESPONDING\s+FIELDS\s+OF\s+)?TABLE\s+@?$') { $kind = 't' }
      Test-VarName $nm $scopes $kind (Find-NameLine $nm $s $e) 'Biến inline'
    }

    # ---------- Open SQL
    $isSelect = $u -match '^SELECT\b'
    if ($u -match '^SELECT\s+(SINGLE\s+)?(FOR\s+UPDATE\s+)?(DISTINCT\s+)?\*' -or ($isSelect -and $u -match '\bFIELDS\s+\*')) {
      Add-Finding 'SQL-01' 'ERROR' $s $e 'Cấm SELECT * / SELECT SINGLE *: liệt kê cột cần dùng.'
    }
    if ($loopDepth -gt 0 -and ($isSelect -or $u -match $dbWrite)) {
      Add-Finding 'SQL-02' 'ERROR' $s $e 'Truy cập DB bên trong LOOP/DO/WHILE: gom key, dùng FOR ALL ENTRIES / JOIN, đọc trước vào HASHED TABLE.'
    }
    $fae = [regex]::Match($u, '\bFOR\s+ALL\s+ENTRIES\s+IN\s+@?(?<t>[\w\-<>~]+)')
    if ($fae.Success) {
      $tab = $fae.Groups['t'].Value -replace '\[\]$', ''
      $esc = [regex]::Escape($tab)
      $guard = '(?<![\w\-])' + $esc + '(\[\])?\s+IS\s+(NOT\s+)?INITIAL|LINES\(\s*' + $esc + '(\[\])?\s*\)'
      $found = $false
      for ($j = $k - 1; $j -ge [Math]::Max(0, $k - 15); $j--) { if ($stmts[$j].Up -match $guard) { $found = $true; break } }
      if (-not $found) {
        Add-Finding 'SQL-03' 'ERROR' $s $e ("FOR ALL ENTRIES IN {0}: thiếu guard bảng rỗng (IF {0} IS NOT INITIAL) ngay trước SELECT." -f $tab.ToLowerInvariant())
      }
    }
    if ($isSelect -and $u -match '^SELECT\s+SINGLE\b' -and $u -match '\bORDER\s+BY\b') {
      Add-Finding 'SQL-04' 'ERROR' $s $e 'SELECT SINGLE ... ORDER BY không hợp lệ: dùng SELECT ... ORDER BY ... INTO ... UP TO 1 ROWS.'
    }
    if ($isSelect) {
      $ix = [regex]::Match($u, '\bINTO\b')
      if ($ix.Success) {
        $afterInto = $u.Substring($ix.Index)
        if ($afterInto -match '\b(FROM|WHERE|GROUP\s+BY|HAVING|ORDER\s+BY|FOR\s+ALL\s+ENTRIES|JOIN)\b') {
          Add-Finding 'SQL-05' 'WARNING' $s $e 'Đặt INTO ở cuối câu SELECT (New Open SQL báo lỗi khi INTO đứng giữa).'
        }
        if ($mk -notmatch '@') {
          Add-Finding 'MOD-06' 'WARNING' $s $e 'SELECT cú pháp cũ: dùng strict mode (cột phân cách dấu phẩy, host variable @).'
        }
      }
    }
    if ($u -match '^EXEC\s+SQL\b') { Add-Finding 'SQL-07' 'ERROR' $s $e 'Không dùng Native SQL (EXEC SQL).' }
    $dw = [regex]::Match($u, $dbWrite)
    if ($dw.Success) {
      $tn = $dw.Groups['t'].Value -replace '^@', ''
      if ($tn -and $tn -notmatch '^(Z|Y|L[VSTRO]_|G[VSTRO]_|M[VSTRO]_|<|\()') {
        Add-Finding 'SQL-07' 'ERROR' $s $e ("Không ghi trực tiếp bảng chuẩn SAP '{0}': dùng BAPI / FM chuẩn." -f $tn)
      }
    }
    foreach ($zt in [regex]::Matches($u, '\bZTB_\w+')) {
      if ($zt.Value.Length -gt 16 -and $seenTables.Add($zt.Value)) {
        Add-Finding 'NAM-07' 'ERROR' $s $e ("Tên table '{0}' dài {1} ký tự, vượt giới hạn DDIC 16." -f $zt.Value, $zt.Value.Length)
      }
    }

    # ---------- cú pháp legacy / modern ABAP
    if ($u -match '^TABLES\b' -and $u -notmatch '^TABLES\s*:?\s*SSCRFIELDS$') {
      Add-Finding 'OBS-01' 'ERROR' $s $e 'Cấm statement TABLES: khai báo work area bằng DATA (SELECT-OPTIONS FOR gs_xxx-field).'
    }
    if ($u -match '\bOCCURS\b' -or $u -match '\bWITH\s+HEADER\s+LINE\b') {
      Add-Finding 'OBS-01' 'ERROR' $s $e 'Cấm internal table HEADER LINE / OCCURS.'
    }
    if ($u -match '^MOVE-CORRESPONDING\b') { Add-Finding 'MOD-02' 'WARNING' $s $e 'Dùng ls_b = CORRESPONDING #( ls_a ) thay MOVE-CORRESPONDING.' }
    if ($u -match '^READ\s+TABLE\b' -and $u -match '\bINTO\b' -and $u -notmatch '\b(ASSIGNING|REFERENCE\s+INTO|TRANSPORTING\s+NO\s+FIELDS)\b') {
      Add-Finding 'MOD-03' 'INFO' $s $e 'Cân nhắc table expression lt_x[ key = ... ] (+ TRY/CATCH hoặc OPTIONAL) thay READ TABLE ... INTO.'
    }
    if ($u -match '^CONCATENATE\b') { Add-Finding 'MOD-05' 'WARNING' $s $e 'Dùng string template |{ a } { b }| thay CONCATENATE.' }
    if (($u -match '^(FIND|REPLACE)\b' -and $u -match '\bREGEX\b' -and $u -notmatch '\bPCRE\b') -or $u -match 'CL_ABAP_REGEX=>CREATE_POSIX') {
      Add-Finding 'MOD-08' 'WARNING' $s $e 'REGEX là POSIX (lỗi thời): dùng PCRE.'
    }
    if ($u -match '^(MOVE|COMPUTE|ADD|SUBTRACT|MULTIPLY|DIVIDE)\s' -or $u -match '^REFRESH\b' -or $u -match '^DESCRIBE\s+TABLE\b.*\bLINES\b' -or $u -match '^CREATE\s+OBJECT\b' -or $u -match '^CALL\s+METHOD\s+(?!\()(?![\w~]*(->|=>)\()') {
      Add-Finding 'MOD-09' 'WARNING' $s $e 'Cú pháp cổ điển: dùng =, +=, CLEAR, lines( ), NEW #( ), gọi method functional.'
    }

    # ---------- method style
    if ($inMethod -and $loopDepth -eq 0 -and $u -match '^(EXIT|CHECK)\b') {
      Add-Finding 'FMT-06' 'WARNING' $s $e 'Không dùng EXIT/CHECK trong method (ngoài loop): dùng RETURN.'
    }

    # ---------- exception
    if ($u -match '^CATCH\b' -and ($k + 1) -lt $stmts.Count -and $stmts[$k + 1].Up -match '^(ENDTRY|CATCH|CLEANUP)\b' -and $mk -notmatch '##NO_HANDLER') {
      if ($u -match '\bCX_ROOT\b') { Add-Finding 'ERR-01' 'ERROR' $s $e 'CATCH cx_root rồi bỏ qua: catch exception cụ thể và báo lỗi.' }
      else { Add-Finding 'ERR-02' 'WARNING' $s $e 'CATCH rỗng: xử lý / báo lỗi, hoặc ghi ##NO_HANDLER kèm comment lý do.' }
    }
    if ($u -match '^SELECT\s+SINGLE\b' -or $u -match '^READ\s+TABLE\b' -or $u -match '^AUTHORITY-CHECK\b' -or ($u -match '^CALL\s+FUNCTION\b' -and $u -match '\bEXCEPTIONS\b')) {
      $ok = $false
      for ($j = $k + 1; $j -le [Math]::Min($stmts.Count - 1, $k + 3); $j++) {
        if ($stmts[$j].Up -match 'SY-SUBRC|\bIS\s+(NOT\s+)?(ASSIGNED|INITIAL|BOUND)\b|LINE_EXISTS|^ASSERT\b') { $ok = $true; break }
      }
      if (-not $ok) { Add-Finding 'ERR-04' 'WARNING' $s $e 'Chưa kiểm tra sy-subrc (hoặc IS ASSIGNED / IS INITIAL) ngay sau lệnh này.' }
    }

    # ---------- bảo mật
    if ($u -match "SY-UNAME\s*(=|EQ|<>|NE)\s*'" -or $u -match "'\S*'\s*(=|EQ|<>|NE)\s*SY-UNAME") {
      Add-Finding 'SEC-01' 'ERROR' $s $e 'Không hardcode user (sy-uname = ''...''): dùng authorization / bảng customizing.'
    }
    if ($st.Raw -match "(?i)\b\w*(PASSWORD|PASSWD|PWD|SECRET|TOKEN|APIKEY|API_KEY)\w*\s*=\s*'[^' ]+'") {
      Add-Finding 'SEC-01' 'ERROR' $s $e 'Không hardcode password / token trong code.'
    }
    if ($u -match '^BREAK-POINT\b' -or $u -match '^BREAK\s+\S+' -or $st.Raw.ToUpperInvariant() -match "^CALL\s+'" -or $u -match '^DEFINE\s' -or $u -match '^ON\s+CHANGE\s+OF\b') {
      Add-Finding 'SEC-02' 'ERROR' $s $e 'Cấm BREAK-POINT / BREAK user / CALL kernel / macro DEFINE / ON CHANGE OF.'
    }
    if ($u -match '^CALL\s+TRANSACTION\b' -and $u -notmatch '\bWITH\s+AUTHORITY-CHECK\b') {
      Add-Finding 'SEC-03' 'ERROR' $s $e 'CALL TRANSACTION phải có WITH AUTHORITY-CHECK.'
    }
  }

  return $script:Findings.ToArray()
}

# ---------------------------------------------------------------- output helpers

function Compress-Findings($Items) {
  $out = New-Object System.Collections.Generic.List[object]
  $groups = @{}
  foreach ($f in $Items) {
    if ($script:CollapseRules -contains $f.Rule) {
      $key = $f.File + '|' + $f.Rule + '|' + $f.Severity
      if (-not $groups.ContainsKey($key)) { $groups[$key] = New-Object System.Collections.Generic.List[object] }
      $groups[$key].Add($f)
    }
    else { $out.Add($f) }
  }
  foreach ($key in $groups.Keys) {
    $g = $groups[$key]
    $first = $g[0]
    if ($g.Count -gt 1) {
      $lines = @($g | Select-Object -First 10 | ForEach-Object { $_.Line }) -join ', '
      $more = if ($g.Count -gt 10) { ', ...' } else { '' }
      $first = [pscustomobject]@{
        File = $first.File; Line = $first.Line; EndLine = $first.EndLine; Severity = $first.Severity; Rule = $first.Rule
        Message = ('{0} [{1} chỗ, dòng {2}{3}]' -f $first.Message, $g.Count, $lines, $more)
      }
    }
    $out.Add($first)
  }
  return , @($out | Sort-Object File, Line)
}

function Format-Finding($f) {
  return ('{0}:{1}: [{2}] {3} {4}' -f $f.File, $f.Line, $f.Severity, $f.Rule, $f.Message)
}

function Get-LineRanges([string]$Content, [string[]]$NewStrings) {
  $norm = $Content -replace "`r`n", "`n"
  $ranges = New-Object System.Collections.Generic.List[object]
  $any = $false
  foreach ($ns in $NewStrings) {
    if ([string]::IsNullOrEmpty($ns)) { continue }
    $any = $true
    $n2 = $ns -replace "`r`n", "`n"
    $idx = $norm.IndexOf($n2, [StringComparison]::Ordinal)
    while ($idx -ge 0) {
      $startLine = ([regex]::Matches($norm.Substring(0, $idx), "`n")).Count + 1
      $endLine = $startLine + ([regex]::Matches($n2, "`n")).Count
      $ranges.Add(@($startLine, $endLine))
      $idx = $norm.IndexOf($n2, $idx + [Math]::Max(1, $n2.Length), [StringComparison]::Ordinal)
    }
  }
  if (-not $any) { return 'none' }
  if ($ranges.Count -eq 0) { return 'all' }
  return , $ranges.ToArray()
}

# ---------------------------------------------------------------- entry

$script:Cfg = Read-LintConfig $ConfigPath

if (-not $Path) {
  # ===== Hook mode =====
  try { [Console]::InputEncoding = New-Object System.Text.UTF8Encoding($false) } catch { }
  $stdin = [Console]::In.ReadToEnd()
  if (-not $stdin -or -not $stdin.Trim()) { exit 0 }
  try { $evt = $stdin | ConvertFrom-Json } catch { exit 0 }
  $ti = $evt.tool_input
  $fp = Get-Prop $ti 'file_path'
  if (-not $fp -or $fp -notmatch '(?i)\.(abap|xml|asddls)$' -or -not (Test-Path -LiteralPath $fp)) { exit 0 }
  $content = [IO.File]::ReadAllText($fp, [Text.Encoding]::UTF8)

  $ranges = 'all'
  if ($evt.tool_name -ne 'Write') {
    $news = @()
    $edits = Get-Prop $ti 'edits'
    if ($edits) { $news = @($edits | ForEach-Object { $_.new_string }) }
    else { $news = @(Get-Prop $ti 'new_string') }
    $ranges = Get-LineRanges $content $news
    if ($ranges -is [string] -and $ranges -eq 'none') { exit 0 }
  }
  $full = ($ranges -is [string])
  $found = @(Invoke-AbapLint $fp $content $full)
  if (-not $full) {
    $found = @($found | Where-Object {
        $f = $_
        @($ranges | Where-Object { $f.EndLine -ge ($_[0] - 1) -and $f.Line -le ($_[1] + 1) }).Count -gt 0
      })
  }
  $minRank = $script:SevRank[[string]$script:Cfg.hookMinSeverity]
  if (-not $minRank) { $minRank = 2 }
  $found = @($found | Where-Object { $script:SevRank[$_.Severity] -ge $minRank })
  if ($found.Count -eq 0) { exit 0 }
  $found = Compress-Findings $found
  $sb = New-Object System.Text.StringBuilder
  [void]$sb.AppendLine(("Quy chuẩn ABAP: {0} vấn đề trong {1}. Sửa trước khi tiếp tục (xem skill abap-conventions):" -f $found.Count, [IO.Path]::GetFileName($fp)))
  foreach ($f in $found) { [void]$sb.AppendLine((Format-Finding $f)) }
  $bytes = (New-Object System.Text.UTF8Encoding($false)).GetBytes($sb.ToString())
  $err = [Console]::OpenStandardError()
  $err.Write($bytes, 0, $bytes.Length); $err.Flush()
  exit 2
}

# ===== CLI mode =====
$files = New-Object System.Collections.Generic.List[string]
foreach ($p in $Path) {
  if (Test-Path -LiteralPath $p -PathType Container) {
    Get-ChildItem -LiteralPath $p -Recurse -File | Where-Object { $_.Name -match '(?i)\.(abap|asddls)$' -or $_.Name -match '(?i)\.(prog|clas|intf|fugr)\.xml$' } |
      ForEach-Object { $files.Add($_.FullName) }
  }
  elseif (Test-Path -LiteralPath $p) { $files.Add((Resolve-Path -LiteralPath $p).Path) }
  else { Write-Warning "Không tìm thấy: $p" }
}

$all = New-Object System.Collections.Generic.List[object]
foreach ($f in $files) {
  $content = [IO.File]::ReadAllText($f, [Text.Encoding]::UTF8)
  foreach ($x in @(Invoke-AbapLint $f $content $true)) { $all.Add($x) }
}
$minR = $script:SevRank[$MinSeverity]
$result = Compress-Findings @($all | Where-Object { $script:SevRank[$_.Severity] -ge $minR })

if ($Json) {
  ConvertTo-Json -InputObject @($result) -Depth 3
}
else {
  foreach ($f in $result) { Format-Finding $f }
  $ce = @($result | Where-Object Severity -eq 'ERROR').Count
  $cw = @($result | Where-Object Severity -eq 'WARNING').Count
  $ci = @($result | Where-Object Severity -eq 'INFO').Count
  ''
  'Tổng: {0} ERROR, {1} WARNING, {2} INFO trong {3} file.' -f $ce, $cw, $ci, $files.Count
}
if (@($result | Where-Object Severity -eq 'ERROR').Count -gt 0) { exit 1 }
exit 0
