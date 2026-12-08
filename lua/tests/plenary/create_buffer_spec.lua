local is_nil = assert.is_nil
local octo = require "octo"

describe("octo.create_buffer:", function()
  it("rejects a missing opts table", function()
    is_nil(octo.create_buffer {})
  end)

  it("rejects an unknown kind", function()
    is_nil(octo.create_buffer {
      kind = "banana",
      obj = { id = "node-id", number = 1 },
      repo = "pwntester/octo.nvim",
    })
  end)

  it("rejects an object without an id", function()
    is_nil(octo.create_buffer {
      kind = "issue",
      obj = { number = 1, title = "t" },
      repo = "pwntester/octo.nvim",
    })
  end)
end)
