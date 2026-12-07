local writers = require "octo.ui.writers"
local OctoBuffer = require("octo.model.octo-buffer").OctoBuffer
local CommentMetadata = require("octo.model.comment-metadata").CommentMetadata
local config = require "octo.config"
local gh = require "octo.gh"

describe("CommentMetadata.author", function()
  local bufnr
  local orig_octo_buffers
  local orig_gh_api_get

  before_each(function()
    config.setup {}
    orig_octo_buffers = _G.octo_buffers
    orig_gh_api_get = gh.api.get
    bufnr = vim.api.nvim_create_buf(false, true)
    _G.octo_buffers = {
      [bufnr] = {
        commentsMetadata = {},
      },
    }
  end)

  after_each(function()
    gh.api.get = orig_gh_api_get
    _G.octo_buffers = orig_octo_buffers
    if bufnr and vim.api.nvim_buf_is_valid(bufnr) then
      vim.api.nvim_buf_delete(bufnr, { force = true })
    end
  end)

  local function make_comment(overrides)
    return vim.tbl_extend("force", {
      id = "IC_1",
      databaseId = 1,
      author = { login = "alice" },
      body = "Hello world",
      createdAt = "2026-01-01T00:00:00Z",
      lastEditedAt = vim.NIL,
      viewerCanUpdate = true,
      viewerCanDelete = true,
      viewerDidAuthor = false,
      reactionGroups = {},
      state = "SUBMITTED",
    }, overrides or {})
  end

  it("populates author login for IssueComment", function()
    writers.write_comment(bufnr, make_comment { author = { login = "alice" } }, "IssueComment")
    local meta = _G.octo_buffers[bufnr].commentsMetadata[1]
    assert.is_not_nil(meta)
    assert.equals("alice", meta.author)
  end)

  it("populates author login for PullRequestReview and review thread comments", function()
    writers.write_comment(
      bufnr,
      make_comment { id = "PRR_1", author = { login = "bob" }, state = "APPROVED" },
      "PullRequestReview"
    )
    writers.write_comment(
      bufnr,
      make_comment { id = "PRRC_1", author = { login = "carol" }, state = "SUBMITTED" },
      "PullRequestReviewComment"
    )
    writers.write_comment(bufnr, make_comment { id = "PRC_1", author = { login = "dave" } }, "PullRequestComment")
    writers.write_comment(bufnr, make_comment { id = "DC_1", author = { login = "eve" } }, "DiscussionComment")

    local metas = _G.octo_buffers[bufnr].commentsMetadata
    assert.equals(4, #metas)
    assert.equals("bob", metas[1].author)
    assert.equals("carol", metas[2].author)
    assert.equals("dave", metas[3].author)
    assert.equals("eve", metas[4].author)
  end)

  it("falls back to ghost when comment author is nil or vim.NIL", function()
    writers.write_comment(bufnr, make_comment { id = "IC_nil", author = vim.NIL }, "IssueComment")
    local meta = _G.octo_buffers[bufnr].commentsMetadata[1]
    assert.is_not_nil(meta)
    assert.equals("ghost", meta.author)
  end)

  it("includes populated comment authors in taggable_users and skips blank ones", function()
    gh.api.get = function(opts)
      opts.opts.cb '["contrib1"]'
    end

    local octo_buf = setmetatable({
      repo = "owner/repo",
      node = {
        participants = {
          nodes = { { login = "participant1" } },
        },
      },
      taggable_users = { "issue_author" },
      commentsMetadata = {
        CommentMetadata:new { author = "alice" },
        CommentMetadata:new { author = "" },
        CommentMetadata:new { author = "bob" },
      },
    }, { __index = OctoBuffer })

    octo_buf:async_fetch_taggable_users()

    assert.same({ "issue_author", "participant1", "alice", "bob", "contrib1" }, octo_buf.taggable_users)
  end)
end)
