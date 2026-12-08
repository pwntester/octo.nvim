local config = require "octo.config"
local utils = require "octo.utils"
local eq = assert.are.same

describe("apply_mappings:", function()
  before_each(function()
    config.values = config.get_default_values()
  end)

  it("applies a function rhs for a custom action name", function()
    vim.g.maplocalleader = ","
    local rhs = function() end
    config.values.mappings.review_diff.my_custom_action = {
      lhs = "<localleader>u",
      desc = "custom action",
      rhs = rhs,
    }

    local bufnr = vim.api.nvim_create_buf(false, true)
    utils.apply_mappings("review_diff", bufnr)

    local map = vim.tbl_filter(function(km)
      return km.desc == "custom action"
    end, vim.api.nvim_buf_get_keymap(bufnr, "n"))[1]
    eq("function", type(map.callback))
    eq(",u", map.lhs)
  end)

  it("applies builtin actions by name", function()
    local bufnr = vim.api.nvim_create_buf(false, true)
    utils.apply_mappings("review_diff", bufnr)

    local map = vim.fn.maparg("]q", "n", false, true)
    eq("function", type(map.callback))
  end)

  it("ignores unknown action names without a rhs", function()
    config.values.mappings.review_diff.not_a_real_action = {
      lhs = "<localleader>x",
      desc = "unknown action",
    }

    local bufnr = vim.api.nvim_create_buf(false, true)
    utils.apply_mappings("review_diff", bufnr)

    eq({}, vim.fn.maparg("<localleader>x", "n", false, true))
  end)
end)
