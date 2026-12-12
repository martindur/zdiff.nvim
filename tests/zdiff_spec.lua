local zdiff = require("zdiff")

local function run_git(repo, args)
  local argv = { "git", "-C", repo }
  vim.list_extend(argv, args)
  local output = vim.fn.system(argv)
  assert.equals(0, vim.v.shell_error, output)
end

local function write(path, contents)
  local file = assert(io.open(path, "w"))
  file:write(contents)
  file:close()
end

local function fixture()
  local repo = vim.fn.tempname()
  vim.fn.mkdir(repo, "p")
  run_git(repo, { "init", "-q" })
  run_git(repo, { "config", "user.name", "zdiff" })
  run_git(repo, { "config", "user.email", "zdiff@example.com" })
  write(repo .. "/one.txt", "one\ntwo\nthree\n")
  run_git(repo, { "add", "one.txt" })
  run_git(repo, { "commit", "-qm", "initial" })
  write(repo .. "/one.txt", "one\nchanged\nthree\n")
  return repo
end

describe("zdiff", function()
  local original_directory
  local original_notify

  before_each(function()
    original_directory = vim.fn.getcwd()
    original_notify = vim.notify
  end)

  local function current_session()
    local buf = vim.api.nvim_get_current_buf()
    for _, session in pairs(zdiff._sessions) do
      if session.buf == buf then
        return session
      end
    end
  end

  after_each(function()
    vim.notify = original_notify
    vim.cmd("cd " .. vim.fn.fnameescape(original_directory))
    for _, buffer in ipairs(vim.api.nvim_list_bufs()) do
      if vim.api.nvim_buf_is_valid(buffer) then
        local name = vim.api.nvim_buf_get_name(buffer)
        if name:find("zdiff", 1, true) or name:find("one.txt", 1, true) then
          pcall(vim.api.nvim_buf_delete, buffer, { force = true })
        end
      end
    end
  end)

  it("accepts legacy setup calls and warns only once without preventing use", function()
    local notifications = {}
    vim.notify = function(message, level)
      table.insert(notifications, { message = message, level = level })
    end

    zdiff.setup({ default_expanded = true, keymaps = { toggle = "<Space>" } })
    zdiff.setup({})
    zdiff.setup()

    assert.equals(1, #notifications)
    assert.equals(vim.log.levels.WARN, notifications[1].level)
    assert.matches("options are ignored", notifications[1].message, 1, true)
    assert.matches("legacy", notifications[1].message, 1, true)
    assert.matches("zdiff.nvim#migration", notifications[1].message, 1, true)

    local repo = fixture()
    vim.cmd("cd " .. vim.fn.fnameescape(repo))
    zdiff.open()
    local session = assert(current_session())
    assert.is_falsy(session.model.files[1].expanded)
    assert.equals(1, #notifications)
  end)

  it("opens, expands, and returns from source through the jumplist", function()
    local repo = fixture()
    vim.cmd("cd " .. vim.fn.fnameescape(repo))
    zdiff.open()
    local diff_buf = vim.api.nvim_get_current_buf()
    local session = assert(current_session())
    assert.same({
      path = "one.txt",
      status = "M",
      additions = 1,
      deletions = 1,
    }, session.model.files[1])
    vim.api.nvim_win_set_cursor(0, { 3, 0 })
    vim.cmd("ZdiffToggle")

    local lines = vim.api.nvim_buf_get_lines(diff_buf, 0, -1, false)
    local changed_line
    for line, text in ipairs(lines) do
      if text == "changed" then
        changed_line = line
      end
    end
    assert.is_not_nil(changed_line)
    vim.api.nvim_win_set_cursor(0, { changed_line, 0 })
    assert.same({
      file_index = 1,
      path = "one.txt",
      line = 2,
      deleted = false,
    }, session.rendered.sources[changed_line])
    vim.cmd("ZdiffOpen")
    assert.equals(repo .. "/one.txt", vim.api.nvim_buf_get_name(0))
    assert.equals(2, vim.api.nvim_win_get_cursor(0)[1])

    vim.cmd("normal! \15")
    assert.equals(diff_buf, vim.api.nvim_get_current_buf())
    assert.equals(changed_line, vim.api.nvim_win_get_cursor(0)[1])

    local ctrl_i = vim.api.nvim_replace_termcodes("<C-I>", true, false, true)
    vim.api.nvim_feedkeys(ctrl_i, "x", false)
    assert.equals(repo .. "/one.txt", vim.api.nvim_buf_get_name(0))
    assert.equals(2, vim.api.nvim_win_get_cursor(0)[1])
  end)

  it("reuses its buffer and ignores buffer actions from source files", function()
    local repo = fixture()
    vim.cmd("cd " .. vim.fn.fnameescape(repo))
    zdiff.open()
    local diff_buf = vim.api.nvim_get_current_buf()
    local session = assert(current_session())
    vim.api.nvim_win_set_cursor(0, { 3, 0 })
    vim.cmd("ZdiffToggle")
    local header
    for line, text in ipairs(vim.api.nvim_buf_get_lines(diff_buf, 0, -1, false)) do
      if text:find("@@", 1, true) then
        header = line
      end
    end
    assert.is_not_nil(header)
    vim.api.nvim_win_set_cursor(0, { header, 0 })
    vim.cmd("ZdiffToggle")
    assert.is_false(session.model.files[1].expanded)
    vim.cmd("ZdiffToggle")
    assert.is_true(session.model.files[1].expanded)

    local changed_line
    for line, text in ipairs(vim.api.nvim_buf_get_lines(diff_buf, 0, -1, false)) do
      if text == "changed" then
        changed_line = line
      end
    end
    vim.api.nvim_win_set_cursor(0, { changed_line, 0 })
    vim.cmd("ZdiffOpen")
    assert.equals(0, vim.fn.exists(":ZdiffToggle"))
    assert.is_true(session.model.files[1].expanded)

    zdiff.open()
    assert.equals(diff_buf, vim.api.nvim_get_current_buf())
  end)

  it("restores a source location after refresh changes surrounding rows", function()
    local repo = fixture()
    vim.cmd("cd " .. vim.fn.fnameescape(repo))
    zdiff.open()
    vim.api.nvim_win_set_cursor(0, { 3, 0 })
    vim.cmd("ZdiffToggle")
    local function find_changed()
      for line, text in ipairs(vim.api.nvim_buf_get_lines(0, 0, -1, false)) do
        if text == "changed" then
          return line
        end
      end
    end
    vim.api.nvim_win_set_cursor(0, { find_changed(), 0 })
    write(repo .. "/before.txt", "new\n")
    vim.cmd("ZdiffRefresh")
    assert.equals("changed", vim.api.nvim_get_current_line())
  end)

  it("keeps independent positions and expansions for each comparison", function()
    local repo = fixture()
    run_git(repo, { "branch", "-M", "main" })
    vim.cmd("cd " .. vim.fn.fnameescape(repo))

    zdiff.open()
    local uncommitted = assert(current_session())
    local uncommitted_buf = uncommitted.buf
    assert.same({ root = repo, base = "" }, vim.b.zdiff)
    vim.api.nvim_win_set_cursor(0, { 3, 0 })
    vim.cmd("ZdiffToggle")

    zdiff.open("main")
    local main = assert(current_session())
    assert.are_not.equals(uncommitted_buf, main.buf)
    assert.same({ root = repo, base = "main" }, vim.b.zdiff)
    vim.api.nvim_win_set_cursor(0, { 3, 0 })
    vim.cmd("ZdiffToggle")

    zdiff.open()
    assert.equals(uncommitted_buf, vim.api.nvim_get_current_buf())
    assert.is_true(uncommitted.model.files[1].expanded)
    assert.equals(3, vim.api.nvim_win_get_cursor(0)[1])

    zdiff.open("main")
    assert.equals(main.buf, vim.api.nvim_get_current_buf())
    assert.is_true(main.model.files[1].expanded)
  end)

  it("keeps an exact comparison apart from the merge-base comparison", function()
    local repo = fixture()
    run_git(repo, { "branch", "-M", "main" })
    vim.cmd("cd " .. vim.fn.fnameescape(repo))

    zdiff.open("main")
    local since = assert(current_session())

    zdiff.open("main", { exact = true })
    local exact = assert(current_session())
    assert.are_not.equals(since.buf, exact.buf)
    assert.same({ root = repo, base = "main", exact = true }, vim.b.zdiff)
    assert.equals("Changes from main", vim.api.nvim_buf_get_lines(0, 0, 1, false)[1])

    vim.cmd("ZdiffRefresh")
    assert.is_true(exact.model.exact)

    zdiff.open("main")
    assert.equals(since.buf, vim.api.nvim_get_current_buf())
  end)

  for _, command in ipairs({ "bdelete", "bunload" }) do
    it("reopens after " .. command .. " and reloading the orphaned buffer", function()
      local repo = fixture()
      vim.cmd("cd " .. vim.fn.fnameescape(repo))
      zdiff.open()
      local original = assert(current_session())
      local name = vim.api.nvim_buf_get_name(original.buf)

      vim.cmd(command)
      assert.is_nil(next(zdiff._sessions))
      vim.cmd("buffer " .. original.buf)
      assert.is_true(vim.api.nvim_buf_is_loaded(original.buf))
      assert.is_false(vim.bo[original.buf].buflisted)

      zdiff.open()
      local reopened = assert(current_session())
      assert.is_false(vim.api.nvim_buf_is_valid(original.buf))
      assert.equals(name, vim.api.nvim_buf_get_name(reopened.buf))
      assert.same({ root = repo, base = "" }, vim.b[reopened.buf].zdiff)
      assert.equals(1, vim.tbl_count(zdiff._sessions))
      vim.api.nvim_win_set_cursor(0, { 3, 0 })
      vim.cmd("ZdiffToggle")
      assert.is_true(reopened.model.files[1].expanded)

      zdiff.open()
      assert.equals(reopened.buf, vim.api.nvim_get_current_buf())
    end)
  end

  it("forgets a session deleted with the native buffer command", function()
    local repo = fixture()
    vim.cmd("cd " .. vim.fn.fnameescape(repo))
    zdiff.open()
    local original = assert(current_session())
    vim.cmd("bdelete")
    for _, session in pairs(zdiff._sessions) do
      assert.are_not.equals(original, session)
    end

    zdiff.open()
    assert.are_not.equals(original.buf, assert(current_session()).buf)
  end)
end)
