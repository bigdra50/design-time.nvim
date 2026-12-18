-- 性質。実行: nvim -l tests/properties.lua
--
-- D1 挿入と置換では、波線を出し、行の下の文は出さない。update_in_insert は真
-- D2 それ以外のモードでは、渡した virtual_lines の設定を戻す
-- D3 ヒントを消す format は、ノーマルへ戻したあとも同じ関数である
-- J1 エラーが 1 つでもあれば、移動の重大度はエラー
-- J2 エラーが無く警告があれば、警告
-- J3 エラーも警告も無く情報があれば、情報
-- J4 ヒントだけでは移動しない。errors_only でエラーが無ければ移動しない
-- J5 移動するときは count が方向、wrap が真、severity が J1 から J3 の値
-- S1 自動保存の BufWritePre では should_format が偽。書いたあとは真に戻る
-- S2 明示的な write の BufWritePre では should_format が真
-- S3 名前が無いバッファ、buftype があるバッファ、未変更のバッファは書かない
-- S4 操作が idle_ms だけ止まると、変更した名前付きのファイルを書く
-- S5 FocusLost でも、変更した名前付きのファイルを書く

local source = debug.getinfo(1, "S").source
local file = source:sub(1, 1) == "@" and source:sub(2) or source
vim.opt.runtimepath:append(vim.fs.dirname(vim.fs.dirname(file)))

local diagnostics = require("design-time.diagnostics")
local jump = require("design-time.jump")
local save = require("design-time.save")

local ERROR = vim.diagnostic.severity.ERROR
local WARN = vim.diagnostic.severity.WARN
local INFO = vim.diagnostic.severity.INFO
local HINT = vim.diagnostic.severity.HINT

local function item(severity, message)
  return { lnum = 0, col = 0, message = message, severity = severity }
end

local function shows_virtual_lines()
  return type(vim.diagnostic.config().virtual_lines) == "table"
end

-- D1, D2, D3
local function hint_line(diagnostic)
  if diagnostic.severity == HINT then
    return nil
  end
  return diagnostic.message
end

vim.diagnostic.config({
  underline = true,
  virtual_lines = { format = hint_line },
  update_in_insert = false,
})
diagnostics.install()

diagnostics.apply("i")
assert(vim.diagnostic.config().underline == true, "D1 underline")
assert(vim.diagnostic.config().virtual_lines == false, "D1 virtual_lines")
assert(vim.diagnostic.config().update_in_insert == true, "D1 update_in_insert")

diagnostics.apply("R")
assert(vim.diagnostic.config().virtual_lines == false, "D1 replace")

diagnostics.apply("n")
assert(shows_virtual_lines(), "D2 virtual_lines")
local restored = vim.diagnostic.config().virtual_lines.format
assert(restored(item(HINT, "unused")) == nil, "D3 hint")
assert(restored(item(ERROR, "bad")) == "bad", "D3 error")

vim.api.nvim_exec_autocmds("ModeChanged", { pattern = "n:i" })
assert(vim.diagnostic.config().virtual_lines == false, "D1 ModeChanged")
vim.api.nvim_exec_autocmds("ModeChanged", { pattern = "i:n" })
assert(shows_virtual_lines(), "D2 ModeChanged")

-- J1 から J4
assert(jump.choose({ item(WARN, "w"), item(ERROR, "e"), item(HINT, "h") }, false) == ERROR, "J1")
assert(jump.choose({ item(INFO, "i"), item(WARN, "w") }, false) == WARN, "J2")
assert(jump.choose({ item(HINT, "h"), item(INFO, "i") }, false) == INFO, "J3")
assert(jump.choose({ item(HINT, "h") }, false) == nil, "J4 hint")
assert(jump.choose({ item(WARN, "w") }, true) == nil, "J4 errors_only")
assert(jump.choose({}, false) == nil, "J4 empty")

-- J5
vim.cmd.enew()
local ns = vim.api.nvim_create_namespace("design-time-test")
vim.diagnostic.reset(ns)
vim.api.nvim_buf_set_lines(0, 0, -1, false, { "a", "b", "c" })
vim.diagnostic.set(ns, 0, {
  { lnum = 0, col = 0, message = "w", severity = WARN },
  { lnum = 2, col = 0, message = "e", severity = ERROR },
})
local calls = {}
local original = vim.diagnostic.jump
vim.diagnostic.jump = function(opts)
  table.insert(calls, opts)
  return nil
end
jump.go(1, false)
jump.go(-1, true)
vim.diagnostic.jump = original
assert(calls[1].count == 1 and calls[1].wrap == true and calls[1].severity == ERROR, "J5 next")
assert(calls[2].count == -1 and calls[2].severity == ERROR, "J5 prev error")

vim.diagnostic.set(ns, 0, { { lnum = 1, col = 0, message = "h", severity = HINT } })
local cursor = vim.api.nvim_win_get_cursor(0)
assert(jump.go(1, false) == nil, "J4 no jump")
assert(vim.deep_equal(vim.api.nvim_win_get_cursor(0), cursor), "J4 cursor")

-- S1, S2, S3
local dir = vim.fn.tempname()
vim.fn.mkdir(dir)
local path = dir .. "/a.c"
vim.fn.writefile({ "int a;" }, path)
vim.cmd.edit(path)
local seen ---@type boolean?
vim.api.nvim_create_autocmd("BufWritePre", {
  buffer = 0,
  callback = function(args)
    seen = require("design-time").should_format(args.buf)
  end,
})
vim.api.nvim_buf_set_lines(0, 0, -1, false, { "int b;" })
assert(save.write(vim.api.nvim_get_current_buf()) == true, "S1 wrote")
assert(seen == false, "S1 should_format")
assert(vim.bo.modified == false, "S1 clean")
vim.wait(20)
assert(require("design-time").should_format(0) == true, "S1 flag cleared")

vim.api.nvim_buf_set_lines(0, 0, -1, false, { "int c;" })
seen = nil
vim.cmd.write()
assert(seen == true, "S2 explicit")

local unnamed = vim.api.nvim_create_buf(true, false)
vim.api.nvim_buf_set_lines(unnamed, 0, -1, false, { "x" })
assert(save.write(unnamed) == false, "S3 unnamed")
local help = vim.api.nvim_create_buf(false, true)
vim.bo[help].buftype = "help"
vim.api.nvim_buf_set_lines(help, 0, -1, false, { "x" })
assert(save.write(help) == false, "S3 buftype")
assert(save.write(vim.api.nvim_get_current_buf()) == false, "S3 unmodified")

-- S4
local idle_path = dir .. "/idle.c"
vim.fn.writefile({ "int a;" }, idle_path)
vim.cmd.edit(idle_path)
vim.api.nvim_buf_set_lines(0, 0, -1, false, { "int idle;" })
save.enable({ idle_ms = 40, focus_lost = false })
assert(
  vim.wait(500, function()
    return not vim.bo.modified
  end),
  "S4 idle"
)
local idle_body = table.concat(vim.fn.readfile(idle_path), "\n")
assert(idle_body == "int idle;", "S4 contents")

-- S5
local focus_path = dir .. "/focus.c"
vim.fn.writefile({ "int a;" }, focus_path)
vim.cmd.edit(focus_path)
vim.api.nvim_buf_set_lines(0, 0, -1, false, { "int focus;" })
save.enable({ idle_ms = false, focus_lost = true })
vim.api.nvim_exec_autocmds("FocusLost", { modeline = false })
assert(vim.bo.modified == false, "S5 clean")
assert(table.concat(vim.fn.readfile(focus_path), "\n") == "int focus;", "S5 contents")

print("ok")
