---@diagnostic disable
local eq = assert.are.same

describe("snacks notifications picker:", function()
  local stubbed = { "snacks", "snacks.notify", "snacks.picker.util.async", "octo.pickers.snacks.provider" }
  local loaded = {}
  local gh, config, provider
  local original_get, original_values
  local response, picked

  before_each(function()
    for _, name in ipairs(stubbed) do
      loaded[name] = package.loaded[name]
    end
    picked = nil
    package.loaded["snacks"] = {
      picker = {
        pick = function(opts)
          picked = opts
        end,
      },
    }
    package.loaded["snacks.notify"] = {}
    package.loaded["snacks.picker.util.async"] = {}
    package.loaded["octo.pickers.snacks.provider"] = nil

    gh = require "octo.gh"
    config = require "octo.config"
    original_values = config.values
    config.values = config.get_default_values()
    original_get = gh.api.get
    gh.api.get = function(opts)
      opts.opts.cb(response, "")
    end
    provider = require "octo.pickers.snacks.provider"
  end)

  after_each(function()
    gh.api.get = original_get
    config.values = original_values
    for _, name in ipairs(stubbed) do
      package.loaded[name] = loaded[name]
    end
  end)

  it("lists issues and pull requests when another subject has a null url", function()
    response = [[
      [
        {
          "id": "1",
          "unread": true,
          "subject": { "type": "CheckSuite", "title": "CI failed", "url": null },
          "repository": { "full_name": "pwntester/octo.nvim" }
        },
        {
          "id": "2",
          "unread": true,
          "subject": {
            "type": "Issue",
            "title": "An issue",
            "url": "https://api.github.com/repos/pwntester/octo.nvim/issues/12"
          },
          "repository": { "full_name": "pwntester/octo.nvim" }
        },
        {
          "id": "3",
          "unread": false,
          "subject": {
            "type": "PullRequest",
            "title": "A pull request",
            "url": "https://api.github.com/repos/pwntester/octo.nvim/pulls/34"
          },
          "repository": { "full_name": "pwntester/octo.nvim" }
        }
      ]
    ]]

    provider.notifications {}

    local items = vim.tbl_map(function(item)
      return { kind = item.kind, number = item.subject.number, status = item.status, text = item.text }
    end, picked.items)
    eq({
      { kind = "issue", number = "12", status = "unread", text = "#12 An issue" },
      { kind = "pull_request", number = "34", status = "read", text = "#34 A pull request" },
    }, items)
  end)
end)
