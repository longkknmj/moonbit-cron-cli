///|
/// Cron 解析与下次执行时间的测试：字段语法、边界、闰年、日/周 OR 规则、非法输入。
/// 基准时间均为 UTC；2026-12-05 是星期六（已知事实，用于手算期望值）。

///|
/// 解析失败就让测试直接失败的辅助函数。
fn must_parse(expr : String) -> @moonbit-cron-cli.Cron raise {
  match @moonbit-cron-cli.parse(expr) {
    Ok(c) => c
    Err(e) => fail("parse failed for " + expr + ": " + e)
  }
}

///|
/// 从 `from`（"YYYY-MM-DD HH:MM"）起算的接下来 `count` 次执行时间（格式化后）。
fn next_strs(
  expr : String,
  from : String,
  count : Int32,
) -> Array[String] raise {
  let cron = must_parse(expr)
  let from_dt = match @moonbit-cron-cli.parse_datetime(from) {
    Ok(dt) => dt
    Err(e) => fail("bad from time " + from + ": " + e)
  }
  let from_min = @moonbit-cron-cli.minutes_since_epoch(from_dt)
  let runs = @moonbit-cron-cli.next_runs(cron, from_min, count)
  let out : Array[String] = []
  for m in runs {
    out.push(
      @moonbit-cron-cli.format_datetime(
        @moonbit-cron-cli.datetime_from_minutes(m),
      ),
    )
  }
  out
}

///|
test "parse star: every minute" {
  let cron = must_parse("* * * * *")
  assert_eq(@moonbit-cron-cli.describe(cron), "* * * * *")
  assert_eq(next_strs("* * * * *", "2026-12-05 10:30", 3), [
    "2026-12-05 10:31 Sat", "2026-12-05 10:32 Sat", "2026-12-05 10:33 Sat",
  ])
}

///|
test "daily midnight" {
  assert_eq(next_strs("0 0 * * *", "2026-12-05 10:30", 2), [
    "2026-12-06 00:00 Sun", "2026-12-07 00:00 Mon",
  ])
}

///|
test "step: every 15 minutes" {
  assert_eq(next_strs("*/15 * * * *", "2026-12-05 10:31", 3), [
    "2026-12-05 10:45 Sat", "2026-12-05 11:00 Sat", "2026-12-05 11:15 Sat",
  ])
}

///|
test "weekdays 9:30, from Saturday" {
  assert_eq(next_strs("30 9 * * 1-5", "2026-12-05 10:00", 2), [
    "2026-12-07 09:30 Mon", "2026-12-08 09:30 Tue",
  ])
}

///|
test "monthly on the 1st" {
  assert_eq(next_strs("0 0 1 * *", "2026-12-05 10:30", 2), [
    "2027-01-01 00:00 Fri", "2027-02-01 00:00 Mon",
  ])
}

///|
test "Feb 29 only in leap years" {
  assert_eq(next_strs("0 12 29 2 *", "2026-12-05 10:30", 2), [
    "2028-02-29 12:00 Tue", "2032-02-29 12:00 Sun",
  ])
}

///|
test "Sunday: 0 and 7 are the same" {
  assert_eq(next_strs("0 0 * * 0", "2026-12-05 10:30", 1), [
    "2026-12-06 00:00 Sun",
  ])
  assert_eq(next_strs("0 0 * * 7", "2026-12-05 10:30", 1), [
    "2026-12-06 00:00 Sun",
  ])
}

///|
test "month and weekday names" {
  // 2027-01-01 是星期五，1 月第一个星期一是 1 月 4 日。
  assert_eq(next_strs("0 9 * JAN MON", "2026-12-05 10:30", 2), [
    "2027-01-04 09:00 Mon", "2027-01-11 09:00 Mon",
  ])
  // 名字不区分大小写
  assert_eq(next_strs("0 9 * jan mon", "2026-12-05 10:30", 1), [
    "2027-01-04 09:00 Mon",
  ])
}

///|
test "day-of-month OR day-of-week" {
  // 15 号是 12 月 15 日星期二；下一个星期三是 12 月 9 日，先到。
  assert_eq(next_strs("0 0 15 * 3", "2026-12-05 10:30", 2), [
    "2026-12-09 00:00 Wed", "2026-12-15 00:00 Tue",
  ])
}

///|
test "star vs slash-one: DOM star rule" {
  // 日字段是裸 *：只在周一执行
  assert_eq(next_strs("0 0 * * 1", "2026-12-05 10:30", 2), [
    "2026-12-07 00:00 Mon", "2026-12-14 00:00 Mon",
  ])
  // 日字段是 */1（不是裸 *）：日与周是 OR，每天都执行
  assert_eq(next_strs("0 0 */1 * 1", "2026-12-05 10:30", 3), [
    "2026-12-06 00:00 Sun", "2026-12-07 00:00 Mon", "2026-12-08 00:00 Tue",
  ])
}

///|
test "list of hours" {
  assert_eq(next_strs("0 8,12,18 * * *", "2026-12-05 10:30", 3), [
    "2026-12-05 12:00 Sat", "2026-12-05 18:00 Sat", "2026-12-06 08:00 Sun",
  ])
}

///|
test "range with step" {
  assert_eq(
    @moonbit-cron-cli.describe(must_parse("0 9-17/2 * * *")),
    "0 9,11,13,15,17 * * *",
  )
  assert_eq(next_strs("0 9-17/2 * * *", "2026-12-05 10:30", 3), [
    "2026-12-05 11:00 Sat", "2026-12-05 13:00 Sat", "2026-12-05 15:00 Sat",
  ])
}

///|
test "single value with step means value..max" {
  // Vixie 语义：5/15 表示从 5 到 59、步长 15。
  assert_eq(next_strs("5/15 * * * *", "2026-12-05 10:00", 4), [
    "2026-12-05 10:05 Sat", "2026-12-05 10:20 Sat", "2026-12-05 10:35 Sat", "2026-12-05 10:50 Sat",
  ])
}

///|
test "weekday name range" {
  assert_eq(next_strs("0 0 * * MON-FRI", "2026-12-05 10:30", 2), [
    "2026-12-07 00:00 Mon", "2026-12-08 00:00 Tue",
  ])
}

///|
test "extra whitespace is fine" {
  assert_eq(next_strs("  0   0  *  *  *  ", "2026-12-05 10:30", 1), [
    "2026-12-06 00:00 Sun",
  ])
}

///|
test "matches: direct check" {
  let cron = must_parse("0 12 * * *")
  let noon = @moonbit-cron-cli.new_datetime(2026, 12, 5, 12, 0)
  let one_past = @moonbit-cron-cli.new_datetime(2026, 12, 5, 12, 1)
  assert_true(@moonbit-cron-cli.matches(cron, noon))
  assert_false(@moonbit-cron-cli.matches(cron, one_past))
}

///|
test "invalid: wrong field count" {
  assert_true(@moonbit-cron-cli.parse("0 0 * *") is Err(_))
  assert_true(@moonbit-cron-cli.parse("0 0 * * * *") is Err(_))
  assert_true(@moonbit-cron-cli.parse("") is Err(_))
  assert_true(@moonbit-cron-cli.parse("   ") is Err(_))
}

///|
test "invalid: out of range values" {
  assert_true(@moonbit-cron-cli.parse("60 * * * *") is Err(_))
  assert_true(@moonbit-cron-cli.parse("0 24 * * *") is Err(_))
  assert_true(@moonbit-cron-cli.parse("0 0 0 * *") is Err(_))
  assert_true(@moonbit-cron-cli.parse("0 0 32 * *") is Err(_))
  assert_true(@moonbit-cron-cli.parse("0 0 * 13 *") is Err(_))
  assert_true(@moonbit-cron-cli.parse("0 0 * 0 *") is Err(_))
  assert_true(@moonbit-cron-cli.parse("0 0 * * 8") is Err(_))
}

///|
test "invalid: bad names" {
  assert_true(@moonbit-cron-cli.parse("0 0 * FOO *") is Err(_))
  assert_true(@moonbit-cron-cli.parse("0 0 * * FUNDAY") is Err(_))
  assert_true(@moonbit-cron-cli.parse("0 0 * JANUARY *") is Err(_))
}

///|
test "invalid: bad steps and ranges" {
  assert_true(@moonbit-cron-cli.parse("*/0 * * * *") is Err(_))
  assert_true(@moonbit-cron-cli.parse("5-3 * * * *") is Err(_))
  assert_true(@moonbit-cron-cli.parse("*/ * * * *") is Err(_))
  assert_true(@moonbit-cron-cli.parse("1/2/3 * * * *") is Err(_))
  assert_true(@moonbit-cron-cli.parse("9--17 * * * *") is Err(_))
}

///|
test "invalid: empty list items and negatives" {
  assert_true(@moonbit-cron-cli.parse("1,,2 * * * *") is Err(_))
  assert_true(@moonbit-cron-cli.parse("1, * * * *") is Err(_))
  assert_true(@moonbit-cron-cli.parse("-5 * * * *") is Err(_))
  assert_true(@moonbit-cron-cli.parse("0 0 * * 1-") is Err(_))
}

///|
test "Feb 30 never runs" {
  // 字段本身合法（30 在 1-31 内），但 2 月永远没有 30 日。
  assert_eq(next_strs("0 0 30 2 *", "2026-12-05 10:30", 1), [])
}
