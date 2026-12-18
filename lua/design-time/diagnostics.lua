-- 挿入中は波線だけにする。行の下の文は、打っている行をずらす
local M = {}

local saved ---@type table|boolean|nil

local function inserting(mode)
  return mode:find("^[iR]") ~= nil
end

--- いまの virtual_lines が表なら覚えておく。false は、挿入中に自分で消した値なので覚えない
function M.capture()
  local current = vim.diagnostic.config().virtual_lines
  if current ~= false and current ~= nil then
    saved = current
  end
end

--- mode が挿入か置換なら行の下を消し、それ以外では覚えた設定へ戻す
---@param mode string vim.api.nvim_get_mode().mode
function M.apply(mode)
  local opts = { underline = true, update_in_insert = true }
  if inserting(mode) then
    opts.virtual_lines = false
  elseif saved ~= nil then
    opts.virtual_lines = saved
  end
  vim.diagnostic.config(opts)
end

function M.install()
  M.capture()
  local group = vim.api.nvim_create_augroup("design-time-diagnostics", { clear = true })
  vim.api.nvim_create_autocmd("ModeChanged", {
    group = group,
    callback = function(args)
      local new = args.match:match(":(.*)$")
      M.apply(new or vim.api.nvim_get_mode().mode)
    end,
  })
  M.apply(vim.api.nvim_get_mode().mode)
end

return M
