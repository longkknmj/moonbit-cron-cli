///|
/// 民用日期时间（UTC，不含时区），以及日期与纪元分钟之间的换算。
/// 日期换算使用 Howard Hinnant 的 days-from-civil / civil-from-days 算法，
/// 闰年规则为公历规则（能被 4 整除且不能被 100 整除，或能被 400 整除）。
#derive(Eq, Debug)
pub struct DateTime {
  year : Int32
  month : Int32
  day : Int32
  hour : Int32
  minute : Int32
  weekday : Int32
}

///|
/// 构造 DateTime（星期由日期自动算出，不用手动填）。
pub fn new_datetime(
  year : Int32,
  month : Int32,
  day : Int32,
  hour : Int32,
  minute : Int32,
) -> DateTime {
  {
    year,
    month,
    day,
    hour,
    minute,
    weekday: weekday_from_days(days_from_civil(year, month, day)),
  }
}

///|
/// 是否闰年。
pub fn is_leap_year(year : Int32) -> Bool {
  (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
}

///|
/// 某年某月的天数（1 月 = 1）。
pub fn days_in_month(year : Int32, month : Int32) -> Int32 {
  match month {
    1 | 3 | 5 | 7 | 8 | 10 | 12 => 31
    4 | 6 | 9 | 11 => 30
    2 => if is_leap_year(year) { 29 } else { 28 }
    _ => 0
  }
}

///|
/// 星期几的英文缩写（0 = 周日）。
pub fn weekday_name(weekday : Int32) -> String {
  match weekday {
    0 => "Sun"
    1 => "Mon"
    2 => "Tue"
    3 => "Wed"
    4 => "Thu"
    5 => "Fri"
    6 => "Sat"
    _ => "?"
  }
}

///|
/// 向零取整的除法改成向下取整（处理负数日期时需要）。
fn div_floor(a : Int32, b : Int32) -> Int32 {
  let q = a / b
  if a % b != 0 && (a < 0) != (b < 0) {
    q - 1
  } else {
    q
  }
}

///|
/// 民用日期转自 1970-01-01 起的天数（可为负数）。
pub fn days_from_civil(year : Int32, month : Int32, day : Int32) -> Int32 {
  let y = if month <= 2 { year - 1 } else { year }
  let era = div_floor(y, 400)
  let yoe = y - era * 400
  let mp = if month > 2 { month - 3 } else { month + 9 }
  let doy = (153 * mp + 2) / 5 + day - 1
  let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
  era * 146097 + doe - 719468
}

///|
/// 自 1970-01-01 起的天数转民用日期，返回 (年, 月, 日)。
pub fn civil_from_days(z : Int32) -> (Int32, Int32, Int32) {
  let z = z + 719468
  let era = div_floor(z, 146097)
  let doe = z - era * 146097
  let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
  let y = yoe + era * 400
  let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
  let mp = (5 * doy + 2) / 153
  let d = doy - (153 * mp + 2) / 5 + 1
  let m = if mp < 10 { mp + 3 } else { mp - 9 }
  let y = if m <= 2 { y + 1 } else { y }
  (y, m, d)
}

///|
/// 1970-01-01 是星期四；返回给定天数的星期（0 = 周日）。
fn weekday_from_days(days : Int32) -> Int32 {
  let w = (days + 4) % 7
  if w < 0 {
    w + 7
  } else {
    w
  }
}

///|
/// DateTime 转自纪元起的分钟数（Int64，避免远期年份溢出）。
pub fn minutes_since_epoch(dt : DateTime) -> Int64 {
  let days = days_from_civil(dt.year, dt.month, dt.day)
  days.to_int64() * 1440L + (dt.hour * 60 + dt.minute).to_int64()
}

///|
/// 自纪元起的分钟数转 DateTime。
pub fn datetime_from_minutes(m : Int64) -> DateTime {
  let days = (m / 1440L).to_int()
  let rem = (m % 1440L).to_int()
  let (days, rem) = if rem < 0 { (days - 1, rem + 1440) } else { (days, rem) }
  let (year, month, day) = civil_from_days(days)
  {
    year,
    month,
    day,
    hour: rem / 60,
    minute: rem % 60,
    weekday: weekday_from_days(days),
  }
}

///|
/// 两位补零，如 5 -> "05"。
fn pad2(n : Int32) -> String {
  if n < 10 {
    "0" + n.to_string()
  } else {
    n.to_string()
  }
}

///|
/// 格式化为 "YYYY-MM-DD HH:MM 星期缩写"，如 "2026-12-05 10:30 Sat"。
pub fn format_datetime(dt : DateTime) -> String {
  let sb = StringBuilder()
  sb.write_string(dt.year.to_string())
  sb.write_char('-')
  sb.write_string(pad2(dt.month))
  sb.write_char('-')
  sb.write_string(pad2(dt.day))
  sb.write_char(' ')
  sb.write_string(pad2(dt.hour))
  sb.write_char(':')
  sb.write_string(pad2(dt.minute))
  sb.write_char(' ')
  sb.write_string(weekday_name(dt.weekday))
  sb.to_string()
}

///|
/// 解析 "YYYY-MM-DD HH:MM" 或 "YYYY-MM-DDTHH:MM"（UTC）。
/// 年份范围 1970..=2099；拒绝不存在的日期（如 2026-02-30）。
pub fn parse_datetime(s : String) -> Result[DateTime, String] {
  let s = s.trim()
  let parts = s.split(" ").to_array()
  let parts = if parts.length() == 1 { s.split("T").to_array() } else { parts }
  if parts.length() != 2 {
    return Err("时间格式应为 YYYY-MM-DD HH:MM，例如 2026-12-05 10:30")
  }
  let date_parts = parts[0].split("-").to_array()
  let time_parts = parts[1].split(":").to_array()
  if date_parts.length() != 3 || time_parts.length() != 2 {
    return Err("时间格式应为 YYYY-MM-DD HH:MM，例如 2026-12-05 10:30")
  }
  let year = match parse_digits(date_parts[0]) {
    Ok(v) => v
    Err(_) =>
      return Err(
        "时间只能包含数字、-、空格和 :，如 2026-12-05 10:30",
      )
  }
  let month = match parse_digits(date_parts[1]) {
    Ok(v) => v
    Err(_) =>
      return Err(
        "时间只能包含数字、-、空格和 :，如 2026-12-05 10:30",
      )
  }
  let day = match parse_digits(date_parts[2]) {
    Ok(v) => v
    Err(_) =>
      return Err(
        "时间只能包含数字、-、空格和 :，如 2026-12-05 10:30",
      )
  }
  let hour = match parse_digits(time_parts[0]) {
    Ok(v) => v
    Err(_) =>
      return Err(
        "时间只能包含数字、-、空格和 :，如 2026-12-05 10:30",
      )
  }
  let minute = match parse_digits(time_parts[1]) {
    Ok(v) => v
    Err(_) =>
      return Err(
        "时间只能包含数字、-、空格和 :，如 2026-12-05 10:30",
      )
  }
  if date_parts[0].length() != 4 {
    return Err("年份必须是 4 位数字")
  }
  if year < 1970 || year > 2099 {
    return Err("年份必须在 1970 到 2099 之间")
  }
  if month < 1 || month > 12 {
    return Err("月份必须在 1 到 12 之间")
  }
  let dim = days_in_month(year, month)
  if day < 1 || day > dim {
    return Err(
      year.to_string() +
      " 年 " +
      month.to_string() +
      " 月只有 " +
      dim.to_string() +
      " 天",
    )
  }
  if hour < 0 || hour > 23 {
    return Err("小时必须在 0 到 23 之间")
  }
  if minute < 0 || minute > 59 {
    return Err("分钟必须在 0 到 59 之间")
  }
  let days = days_from_civil(year, month, day)
  Ok({ year, month, day, hour, minute, weekday: weekday_from_days(days), })
}

///|
/// 严格解析一段纯数字（不接受符号、空格和空串）。
/// 失败时返回错误原因。
fn parse_digits(s : StringView) -> Result[Int32, String] {
  if s.length() == 0 {
    return Err("数字不能为空")
  }
  let mut v = 0
  let mut i = 0
  while i < s.length() {
    // StringView 按 UTF-16 码元索引；'0' = 48，'9' = 57。
    let c = s[i]
    if c < 48 || c > 57 {
      return Err("不是纯数字：" + s.to_owned())
    }
    v = v * 10 + (c - 48).to_int()
    i += 1
  }
  Ok(v)
}
