local config = require "octo.config"
local reviews = require "octo.reviews"
local FileEntry = require("octo.reviews.file-entry").FileEntry
local Layout = require("octo.reviews.layout").Layout
local eq = assert.are.same

describe("reviews layout window resolution", function()
  local original_get_current_review
  local layout

  local function make_file(path)
    return setmetatable({
      path = path,
      basename = path,
      extension = "lua",
      status = "M",
      stats = { additions = 1, deletions = 1, changes = 2 },
      viewed_state = "UNVIEWED",
      patch = "@@ -1,1 +1,1 @@\n-old\n+new",
      left_lines = { "old" },
      right_lines = { "new" },
      left_binary = false,
      right_binary = false,
      associated_bufs = {},
      pull_request = { repo = "owner/repo", number = 1, id = "PR_1" },
      left_comment_ranges = { { 1, 1 } },
      right_comment_ranges = { { 1, 1 } },
      diffhunks = { "@@ -1,1 +1,1 @@" },
      is_ready_to_render = function()
        return true
      end,
      place_signs = function() end,
    }, { __index = FileEntry })
  end

  local function assert_window_invariants(l, files, trace)
    local ctx = "after actions: " .. table.concat(trace, " -> ")
    assert.is_true(vim.api.nvim_tabpage_is_valid(l.tabpage), "tabpage invalid " .. ctx)
    assert.is_true(vim.api.nvim_win_is_valid(l.left_winid), "left_winid invalid " .. ctx)
    assert.is_true(vim.api.nvim_win_is_valid(l.right_winid), "right_winid invalid " .. ctx)
    assert.are_not.equal(l.left_winid, l.right_winid, "left and right share a window " .. ctx)
    eq(l.tabpage, vim.api.nvim_win_get_tabpage(l.left_winid), "left_winid wrong tab " .. ctx)
    eq(l.tabpage, vim.api.nvim_win_get_tabpage(l.right_winid), "right_winid wrong tab " .. ctx)

    for _, file in ipairs(files) do
      for _, split in ipairs { "LEFT", "left" } do
        eq(l.left_winid, file:get_win(split), "get_win(" .. split .. ") stale " .. ctx)
        eq(l.right_winid, file:get_alternative_win(split), "get_alternative_win(" .. split .. ") stale " .. ctx)
      end
      for _, split in ipairs { "RIGHT", "right" } do
        eq(l.right_winid, file:get_win(split), "get_win(" .. split .. ") stale " .. ctx)
        eq(l.left_winid, file:get_alternative_win(split), "get_alternative_win(" .. split .. ") stale " .. ctx)
      end
    end
  end

  before_each(function()
    config.values = config.get_default_values()
    config.values.file_panel.icons = false
    original_get_current_review = reviews.get_current_review
    layout = nil
  end)

  after_each(function()
    if layout then
      pcall(function()
        layout:close()
      end)
    end
    reviews.get_current_review = original_get_current_review
  end)

  it("keeps file window lookups valid across arbitrary layout mutations and recoveries", function()
    local files = { make_file "a.lua", make_file "b.lua" }
    layout = Layout:new {
      left = {
        commit = "aaa",
        abbrev = function()
          return "aaa"
        end,
      },
      right = {
        commit = "bbb",
        abbrev = function()
          return "bbb"
        end,
      },
      files = files,
    }
    local review = setmetatable({ id = "REV_1", layout = layout, threads = {} }, { __index = reviews.Review })
    reviews.get_current_review = function()
      return review
    end
    layout:open()
    layout:set_current_file(files[1])

    local actions = {
      {
        name = "close_left",
        run = function()
          pcall(vim.api.nvim_win_close, layout.left_winid, true)
        end,
      },
      {
        name = "close_right",
        run = function()
          pcall(vim.api.nvim_win_close, layout.right_winid, true)
        end,
      },
      {
        name = "close_both",
        run = function()
          pcall(vim.api.nvim_win_close, layout.left_winid, true)
          pcall(vim.api.nvim_win_close, layout.right_winid, true)
        end,
      },
      {
        name = "close_file_panel",
        run = function()
          pcall(vim.api.nvim_win_close, layout.file_panel.winid, true)
        end,
      },
      {
        name = "close_tab",
        run = function()
          if #vim.api.nvim_list_tabpages() > 1 then
            pcall(vim.cmd, "tabclose!")
          end
        end,
      },
      {
        name = "switch_file",
        run = function()
          layout:set_current_file(files[math.random(#files)])
        end,
      },
      {
        name = "extra_vsplit",
        run = function()
          vim.cmd "vsplit"
        end,
      },
    }

    math.randomseed(42)
    for _ = 1, 25 do
      local trace = {}
      local steps = math.random(1, 4)
      for _ = 1, steps do
        local action = actions[math.random(#actions)]
        table.insert(trace, action.name)
        action.run()
      end
      layout:ensure_layout()
      assert_window_invariants(layout, files, trace)
    end
  end)

  it("returns invalid window id when there is no active review layout", function()
    reviews.get_current_review = function()
      return nil
    end
    local file = make_file "no_layout.lua"
    assert.is_false(vim.api.nvim_win_is_valid(file:get_win "LEFT"))
    assert.is_false(vim.api.nvim_win_is_valid(file:get_alternative_win "RIGHT"))
  end)
end)
