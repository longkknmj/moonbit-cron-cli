///|
/// cron-next 命令行入口。
///
/// 用法：
///   cron-next "<cron 表达式>" [--from "YYYY-MM-DD HH:MM"] [--count N]
///
/// 示例：
///   cron-next "*/15 * * * *"
///   cron-next "30 9 * * 1-5" --from "2026-12-05 10:30" --count 3
///
/// 时间均为 UTC；不写 --from 时默认从当前时间算起。
fn main {
  let raw = @env.args()
  // args[0] 是程序本身的路径（wasm/native 都是）；用户参数从它后面开始。
  // cron 表达式本身一定含空格，所以含空格的首参数不可能是程序路径。
  let args : Array[String] = []
  let mut start = 0
  if raw.length() > 0 {
    let first = raw[0]
    let looks_like_program = !first.contains(" ") &&
      (
        first.contains("/") ||
        first.contains("\\") ||
        first.has_suffix(".exe") ||
        first.has_suffix(".wasm") ||
        first.has_suffix(".js") ||
        first == "node"
      )
    if looks_like_program {
      start = 1
    }
  }
  let mut i = start
  while i < raw.length() {
    args.push(raw[i])
    i += 1
  }
  run(args)
}

///|
/// 解析命令行参数并执行；出错时打印原因并以非零码退出。
fn run(args : Array[String]) -> Unit {
  let mut expr : String? = None
  let mut from : String? = None
  let mut count = 5
  let positionals : Array[String] = []
  let mut i = 0
  while i < args.length() {
    let a = args[i]
    if a == "--help" || a == "-h" {
      print_usage()
      return
    } else if a == "--from" {
      if i + 1 >= args.length() {
        fail_with(
          "--from 后面需要一个时间，如 --from \"2026-12-05 10:30\"",
        )
      }
      i += 1
      from = Some(args[i])
    } else if a.has_prefix("--from=") {
      from = Some(a[7:].to_owned())
    } else if a == "--count" {
      if i + 1 >= args.length() {
        fail_with("--count 后面需要一个数字，如 --count 5")
      }
      i += 1
      count = match parse_count(args[i]) {
        Ok(v) => v
        Err(e) => fail_with(e)
      }
    } else if a.has_prefix("--count=") {
      count = match parse_count(a[8:].to_owned()) {
        Ok(v) => v
        Err(e) => fail_with(e)
      }
    } else if a.has_prefix("-") {
      fail_with("未知选项：" + a + "，可用 --help 查看用法")
    } else {
      positionals.push(a)
    }
    i += 1
  }
  // 位置参数：一个是整个表达式；五个就是分开写的 5 个字段。
  if positionals.length() == 1 {
    expr = Some(positionals[0])
  } else if positionals.length() == 5 {
    expr = Some(
      positionals[0] +
      " " +
      positionals[1] +
      " " +
      positionals[2] +
      " " +
      positionals[3] +
      " " +
      positionals[4],
    )
  } else if positionals.length() == 0 {
    print_usage()
    return
  } else {
    fail_with(
      "cron 表达式要写成一个带引号的字符串，如 \"*/15 * * * *\"；收到了 " +
      positionals.length().to_string() +
      " 个位置参数",
    )
  }
  let expr = match expr {
    Some(e) => e
    None => fail_with("缺少 cron 表达式")
  }
  let cron = match @lib.parse(expr) {
    Ok(c) => c
    Err(e) => fail_with("表达式无效：" + e)
  }
  let from_minute = match from {
    None => (@env.now() / 60000UL).to_int().to_int64()
    Some(s) =>
      match @lib.parse_datetime(s) {
        Ok(dt) => @lib.minutes_since_epoch(dt)
        Err(e) => fail_with("起始时间无效：" + e)
      }
  }
  let runs = @lib.next_runs(cron, from_minute, count)
  if runs.length() == 0 {
    fail_with(
      "未来 8 年内没有执行时间，请检查表达式（例如 2 月 30 日不存在）",
    )
  }
  for m in runs {
    println(@lib.format_datetime(@lib.datetime_from_minutes(m)))
  }
}

///|
/// 解析 --count 的值：1 到 100 之间的整数。
fn parse_count(s : String) -> Result[Int32, String] {
  let v = parse_int_strict(s)
  match v {
    Ok(n) if n >= 1 && n <= 100 => Ok(n)
    Ok(_) => Err("--count 必须是 1 到 100 之间的整数")
    Err(_) => Err("--count 必须是数字，如 --count 5")
  }
}

///|
/// 严格解析纯数字字符串（不接受符号与空格）。
fn parse_int_strict(s : String) -> Result[Int32, String] {
  if s.length() == 0 {
    return Err("空")
  }
  let mut v = 0
  let mut i = 0
  while i < s.length() {
    let c = s[i]
    if c < 48 || c > 57 {
      return Err("不是数字")
    }
    v = v * 10 + (c - 48).to_int()
    i += 1
  }
  Ok(v)
}

///|
/// 打印错误并退出（退出码 1）。永不返回，所以返回类型是泛型 T，
/// 可以用在需要任意类型值的 match 分支里。
fn[T] fail_with(msg : String) -> T {
  println("错误：" + msg)
  @env.exit(1)
}

///|
/// 打印用法说明。
fn print_usage() -> Unit {
  println(
    "cron-next：解析 cron 表达式，打印接下来的执行时间（UTC）。",
  )
  println("")
  println("用法：")
  println(
    "  cron-next \"<cron 表达式>\" [--from \"YYYY-MM-DD HH:MM\"] [--count N]",
  )
  println("")
  println("示例：")
  println("  cron-next \"*/15 * * * *\"")
  println("  cron-next \"30 9 * * 1-5\" --from \"2026-12-05 10:30\" --count 3")
  println("")
  println("说明：")
  println("  cron 表达式是 5 个字段：分 时 日 月 周")
  println(
    "  支持列表（1,15）、范围（9-17）、步长（*/5、9-17/2）",
  )
  println(
    "  月份和星期支持英文名（JAN、MON，不区分大小写）；0 和 7 都是周日",
  )
  println(
    "  --from 缺省时从当前时间算起；--count 缺省为 5，范围 1-100",
  )
}
