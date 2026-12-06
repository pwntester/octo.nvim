local FileEntry = require("octo.reviews.file-entry").FileEntry
local gh = require "octo.gh"
local headers = require "octo.gh.headers"
local queries = require "octo.gh.queries"
local utils = require "octo.utils"

local M = {}

---https://docs.github.com/en/graphql/reference/enums#fileviewedstate
---@alias octo.FileViewedState "DISMISSED" | "VIEWED" | "UNVIEWED"

---@class PullRequest
---@field repo string
---@field head_repo? string nil when the head repository no longer exists
---@field head_ref_name string
---@field owner string
---@field name string
---@field number integer
---@field id string
---@field bufnr integer
---@field left Rev
---@field right Rev
---@field local_right boolean
---@field local_left boolean
---@field files {[string]: octo.FileViewedState}
---@field diff string
local PullRequest = {}
PullRequest.__index = PullRequest

---@class PullRequestOpts
---@field repo string
---@field head_repo? string
---@field head_ref_name string
---@field number integer
---@field id string
---@field left Rev
---@field right Rev
---@field bufnr? integer
---@field files { path: string, viewerViewedState: octo.FileViewedState }[]

---PullRequest constructor.
---@param opts PullRequestOpts
---@return PullRequest
function PullRequest:new(opts)
  ---@type PullRequest
  local this = {
    repo = opts.repo,
    head_repo = opts.head_repo,
    head_ref_name = opts.head_ref_name,
    number = opts.number,
    owner = "",
    name = "",
    id = opts.id,
    left = opts.left,
    right = opts.right,
    local_right = false,
    local_left = false,
    bufnr = opts.bufnr,
    diff = "",
    files = {},
  }
  for _, file in ipairs(opts.files) do
    this.files[file.path] = file.viewerViewedState
  end
  this.owner, this.name = utils.split_repo(this.repo)
  utils.commit_exists(this.right.commit, function(exists)
    this.local_right = exists
  end)
  utils.commit_exists(this.left.commit, function(exists)
    this.local_left = exists
  end)

  setmetatable(this, self)

  return this
end

M.PullRequest = PullRequest

---@param data any[]
local function merge_pages(data)
  local out = {} ---@type table<any, any>
  for _, page in ipairs(data) do
    if type(page) == "table" then
      -- Check if page is array-like or object-like
      if #page > 0 then
        -- Array-like, use ipairs
        for _, item in
          ipairs(page --[[@as any[] ]])
        do
          table.insert(out, item)
        end
      else
        -- Object-like: merge its key/value pairs directly into out
        for k, v in
          pairs(page --[[@as table<any, any>]])
        do
          out[k] = v
        end
      end
    end
  end
  return out
end

--- Fetch the diff of the PR
--- @param pr PullRequest
function PullRequest:get_diff(pr)
  gh.api.get {
    "/repos/{repo}/pulls/{number}",
    format = { repo = pr.repo, number = pr.number },
    paginate = true,
    opts = {
      headers = { headers.diff },
      cb = gh.create_callback {
        success = function(diff)
          pr.diff = diff
        end,
      },
    },
  }
end

---Fetch the changed files for a given PR
---@param callback fun(files: FileEntry[]): nil
function PullRequest:get_changed_files(callback)
  gh.api.get {
    "/repos/{repo}/pulls/{number}/files",
    format = { repo = self.repo, number = self.number },
    paginate = true,
    slurp = true,
    opts = {
      cb = gh.create_callback {
        success = function(output)
          local results = vim.json.decode(output)
          ---@type {
          ---  filename: string,
          ---  previous_filename: string,
          ---  patch: string,
          ---  status: string,
          ---  additions: integer,
          ---  deletions: integer,
          ---  changes: integer,
          ---}[]
          results = merge_pages(results)
          local files = {}
          for _, result in ipairs(results) do
            local entry = FileEntry:new {
              path = result.filename,
              previous_path = result.previous_filename,
              patch = result.patch,
              pull_request = self,
              status = utils.file_status_map[result.status],
              stats = {
                additions = result.additions,
                deletions = result.deletions,
                changes = result.changes,
              },
            }
            table.insert(files, entry)
          end
          callback(files)
        end,
      },
    },
  }
end

---Fetch the changed files at a given commit
---@param rev Rev
---@param callback fun(files: FileEntry[]): nil
function PullRequest:get_commit_changed_files(rev, callback)
  gh.api.get {
    "/repos/{repo}/commits/{commit_sha}",
    format = { repo = self.repo, commit_sha = rev.commit },
    paginate = true,
    slurp = true,
    opts = {
      cb = gh.create_callback {
        success = function(output)
          local results = vim.json.decode(output)
          ---@type {
          ---  files: {
          ---    filename: string,
          ---    previous_filename: string,
          ---    patch: string,
          ---    status: string,
          ---    additions: integer,
          ---    deletions: integer,
          ---    changes: integer,
          ---  }[],
          ---}
          results = merge_pages(results)
          local files = {}
          if results.files then
            for _, result in ipairs(results.files) do
              local entry = FileEntry:new {
                path = result.filename,
                previous_path = result.previous_filename,
                patch = result.patch,
                pull_request = self,
                status = utils.file_status_map[result.status],
                stats = {
                  additions = result.additions,
                  deletions = result.deletions,
                  changes = result.changes,
                },
              }
              table.insert(files, entry)
            end
            callback(files)
          end
        end,
      },
    },
  }
end

---Helper function to create a PullRequest with merge base
---@param opts { repo: string, head_repo?: string, head_ref_name: string, number: integer, id: string, bufnr?: integer }
---@param obj octo.PullRequest
---@param cb fun(pull_request: PullRequest)
function M.create_with_merge_base(opts, obj, cb)
  local Rev = require("octo.reviews.rev").Rev
  local owner, name = utils.split_repo(opts.repo)

  -- Fetch merge base for accurate diff using GitHub Compare API
  -- For cross-repository (fork) PRs, refs must be qualified as "owner:branch"
  local base_ref = owner .. ":" .. obj.baseRefName
  local head_ref ---@type string
  if opts.head_repo then
    local head_owner = utils.split_repo(opts.head_repo)
    head_ref = head_owner .. ":" .. obj.headRefName
  else
    -- The head repository is gone (e.g. a deleted fork), so its branch can't be
    -- named. The head commit is still reachable from the base repository.
    head_ref = obj.headRefOid
  end
  local endpoint = string.format("repos/%s/%s/compare/%s...%s", owner, name, base_ref, head_ref)
  local function create(merge_base_sha)
    gh.api.graphql {
      query = queries.changed_files,
      F = { owner = owner, name = name, number = opts.number },
      paginate = true,
      jq = ".data.repository.pullRequest.files.nodes",
      opts = {
        cb = gh.create_callback {
          success = function(output)
            local pr_opts = vim.tbl_extend("force", opts, {
              left = Rev:new(merge_base_sha or obj.baseRefOid),
              right = Rev:new(obj.headRefOid),
              files = utils.get_flatten_pages(output),
            })
            cb(PullRequest:new(pr_opts))
          end,
        },
      },
    }
  end

  local callback = gh.create_callback {
    success = create,
    failure = function(stderr)
      utils.error("Failed to fetch merge base: " .. stderr)
      create()
    end,
  }

  gh.api.get {
    endpoint,
    jq = ".merge_base_commit.sha",
    opts = {
      cb = callback,
    },
  }
end

return M
