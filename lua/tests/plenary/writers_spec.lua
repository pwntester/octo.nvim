local eq = assert.are.same
local writers = require "octo.ui.writers"
local config = require "octo.config"

describe("Writers module:", function()
  before_each(function()
    -- reset overrides and config state between tests
    for name, default in pairs(writers.defaults) do
      writers[name] = default
    end
    writers.defaults = {}
    config.values.writers = {}
  end)

  describe("setup", function() ------------------------------------------------------------------
    it("replaces the writer with the user override", function()
      local custom = function(bufnr)
        return "custom:" .. tostring(bufnr)
      end

      config.setup { writers = { write_details = custom } }
      writers.setup()

      eq(custom, writers.write_details)
    end)

    it("keeps the original writer accessible in defaults", function()
      local original = writers.write_details
      local custom = function() end

      config.setup { writers = { write_details = custom } }
      writers.setup()

      eq(original, writers.defaults.write_details)
      eq(custom, writers.write_details)
    end)

    it("ignores unknown writer names", function()
      local original = writers.write_details

      config.setup { writers = { not_a_writer = function() end } }
      writers.setup()

      eq(original, writers.write_details)
    end)

    it("keeps existing writers untouched with no overrides", function()
      config.setup { writers = {} }
      writers.setup()

      eq("function", type(writers.write_details))
      eq(0, vim.tbl_count(writers.defaults))
    end)
  end) -----------------------------------------------------------------------------------------
end)
