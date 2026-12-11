///|
/// 上标数字映射：与 Java 版 `TextUtil.superscriptNum` 的字符表逐字一致（含低区不连续码位）。
fn superscript_digit(c : Char) -> Char {
  match c {
    '0' => '⁰'
    '1' => '¹'
    '2' => '²'
    '3' => '³'
    '4' => '⁴'
    '5' => '⁵'
    '6' => '⁶'
    '7' => '⁷'
    '8' => '⁸'
    '9' => '⁹'
    '-' => '⁻'
    '+' => '⁺'
    _ => abort("Invalid character in index: " + c.to_string())
  }
}

///|
/// 下标数字映射：与 Java 版 `TextUtil.subscriptNum` 的字符表逐字一致。
fn subscript_digit(c : Char) -> Char {
  match c {
    '0' => '₀'
    '1' => '₁'
    '2' => '₂'
    '3' => '₃'
    '4' => '₄'
    '5' => '₅'
    '6' => '₆'
    '7' => '₇'
    '8' => '₈'
    '9' => '₉'
    '-' => '₋'
    '+' => '₊'
    _ => abort("Invalid character in index: " + c.to_string())
  }
}

///|
/// 把 `prefix` 与 `index` 的十进制逐位映射为上标字符后拼接。
pub fn superscript_num(prefix : String, index : Int32) -> String {
  let buf = StringBuilder()
  buf.write_string(prefix)
  for c in index.to_string() {
    buf.write_char(superscript_digit(c))
  }
  buf.to_string()
}

///|
/// 把 `prefix` 与 `index` 的十进制逐位映射为下标字符后拼接。
pub fn subscript_num(prefix : String, index : Int32) -> String {
  let buf = StringBuilder()
  buf.write_string(prefix)
  for c in index.to_string() {
    buf.write_char(subscript_digit(c))
  }
  buf.to_string()
}

///|
/// 拼接报错消息片段：各段去空白判空与定界，但写入原文（与 Java 版一致的怪癖）；
/// 相邻两段均为“词字符”（字母/数字/类中日韩文字）且并不同时为文字时补一个空格。
pub fn weld(parts : Array[String]) -> String {
  let buf = StringBuilder()
  let mut last : Char? = None
  for part in parts {
    let stripped = part.trim().to_owned()
    if stripped.is_empty() {
      continue
    }
    if last is Some(l) {
      let first = stripped.iter().next()
      if first is Some(f) {
        if is_word_char(l) && is_word_char(f) && !(is_cjk(l) && is_cjk(f)) {
          buf.write_string(" ")
        }
      }
    }
    buf.write_string(part)
    last = last_codepoint(part)
  }
  buf.to_string()
}

///|
fn last_codepoint(s : String) -> Char? {
  s.rev_iter().next()
}

///|
/// 近似 Java `Character.isLetterOrDigit`：ASCII 字母/数字、数学字母数字区、
/// 或 CJK 类文字。报错消息仅由简体中文、ASCII 词符与 `𝔻` 等数学字母构成，故该近似足够。
fn is_word_char(c : Char) -> Bool {
  let cp = c.to_int()
  let ascii_word = ('0'.to_int() <= cp && cp <= '9'.to_int()) ||
    ('A'.to_int() <= cp && cp <= 'Z'.to_int()) ||
    ('a'.to_int() <= cp && cp <= 'z'.to_int())
  ascii_word || is_cjk(c) || (cp >= 0x1D400 && cp <= 0x1D7FF)
}

///|
/// 近似 Java 之 Han/Hiragana/Katakana/Hangul 判定，只覆盖与主区段。
fn is_cjk(c : Char) -> Bool {
  let cp = c.to_int()
  (cp >= 0x3040 && cp <= 0x30FF) ||
  (cp >= 0x3400 && cp <= 0x4DBF) ||
  (cp >= 0x4E00 && cp <= 0x9FFF) ||
  (cp >= 0xAC00 && cp <= 0xD7AF) ||
  (cp >= 0x1100 && cp <= 0x11FF) ||
  (cp >= 0x20000 && cp <= 0x2FA1D)
}
