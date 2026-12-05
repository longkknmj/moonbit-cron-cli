///|
/// 日期换算的测试：闰年、月份天数、日期与天数互转、星期、格式化与解析。
test "leap year rules" {
  assert_true(@moonbit-cron-cli.is_leap_year(2000))
  assert_true(@moonbit-cron-cli.is_leap_year(2024))
  assert_true(@moonbit-cron-cli.is_leap_year(2400))
  assert_false(@moonbit-cron-cli.is_leap_year(1900))
  assert_false(@moonbit-cron-cli.is_leap_year(2100))
  assert_false(@moonbit-cron-cli.is_leap_year(2025))
  assert_false(@moonbit-cron-cli.is_leap_year(2026))
}

///|
test "days in month" {
  assert_eq(@moonbit-cron-cli.days_in_month(2024, 2), 29)
  assert_eq(@moonbit-cron-cli.days_in_month(2025, 2), 28)
  assert_eq(@moonbit-cron-cli.days_in_month(1900, 2), 28)
  assert_eq(@moonbit-cron-cli.days_in_month(2000, 2), 29)
  assert_eq(@moonbit-cron-cli.days_in_month(2026, 1), 31)
  assert_eq(@moonbit-cron-cli.days_in_month(2026, 4), 30)
  assert_eq(@moonbit-cron-cli.days_in_month(2026, 12), 31)
}

///|
test "days from civil: epoch and known dates" {
  assert_eq(@moonbit-cron-cli.days_from_civil(1970, 1, 1), 0)
  assert_eq(@moonbit-cron-cli.days_from_civil(1970, 1, 2), 1)
  assert_eq(@moonbit-cron-cli.days_from_civil(1969, 12, 31), -1)
  assert_eq(@moonbit-cron-cli.days_from_civil(2000, 1, 1), 10957)
  assert_eq(@moonbit-cron-cli.days_from_civil(2024, 2, 29), 19782)
}

///|
test "civil from days round trip" {
  let dates = [
    (1970, 1, 1),
    (1969, 12, 31),
    (1900, 3, 1),
    (2000, 2, 29),
    (2024, 2, 29),
    (2026, 12, 5),
    (2099, 12, 31),
  ]
  for (y, m, d) in dates {
    assert_eq(
      @moonbit-cron-cli.civil_from_days(
        @moonbit-cron-cli.days_from_civil(y, m, d),
      ),
      (y, m, d),
    )
  }
}

///|
test "weekday: 1970-01-01 is Thursday, 2026-12-05 is Saturday" {
  let dt = @moonbit-cron-cli.datetime_from_minutes(0L)
  assert_eq(dt.weekday, 4)
  assert_eq(dt.year, 1970)
  assert_eq(@moonbit-cron-cli.format_datetime(dt), "1970-01-01 00:00 Thu")
  let sat = @moonbit-cron-cli.datetime_from_minutes(
    @moonbit-cron-cli.minutes_since_epoch(
      @moonbit-cron-cli.new_datetime(2026, 12, 5, 10, 30),
    ),
  )
  assert_eq(sat.weekday, 6)
  assert_eq(@moonbit-cron-cli.format_datetime(sat), "2026-12-05 10:30 Sat")
}

///|
test "minutes round trip incl leap day" {
  let cases = [
    @moonbit-cron-cli.new_datetime(2024, 2, 29, 23, 59),
    @moonbit-cron-cli.new_datetime(2000, 1, 1, 0, 0),
    @moonbit-cron-cli.new_datetime(2099, 12, 31, 23, 59),
  ]
  for dt in cases {
    assert_eq(
      @moonbit-cron-cli.datetime_from_minutes(
        @moonbit-cron-cli.minutes_since_epoch(dt),
      ),
      dt,
    )
  }
}

///|
test "parse datetime: valid forms" {
  let a = @moonbit-cron-cli.parse_datetime("2026-12-05 10:30")
  assert_eq(a, Ok(@moonbit-cron-cli.new_datetime(2026, 12, 5, 10, 30)))
  let b = @moonbit-cron-cli.parse_datetime("2024-02-29T23:59")
  assert_eq(b, Ok(@moonbit-cron-cli.new_datetime(2024, 2, 29, 23, 59)))
}

///|
test "parse datetime: invalid dates are rejected" {
  // 2026 不是闰年，没有 2 月 29 日
  assert_true(@moonbit-cron-cli.parse_datetime("2026-02-29 00:00") is Err(_))
  // 2 月只有 28 天（2025 年）
  assert_true(@moonbit-cron-cli.parse_datetime("2025-02-30 10:00") is Err(_))
  assert_true(@moonbit-cron-cli.parse_datetime("2026-13-01 00:00") is Err(_))
  assert_true(@moonbit-cron-cli.parse_datetime("2026-00-10 00:00") is Err(_))
  assert_true(@moonbit-cron-cli.parse_datetime("2026-12-05 24:00") is Err(_))
  assert_true(@moonbit-cron-cli.parse_datetime("2026-12-05 10:60") is Err(_))
  assert_true(@moonbit-cron-cli.parse_datetime("2026-12-05") is Err(_))
  assert_true(@moonbit-cron-cli.parse_datetime("2026/12/05 10:30") is Err(_))
  assert_true(@moonbit-cron-cli.parse_datetime("1969-12-31 23:59") is Err(_))
  assert_true(@moonbit-cron-cli.parse_datetime("2100-01-01 00:00") is Err(_))
}
