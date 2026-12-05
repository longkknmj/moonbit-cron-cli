///|
/// Cron 表达式解析与下次执行时间计算。
///
/// 标准 5 字段：分 时 日 月 周。
/// 每个字段支持：`*`、列表（`1,15`）、范围（`9-17`）、步长（`*/5`、`9-17/2`），
/// 月份和星期还支持英文名（JAN、MON 等，不区分大小写）。
/// 星期 0 和 7 都表示周日。
/// 日与周的组合遵循 Vixie cron 规则：两个字段都受限（不是裸 `*`）时，
/// 满足其一即执行；只有一个受限时以它为准；两个都是 `*` 时每天都执行。
/// 注意：`*/1` 不算裸 `*`，所以 `0 0 */1 * 1` 是每天执行，
/// 而 `0 0 * * 1` 只在周一执行。
#derive(Eq, Debug)
pub struct Cron {
  minutes : Array[Bool]
  hours : Array[Bool]
  days_of_month : Array[Bool]
  months : Array[Bool]
  days_of_week : Array[Bool]
  dom_star : Bool
  dow_star : Bool
}

///|
/// 字段种类（仅供内部使用）：0 = 纯数字字段，1 = 月份（支持英文名），2 = 星期（支持英文名）。

///|
/// 解析 cron 表达式。失败时返回中文错误原因。
pub fn parse(expr : String) -> Result[Cron, String] {
  let fields = split_fields(expr)
  if fields.length() != 5 {
    return Err(
      "cron 表达式必须是 5 个字段（分 时 日 月 周），实际有 " +
      fields.length().to_string() +
      " 个字段",
    )
  }
  let minutes = parse_field(fields[0], 0, 59, 0)
  let minutes = match minutes {
    Ok(v) => v
    Err(e) => return Err("第 1 个字段（分）错误：" + e)
  }
  let hours = parse_field(fields[1], 0, 23, 0)
  let hours = match hours {
    Ok(v) => v
    Err(e) => return Err("第 2 个字段（时）错误：" + e)
  }
  let days_of_month = parse_field(fields[2], 1, 31, 0)
  let days_of_month = match days_of_month {
    Ok(v) => v
    Err(e) => return Err("第 3 个字段（日）错误：" + e)
  }
  let months = parse_field(fields[3], 1, 12, 1)
  let months = match months {
    Ok(v) => v
    Err(e) => return Err("第 4 个字段（月）错误：" + e)
  }
  let days_of_week = parse_field(fields[4], 0, 7, 2)
  let days_of_week = match days_of_week {
    Ok(v) => v
    Err(e) => return Err("第 5 个字段（周）错误：" + e)
  }
  // 星期 7 归一为 0（周日）。
  if days_of_week[7] {
    days_of_week[0] = true
  }
  Ok({
    minutes,
    hours,
    days_of_month,
    months,
    days_of_week,
    dom_star: fields[2].trim().to_lower() == "*",
    dow_star: fields[4].trim().to_lower() == "*",
  })
}

///|
/// 给定时间是否符合该 cron 表达式（UTC）。
pub fn matches(cron : Cron, dt : DateTime) -> Bool {
  if !cron.minutes[dt.minute] {
    return false
  }
  if !cron.hours[dt.hour] {
    return false
  }
  if !cron.months[dt.month] {
    return false
  }
  let dom_match = cron.days_of_month[dt.day]
  let dow_match = cron.days_of_week[dt.weekday]
  if cron.dom_star && cron.dow_star {
    true
  } else if cron.dom_star {
    dow_match
  } else if cron.dow_star {
    dom_match
  } else {
    dom_match || dow_match
  }
}

///|
/// 计算严格晚于 `from_minute` 的接下来 `count` 个执行时间（自纪元起的分钟数）。
/// 最多向后搜索 8 年（闰日的最长间隔就是 8 年，如 2096-02-29 到 2104-02-29）；
/// 如果 8 年内都找不到（如 2 月 30 日），返回已找到的部分。
pub fn next_runs(
  cron : Cron,
  from_minute : Int64,
  count : Int32,
) -> Array[Int64] {
  let results : Array[Int64] = []
  let mut m = from_minute + 1L
  let limit = from_minute + 8L * 366L * 1440L
  while results.length() < count && m <= limit {
    if matches(cron, datetime_from_minutes(m)) {
      results.push(m)
    }
    m += 1L
  }
  results
}

///|
/// 把 Cron 规范化为 5 字段字符串（步长信息不保留，如 `*/5` 会展开为列表）。
pub fn describe(cron : Cron) -> String {
  field_to_string(cron.minutes, 0, 59) +
  " " +
  field_to_string(cron.hours, 0, 23) +
  " " +
  field_to_string(cron.days_of_month, 1, 31) +
  " " +
  field_to_string(cron.months, 1, 12) +
  " " +
  field_to_string(cron.days_of_week, 0, 6)
}

///|
/// 按空白（空格/制表符）切分，忽略连续空白与首尾空白。
fn split_fields(s : String) -> Array[String] {
  let parts : Array[String] = []
  let mut i = 0
  let mut start = -1
  while i <= s.length() {
    let is_space = if i < s.length() {
      let c = s[i]
      c == 32 || c == 9
    } else {
      true
    }
    if is_space {
      if start >= 0 {
        parts.push(s[start:i].to_owned())
        start = -1
      }
    } else if start < 0 {
      start = i
    }
    i += 1
  }
  parts
}

///|
/// 解析单个字段，返回布尔数组（索引即取值；日/月字段索引 0 不用）。
fn parse_field(
  text : String,
  min_v : Int32,
  max_v : Int32,
  kind : Int32,
) -> Result[Array[Bool], String] {
  let text = text.trim()
  if text.length() == 0 {
    return Err("字段不能为空")
  }
  let bits = Array::make(max_v + 1, false)
  let items = text.split(",").to_array()
  for item in items {
    let item = item.trim()
    if item.length() == 0 {
      return Err("列表中存在空项（如多余的逗号）")
    }
    match parse_field_item(item, min_v, max_v, kind) {
      Ok(values) =>
        for v in values {
          bits[normalize_value(v, kind)] = true
        }
      Err(e) => return Err(e)
    }
  }
  Ok(bits)
}

///|
/// 星期字段中 7 即周日，归一为 0；其他字段原样返回。
fn normalize_value(v : Int32, kind : Int32) -> Int32 {
  if kind == 2 && v == 7 {
    0
  } else {
    v
  }
}

///|
/// 解析字段中的一项（如 `*/5`、`9-17/2`、`MON-FRI`、`15`），
/// 返回该项覆盖的全部取值。
fn parse_field_item(
  item : StringView,
  min_v : Int32,
  max_v : Int32,
  kind : Int32,
) -> Result[Array[Int32], String] {
  let step_parts = item.split("/").to_array()
  if step_parts.length() > 2 {
    return Err("步长只能出现一次，如 */5：" + item.to_owned())
  }
  // 只有显式写了步长时，单个值才表示“从该值到上限”；否则就是单个值。
  let has_step = step_parts.length() == 2
  let step = if step_parts.length() == 2 {
    let s = step_parts[1].trim()
    if s.length() == 0 {
      return Err("步长不能为空，如 */5：" + item.to_owned())
    }
    match parse_digits(s) {
      Ok(v) if v >= 1 => v
      Ok(_) => return Err("步长必须 ≥ 1：" + item.to_owned())
      Err(_) => return Err("步长必须是数字：" + item.to_owned())
    }
  } else {
    1
  }
  let base = step_parts[0].trim()
  if base.length() == 0 {
    return Err("范围不能为空：" + item.to_owned())
  }
  let (lo, hi) = if base == "*" {
    (min_v, max_v)
  } else {
    let range_parts = base.split("-").to_array()
    if range_parts.length() > 2 {
      return Err("范围只能有一个 -，如 9-17：" + item.to_owned())
    }
    if range_parts.length() == 2 {
      let lo = parse_value(range_parts[0].trim(), min_v, max_v, kind)
      let hi = parse_value(range_parts[1].trim(), min_v, max_v, kind)
      let lo = match lo {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let hi = match hi {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      if lo > hi {
        return Err("范围下限不能大于上限：" + item.to_owned())
      }
      (lo, hi)
    } else {
      let v = parse_value(base, min_v, max_v, kind)
      let v = match v {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      (v, if has_step { max_v } else { v })
    }
  }
  let values : Array[Int32] = []
  let mut v = lo
  while v <= hi {
    values.push(v)
    v += step
  }
  Ok(values)
}

///|
/// 解析单个值：数字或英文名，并检查范围。
fn parse_value(
  token : StringView,
  min_v : Int32,
  max_v : Int32,
  kind : Int32,
) -> Result[Int32, String] {
  if token.length() == 0 {
    return Err("值不能为空")
  }
  let v = if all_digits(token) {
    match parse_digits(token) {
      Ok(v) => v
      Err(_) => return Err("数字太大：" + token.to_owned())
    }
  } else {
    match kind {
      1 =>
        match month_name_value(token) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
      2 =>
        match weekday_name_value(token) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
      _ => return Err("不是数字：" + token.to_owned())
    }
  }
  if v < min_v || v > max_v {
    Err(
      "值 " +
      v.to_string() +
      " 超出范围 " +
      min_v.to_string() +
      "-" +
      max_v.to_string(),
    )
  } else {
    Ok(v)
  }
}

///|
/// 月份英文名（不区分大小写）。
fn month_name_value(name : StringView) -> Result[Int32, String] {
  match name.to_lower() {
    "jan" => Ok(1)
    "feb" => Ok(2)
    "mar" => Ok(3)
    "apr" => Ok(4)
    "may" => Ok(5)
    "jun" => Ok(6)
    "jul" => Ok(7)
    "aug" => Ok(8)
    "sep" => Ok(9)
    "oct" => Ok(10)
    "nov" => Ok(11)
    "dec" => Ok(12)
    _ => Err("未知的月份名：" + name.to_owned())
  }
}

///|
/// 星期英文名（不区分大小写）。
fn weekday_name_value(name : StringView) -> Result[Int32, String] {
  match name.to_lower() {
    "sun" => Ok(0)
    "mon" => Ok(1)
    "tue" => Ok(2)
    "wed" => Ok(3)
    "thu" => Ok(4)
    "fri" => Ok(5)
    "sat" => Ok(6)
    _ => Err("未知的星期名：" + name.to_owned())
  }
}

///|
/// 是否全是 ASCII 数字。
fn all_digits(s : StringView) -> Bool {
  if s.length() == 0 {
    return false
  }
  let mut i = 0
  while i < s.length() {
    let c = s[i]
    if c < 48 || c > 57 {
      return false
    }
    i += 1
  }
  true
}

///|
/// 布尔数组转回字段文本：全选为 `*`，连续段写成 `a-b`，其余用逗号连接。
fn field_to_string(bits : Array[Bool], lo : Int32, hi : Int32) -> String {
  let mut all = true
  let mut i = lo
  while i <= hi {
    if !bits[i] {
      all = false
      break
    }
    i += 1
  }
  if all {
    return "*"
  }
  let sb = StringBuilder()
  let mut first = true
  let mut i = lo
  while i <= hi {
    if bits[i] {
      let start = i
      while i + 1 <= hi && bits[i + 1] {
        i += 1
      }
      if !first {
        sb.write_string(",")
      }
      first = false
      if i == start {
        sb.write_string(start.to_string())
      } else {
        sb.write_string(start.to_string() + "-" + i.to_string())
      }
    }
    i += 1
  }
  sb.to_string()
}
