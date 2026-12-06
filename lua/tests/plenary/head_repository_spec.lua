---@diagnostic disable
local gh = require "octo.gh"
local utils = require "octo.utils"
local PullRequest = require "octo.model.pull-request"
local OctoBuffer = require("octo.model.octo-buffer").OctoBuffer
local eq = assert.are.same

-- GitHub returns `headRepository: null` when the head repository is gone,
-- for example when the fork a pull request came from has been deleted.
local function pr_node(head_repository)
  return {
    id = "PR_id",
    number = 7,
    author = { login = "someone" },
    commits = { totalCount = 1 },
    headRepository = head_repository,
    headRefName = "main",
    headRefOid = "headsha",
    baseRefName = "main",
    baseRefOid = "basesha",
  }
end

describe("head repository missing:", function()
  local original_create_with_merge_base = PullRequest.create_with_merge_base
  local original_api_get = gh.api.get
  local original_api_graphql = gh.api.graphql
  local original_run = gh.run
  local original_system = vim.fn.system
  local original_get_remote_name = utils.get_remote_name

  after_each(function()
    PullRequest.create_with_merge_base = original_create_with_merge_base
    gh.api.get = original_api_get
    gh.api.graphql = original_api_graphql
    gh.run = original_run
    vim.fn.system = original_system
    utils.get_remote_name = original_get_remote_name
  end)

  for _, case in ipairs { { "nil", nil }, { "vim.NIL", vim.NIL } } do
    local name, head_repository = case[1], case[2]
    it("OctoBuffer:get_pr does not error when headRepository is " .. name, function()
      local captured
      PullRequest.create_with_merge_base = function(opts)
        captured = opts
      end

      local buffer = OctoBuffer:new {
        bufnr = vim.api.nvim_create_buf(false, true),
        number = 7,
        repo = "base-owner/repo",
        node = pr_node(head_repository),
        kind = "pull",
      }
      buffer:get_pr(function() end)

      eq("base-owner/repo", captured.repo)
      eq(nil, captured.head_repo)
      eq("main", captured.head_ref_name)
    end)
  end

  it("OctoBuffer:get_pr passes the head repository when present", function()
    local captured
    PullRequest.create_with_merge_base = function(opts)
      captured = opts
    end

    local buffer = OctoBuffer:new {
      bufnr = vim.api.nvim_create_buf(false, true),
      number = 7,
      repo = "base-owner/repo",
      node = pr_node { nameWithOwner = "fork-owner/repo" },
      kind = "pull",
    }
    buffer:get_pr(function() end)

    eq("fork-owner/repo", captured.head_repo)
  end)

  it("create_with_merge_base compares against the head commit, not a base-repo branch", function()
    local endpoint
    gh.api.get = function(args)
      endpoint = args[1]
    end
    gh.api.graphql = function() end

    PullRequest.create_with_merge_base(
      { repo = "base-owner/repo", head_ref_name = "main", number = 7, id = "PR_id" },
      pr_node(vim.NIL),
      function() end
    )

    eq("repos/base-owner/repo/compare/base-owner:main...headsha", endpoint)
  end)

  it("create_with_merge_base still qualifies the head branch with the fork owner", function()
    local endpoint
    gh.api.get = function(args)
      endpoint = args[1]
    end
    gh.api.graphql = function() end

    PullRequest.create_with_merge_base(
      { repo = "base-owner/repo", head_repo = "fork-owner/repo", head_ref_name = "main", number = 7, id = "PR_id" },
      pr_node { nameWithOwner = "fork-owner/repo" },
      function() end
    )

    eq("repos/base-owner/repo/compare/base-owner:main...fork-owner:main", endpoint)
  end)

  it("in_pr_branch_locally_tracked is false when the head repository is unknown", function()
    vim.fn.system = function()
      original_system "true"
      return "origin/main\n"
    end
    utils.get_remote_name = function()
      return "base-owner/repo"
    end

    eq(false, utils.in_pr_branch_locally_tracked { head_repo = nil, head_ref_name = "main" })
  end)

  it("get_pull_request_for_current_branch does not error when headRepository is null", function()
    gh.run = function(opts)
      opts.cb(vim.json.encode {
        id = "PR_id",
        number = 7,
        isCrossRepository = true,
        url = "https://github.com/base-owner/repo/pull/7",
      })
    end
    gh.api.graphql = function(opts)
      opts.opts.cb(vim.json.encode {
        data = {
          repository = {
            pullRequest = vim.tbl_extend("force", pr_node(vim.NIL), { timelineItems = { nodes = {} } }),
          },
        },
      })
    end
    local captured
    PullRequest.create_with_merge_base = function(opts)
      captured = opts
    end

    utils.get_pull_request_for_current_branch(function() end)

    eq("base-owner/repo", captured.repo)
    eq(nil, captured.head_repo)
    eq("main", captured.head_ref_name)
  end)
end)
