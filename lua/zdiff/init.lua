local git = require("zdiff.git")
local Session = require("zdiff.session")

local M = {}
local sessions = {}
local setup_warned = false

local function notify(message, level)
  vim.notify("[zdiff] " .. message, level or vim.log.levels.INFO)
end

-- Compatibility for configurations written before the rewrite.
function M.setup(_opts)
  if setup_warned then
    return
  end
  setup_warned = true
  notify(
    "setup() is deprecated and its options are ignored. "
      .. "Remove setup() (or lazy.nvim opts) and configure mappings with a FileType autocmd. "
      .. "To keep the previous version, pin tag 'legacy'. "
      .. "See https://github.com/martindur/zdiff.nvim#migration",
    vim.log.levels.WARN
  )
end

local function session_key(root, base, exact)
  return root .. "\0" .. base .. (exact and "\0exact" or "")
end

local function current_session()
  local buf = vim.api.nvim_get_current_buf()
  for _, session in pairs(sessions) do
    if session.buf == buf then
      return session
    end
  end
end

function M.open(base, opts)
  base = base or ""
  local exact = base ~= "" and opts ~= nil and opts.exact == true
  local root, root_err = git.root()
  if not root then
    notify(root_err or "not in a Git repository", vim.log.levels.ERROR)
    return
  end

  local active = current_session()
  if active then
    active:remember_cursor()
  end

  local key = session_key(root, base, exact)
  local existing = sessions[key]
  if existing and existing:is_valid() then
    existing:enter()
    return
  end

  local change_set, err = git.changes(root, base, exact)
  if not change_set then
    notify(err or "could not load changes", vim.log.levels.ERROR)
    return
  end
  local session
  session = Session.new(change_set, function(wiped)
    if sessions[key] == wiped then
      sessions[key] = nil
    end
  end)
  sessions[key] = session
  vim.api.nvim_win_set_buf(0, session.buf)
end

M._sessions = sessions

return M
