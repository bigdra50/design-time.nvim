local M = {}

local default_keys = {
  next = "<F2>",
  prev = "<S-F2>",
  next_error = "<M-F2>",
  prev_error = "<M-S-F2>",
}

---@param opts { diagnostics: boolean?, jump: table|false?, save: table|false? }?
function M.setup(opts)
  opts = opts or {}
  if opts.diagnostics ~= false then
    require("design-time.diagnostics").install()
  end
  if opts.jump ~= false then
    require("design-time.jump").map(vim.tbl_extend("force", default_keys, opts.jump or {}))
  end
  if opts.save ~= false then
    require("design-time.save").enable(vim.tbl_extend("force", {
      idle_ms = 15000,
      focus_lost = true,
    }, opts.save or {}))
  end
end

--- 明示的な保存なら真。このプラグインの自動保存なら偽
---@param buf? integer
---@return boolean
function M.should_format(buf)
  if not buf or buf == 0 then
    buf = vim.api.nvim_get_current_buf()
  end
  return vim.b[buf].design_time_implicit ~= true
end

return M
