-- ファイルにある一番重い診断へ移動する。ヒントでは止まらない
local M = {}

local ERROR = vim.diagnostic.severity.ERROR
local WARN = vim.diagnostic.severity.WARN
local INFO = vim.diagnostic.severity.INFO

--- 移動先の重大度。無ければ nil
---@param items { severity: integer }[]
---@param errors_only boolean
---@return integer?
function M.choose(items, errors_only)
  local has = {}
  for _, item in ipairs(items) do
    has[item.severity] = true
  end
  if has[ERROR] then
    return ERROR
  end
  if errors_only then
    return nil
  end
  if has[WARN] then
    return WARN
  end
  if has[INFO] then
    return INFO
  end
  return nil
end

--- count が正なら次、負なら前。移動しなければ nil
---@param count integer
---@param errors_only boolean
---@return vim.Diagnostic?
function M.go(count, errors_only)
  local severity = M.choose(vim.diagnostic.get(0), errors_only)
  if not severity then
    return nil
  end
  return vim.diagnostic.jump({ count = count, severity = severity, wrap = true })
end

---@param keys { next: string?, prev: string?, next_error: string?, prev_error: string? }
function M.map(keys)
  local function bind(lhs, count, errors_only, desc)
    if not lhs or lhs == "" then
      return
    end
    vim.keymap.set("n", lhs, function()
      M.go(count, errors_only)
    end, { silent = true, desc = desc })
  end
  bind(keys.next, 1, false, "Next highest diagnostic")
  bind(keys.prev, -1, false, "Previous highest diagnostic")
  bind(keys.next_error, 1, true, "Next error")
  bind(keys.prev_error, -1, true, "Previous error")
end

return M
