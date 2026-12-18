-- アイドルと FocusLost で書く。その書き込みでは、保存時の整形を走らせない
local M = {}

local timer ---@type uv.uv_timer_t?
local ns = vim.api.nvim_create_namespace("design-time-save")
local events = vim.api.nvim_create_augroup("design-time-save", { clear = true })

vim.api.nvim_create_autocmd("BufWritePost", {
  group = vim.api.nvim_create_augroup("design-time-save-flag", { clear = true }),
  callback = function(args)
    if not vim.b[args.buf].design_time_implicit then
      return
    end
    -- BufWritePost の他の処理が旗を読めるよう、消すのはそのあと
    local buf = args.buf
    vim.schedule(function()
      if vim.api.nvim_buf_is_valid(buf) then
        vim.b[buf].design_time_implicit = nil
      end
    end)
  end,
})

---@param buf integer
---@return boolean
local function writable(buf)
  return vim.api.nvim_buf_is_loaded(buf)
    and vim.bo[buf].buftype == ""
    and vim.bo[buf].modifiable
    and not vim.bo[buf].readonly
    and vim.bo[buf].modified
    and vim.api.nvim_buf_get_name(buf) ~= ""
end

--- 整形を抑えて書く。書けなければ偽
---@param buf integer
---@return boolean
function M.write(buf)
  if not writable(buf) then
    return false
  end
  vim.b[buf].design_time_implicit = true
  local ok = pcall(vim.api.nvim_buf_call, buf, function()
    -- 15 秒ごとの保存で "written" を出さない
    vim.cmd("silent update")
  end)
  if not ok or vim.bo[buf].modified then
    vim.b[buf].design_time_implicit = nil
    return false
  end
  return true
end

function M.write_all()
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    M.write(buf)
  end
end

--- CursorHold は updatetime と間隔を共有するので、保存の間隔は専用のタイマーにする
---@param opts { idle_ms: integer|false?, focus_lost: boolean? }
function M.enable(opts)
  opts = opts or {}
  if timer then
    timer:stop()
  end
  vim.api.nvim_clear_autocmds({ group = events })
  if opts.idle_ms then
    timer = timer or assert(vim.uv.new_timer())
    local function arm()
      timer:start(opts.idle_ms, 0, vim.schedule_wrap(function()
        M.write_all()
      end))
    end
    vim.on_key(arm, ns)
    arm()
  else
    vim.on_key(nil, ns)
  end
  if opts.focus_lost then
    vim.api.nvim_create_autocmd("FocusLost", {
      group = events,
      callback = function()
        M.write_all()
      end,
    })
  end
end

return M
