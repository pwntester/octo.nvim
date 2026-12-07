---@diagnostic disable
local eq = assert.are.same

describe("Review diff buffers:", function()
  local reviews = require "octo.reviews"
  local file_entry = require "octo.reviews.file-entry"
  local octo = require "octo"
  local utils = require "octo.utils"

  local orig_get_current_review
  local orig_hidden
  local created_bufs

  before_each(function()
    orig_get_current_review = reviews.get_current_review
    orig_hidden = vim.o.hidden
    created_bufs = {}
    reviews.get_current_review = function()
      return { id = "review-1518" }
    end
  end)

  after_each(function()
    reviews.get_current_review = orig_get_current_review
    vim.o.hidden = orig_hidden
    for _, bufnr in ipairs(created_bufs) do
      if vim.api.nvim_buf_is_valid(bufnr) then
        pcall(vim.api.nvim_buf_delete, bufnr, { force = true })
      end
    end
  end)

  it("keeps review diff buffers hidden when switching files with nohidden", function()
    vim.o.hidden = false

    local buf_a = file_entry._create_buffer {
      repo = "pwntester/octo.nvim",
      path = "lua/octo/init.lua",
      split = "left",
      lines = { "line 1", "line 2" },
      use_local = false,
    }
    table.insert(created_bufs, buf_a)

    local buf_b = file_entry._create_buffer {
      repo = "pwntester/octo.nvim",
      path = "lua/octo/uri.lua",
      split = "left",
      lines = { "other 1" },
      use_local = false,
    }
    table.insert(created_bufs, buf_b)

    eq("hide", vim.bo[buf_a].bufhidden)
    eq("hide", vim.bo[buf_b].bufhidden)

    local win = vim.api.nvim_get_current_win()
    vim.api.nvim_win_set_buf(win, buf_a)
    vim.api.nvim_win_set_buf(win, buf_b)
    assert.is_true(vim.api.nvim_buf_is_loaded(buf_a))

    -- Revisiting buf_a must not trigger BufReadCmd failure
    vim.api.nvim_win_set_buf(win, buf_a)
    eq({ "line 1", "line 2" }, vim.api.nvim_buf_get_lines(buf_a, 0, -1, false))
  end)

  it("recreates an unloaded review diff buffer cleanly", function()
    local buf = file_entry._create_buffer {
      repo = "pwntester/octo.nvim",
      path = "lua/octo/reloaded.lua",
      split = "right",
      lines = { "hello", "world" },
      use_local = false,
    }
    table.insert(created_bufs, buf)

    vim.cmd("bunload! " .. buf)
    assert.is_false(vim.api.nvim_buf_is_loaded(buf))

    local reopened = file_entry._create_buffer {
      repo = "pwntester/octo.nvim",
      path = "lua/octo/reloaded.lua",
      split = "right",
      lines = { "hello", "world" },
      use_local = false,
    }
    table.insert(created_bufs, reopened)

    assert.is_true(vim.api.nvim_buf_is_loaded(reopened))
    eq({ "hello", "world" }, vim.api.nvim_buf_get_lines(reopened, 0, -1, false))
  end)

  it("load_buffer ignores review diff buffers without error", function()
    local buf = file_entry._create_buffer {
      repo = "pwntester/octo.nvim",
      path = "lua/octo/ignored.lua",
      split = "left",
      lines = { "content" },
      use_local = false,
    }
    table.insert(created_bufs, buf)

    local err_called = false
    local orig_print_err = utils.print_err
    utils.print_err = function()
      err_called = true
    end

    local ok, err = pcall(octo.load_buffer, { bufnr = buf })
    utils.print_err = orig_print_err

    assert.is_true(ok, tostring(err))
    assert.is_false(err_called)
  end)
end)
