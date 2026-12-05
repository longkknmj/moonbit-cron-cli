# moonbit-cron-cli

Cron 表达式解析器与下次执行时间命令行工具（MoonBit 实现）。

一句话介绍：输入 cron 表达式，算出接下来 N 次执行时间；非法表达式会告诉你错在哪。

## 功能

- 标准 5 字段：`分 时 日 月 周`（如 `30 9 * * 1-5`）
- 每个字段支持：`*`、列表（`1,15`）、范围（`9-17`）、步长（`*/5`、`9-17/2`）
- 月份和星期支持英文名（`JAN`、`MON`……，不区分大小写）；星期 `0` 和 `7` 都是周日
- 日与周的组合遵循 Vixie cron 规则：两个字段都受限（不是裸 `*`）时满足其一即执行
- 正确处理闰年、大小月；`2 月 29 日`只在闰年执行，`2 月 30 日`会明确告诉你未来 8 年都没有执行时间
- 非法输入返回中文错误原因（超出范围、步长为 0、范围写反、未知的月份名……）

## 安装与运行

需要 MoonBit 工具链（已用 `moon 0.1.20261126`、core `1.0.0-rc1` 开发验证）：

```sh
curl -fsSL https://cli.moonbitlang.com/install/unix.sh | bash
moon version
```

```sh
# 直接运行（wasm）
moon run cmd/main -- "*/15 * * * *"

# 编译成本地可执行文件（推荐）
moon build --target native cmd/main
./_build/native/debug/build/cmd/main/main.exe "*/15 * * * *"
```

## 用法

```
cron-next "<cron 表达式>" [--from "YYYY-MM-DD HH:MM"] [--count N]
```

- `--from`：从哪个时间开始算，格式 `YYYY-MM-DD HH:MM`；不写则从当前时间算起
- `--count`：打印接下来几次，默认 5，范围 1–100
- 也可以把 5 个字段分开写：`cron-next 30 9 "*" "*" 1-5`（注意给 `*` 加引号，免得 shell 展开）
- 所有时间均为 UTC

示例（`2026-12-05` 是星期六）：

```sh
$ cron-next "*/15 * * * *" --from "2026-12-05 10:31" --count 3
2026-12-05 10:45 Sat
2026-12-05 11:00 Sat
2026-12-05 11:15 Sat

$ cron-next "30 9 * * 1-5" --from "2026-12-05 10:00" --count 2
2026-12-07 09:30 Mon
2026-12-08 09:30 Tue

$ cron-next "0 12 29 2 *" --from "2026-12-05 10:30" --count 1
2028-02-29 12:00 Tue

$ cron-next "0 25 * * *"
错误：表达式无效：第 2 个字段（时）错误：值 25 超出范围 0-23
```

## 库用法（MoonBit）

```
let cron = @moonbit-cron-cli.parse("30 9 * * 1-5")  // Result[Cron, String]
let from = @moonbit-cron-cli.parse_datetime("2026-12-05 10:30")
let runs = @moonbit-cron-cli.next_runs(cron, @moonbit-cron-cli.minutes_since_epoch(from), 3)
```

主要 API：`parse`、`matches`、`next_runs`、`describe`、`parse_datetime`、
`minutes_since_epoch`、`datetime_from_minutes`、`format_datetime`、
`new_datetime`。

## 测试与检查

```sh
moon test            # 30 个测试，全部通过
moon check --deny-warn
moon fmt --check
```

## 注意

- 所有时间都是 UTC，不含时区换算。
- `*/1` 不算裸 `*`：`0 0 */1 * 1` 每天执行，而 `0 0 * * 1` 只在周一执行（与 Vixie cron 一致）。
- 下次执行时间的搜索上限是 8 年（闰日的最长间隔，如 2096-02-29 到 2104-02-29）。

## License

MIT
