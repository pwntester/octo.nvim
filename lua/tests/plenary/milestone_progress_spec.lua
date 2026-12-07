local fragments = require "octo.gh.fragments"
local queries = require "octo.gh.queries"
local utils = require "octo.utils"

if type(fragments.issue_information) ~= "string" then
  local config = require "octo.config"
  config.setup {}
  fragments.setup()
  queries.setup()
end

describe("milestone progress", function()
  it("extracts progress from openIssues/closedIssues totalCount fields", function()
    local progress = utils.get_milestone_progress {
      title = "v1.0",
      state = "OPEN",
      openIssues = { totalCount = 3 },
      closedIssues = { totalCount = 7 },
      progressPercentage = 70.4,
    }
    assert.are.same({
      open = 3,
      closed = 7,
      total = 10,
      percentage = 70,
    }, progress)
  end)

  it("handles milestones with zero open issues and non-zero closed issues", function()
    local progress = utils.get_milestone_progress {
      title = "v0.1",
      state = "CLOSED",
      openIssues = { totalCount = 0 },
      closedIssues = { totalCount = 12 },
      progressPercentage = 100.0,
    }
    assert.are.same({
      open = 0,
      closed = 12,
      total = 12,
      percentage = 100,
    }, progress)
  end)

  it("returns nil when milestone is empty, missing counts, or has zero total issues", function()
    assert.is_nil(utils.get_milestone_progress(nil))
    assert.is_nil(utils.get_milestone_progress { title = "v1.0", state = "OPEN" })
    assert.is_nil(utils.get_milestone_progress {
      title = "v1.0",
      state = "OPEN",
      openIssues = { totalCount = 0 },
      closedIssues = { totalCount = 0 },
      progressPercentage = 0,
    })
  end)

  it("remains backwards-compatible with openIssueCount/closedIssueCount payloads", function()
    local progress = utils.get_milestone_progress {
      title = "legacy",
      state = "OPEN",
      openIssueCount = 2,
      closedIssueCount = 3,
      progressPercentage = 60,
    }
    assert.are.same({
      open = 2,
      closed = 3,
      total = 5,
      percentage = 60,
    }, progress)
  end)

  it("uses GHES-compatible issue count aliases in GraphQL queries", function()
    assert.is_nil(fragments.issue_information:match "openIssueCount")
    assert.is_nil(fragments.issue_information:match "closedIssueCount")
    assert.is_truthy(fragments.issue_information:match "openIssues: issues%(states: OPEN%) { totalCount }")
    assert.is_truthy(fragments.issue_information:match "closedIssues: issues%(states: CLOSED%) { totalCount }")

    assert.is_nil(queries.pull_request:match "openIssueCount")
    assert.is_nil(queries.pull_request:match "closedIssueCount")
    assert.is_truthy(queries.pull_request:match "openIssues: issues%(states: OPEN%) { totalCount }")
    assert.is_truthy(queries.pull_request:match "closedIssues: issues%(states: CLOSED%) { totalCount }")
  end)
end)
