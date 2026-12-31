-- Comment keyword highlighting for treesitter queries that see comments as whole tokens.
local query = vim.treesitter.query
local registered = false
local M = {}

local function find_tag(match, source, pred)
  local nodes = match[pred[2]]
  local node = nodes and nodes[1]
  if not node then return end
  local text = vim.treesitter.get_node_text(node, source)
  for i = 3, #pred do
    local word = vim.pesc(pred[i])
    local first, last = text:find("%f[%w]" .. word .. "%f[%W]")
    if first then return node, text, first, last end
  end
end

function M.register()
  if registered then return end
  registered = true
  query.add_predicate("comment_tag?", function(match, _, source, pred)
    return find_tag(match, source, pred) ~= nil
  end)
  query.add_directive("comment_tag!", function(match, _, source, pred, metadata)
    local node, text, first, last = find_tag(match, source, pred)
    if not (node and text and first and last) then return end
    local id = pred[2]
    local start_row, start_col = node:range()
    local prefix = text:sub(1, first - 1)
    local lines = select(2, prefix:gsub("\n", ""))
    local newline = prefix:match(".*()\n") or 0
    local row = start_row + lines
    local col = (lines == 0 and start_col or 0) + #prefix - newline
    metadata[id] = metadata[id] or {}
    metadata[id].range = { row, col, row, col + last - first + 1 }
  end, {})
end

return M
